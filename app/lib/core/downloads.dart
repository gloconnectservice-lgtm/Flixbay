import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';
import '../providers/settings.dart';

/// Gestionnaire de téléchargements : tout reste sur le téléphone (dossier de l'appli).
/// Protocoles gérés : https et http. FTP, RTMP et RTSP ne sont pas téléchargeables
/// ici : l'élément passe en « Échec » avec un message.
/// Pause / reprise : le serveur doit accepter les requêtes « Range » (la plupart le font) ;
/// sinon la reprise repart du début.

enum DlStatus { queued, downloading, paused, done, error }

/// Taille lisible : « 850 Mo », « 1.4 Go ».
String fmtMb(int bytes) {
  final mb = bytes / 1048576;
  if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(1)} Go';
  return '${mb.toStringAsFixed(mb >= 100 ? 0 : 1)} Mo';
}

class DownloadItem {
  DownloadItem({
    required this.id,
    required this.title,
    required this.url,
    required this.fileName,
    this.totalBytes = 0,
    this.poster,
    this.received = 0,
    this.status = DlStatus.queued,
    this.error,
  });

  final String id, title, url, fileName;
  final String? poster, error;
  final int totalBytes, received;
  final DlStatus status;

  double get progress => totalBytes > 0 ? (received / totalBytes).clamp(0.0, 1.0) : 0;

  DownloadItem copyWith({
    int? totalBytes,
    int? received,
    DlStatus? status,
    String? error,
    bool clearError = false,
  }) =>
      DownloadItem(
        id: id,
        title: title,
        url: url,
        fileName: fileName,
        poster: poster,
        totalBytes: totalBytes ?? this.totalBytes,
        received: received ?? this.received,
        status: status ?? this.status,
        error: clearError ? null : (error ?? this.error),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'url': url,
        'fileName': fileName,
        'poster': poster,
        'totalBytes': totalBytes,
        'received': received,
        'status': status.name,
        'error': error,
      };

  factory DownloadItem.fromMap(Map m) => DownloadItem(
        id: m['id'] as String,
        title: (m['title'] ?? '') as String,
        url: (m['url'] ?? '') as String,
        fileName: (m['fileName'] ?? 'fichier') as String,
        poster: m['poster'] as String?,
        totalBytes: (m['totalBytes'] ?? 0) as int,
        received: (m['received'] ?? 0) as int,
        status: DlStatus.values.firstWhere(
          (s) => s.name == m['status'],
          orElse: () => DlStatus.error,
        ),
        error: m['error'] as String?,
      );
}

Box get _box => Hive.box('app');

class DownloadsNotifier extends StateNotifier<List<DownloadItem>> {
  DownloadsNotifier(this._ref) : super(_load());

  final Ref _ref;
  final Map<String, CancelToken> _tokens = {};
  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 60), // délai entre deux morceaux reçus
    followRedirects: true,
    maxRedirects: 5,
    headers: {'User-Agent': 'Flixbay/1.0'},
  ));

  static List<DownloadItem> _load() {
    final raw = _box.get('downloads');
    if (raw is! List) return [];
    return raw.whereType<Map>().map((m) {
      final it = DownloadItem.fromMap(m);
      // Interrompu par la fermeture de l'appli : mis en pause, on le reprend avec ▶.
      if (it.status == DlStatus.downloading || it.status == DlStatus.queued) {
        return it.copyWith(status: DlStatus.paused);
      }
      return it;
    }).toList();
  }

  void _save() => _box.put('downloads', state.map((e) => e.toMap()).toList());

  void _patch(String id, DownloadItem Function(DownloadItem) f) {
    state = [for (final e in state) e.id == id ? f(e) : e];
  }

  DownloadItem? _find(String id) => state.where((e) => e.id == id).firstOrNull;

  static String _safeName(String name) => name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

  Future<Directory> _dir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/downloads');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Chemin du fichier téléchargé (utilisé par le lecteur hors ligne).
  Future<String> localPath(DownloadItem d) async => '${(await _dir()).path}/${_safeName(d.fileName)}';

  /// Lance un téléchargement (ou le reprend s'il existe déjà).
  Future<void> start(DownloadItem item) async {
    final existing = _find(item.id);
    if (existing != null) {
      if (existing.status == DlStatus.paused || existing.status == DlStatus.error) {
        await resume(item.id);
      }
      return; // déjà en cours ou terminé
    }
    state = [item.copyWith(status: DlStatus.queued, received: 0, clearError: true), ...state];
    _save();
    await _run(item.id);
  }

  Future<void> resume(String id) async {
    final it = _find(id);
    if (it == null || it.status == DlStatus.downloading || it.status == DlStatus.done) return;
    _patch(id, (e) => e.copyWith(status: DlStatus.queued, clearError: true));
    await _run(id);
  }

  void pause(String id) {
    _tokens[id]?.cancel('pause');
  }

  Future<void> remove(String id) async {
    final it = _find(id);
    _tokens[id]?.cancel('suppression');
    state = state.where((e) => e.id != id).toList();
    _save();
    if (it != null) {
      try {
        final path = await localPath(it);
        for (final p in [path, '$path.part']) {
          final f = File(p);
          if (await f.exists()) await f.delete();
        }
      } catch (_) {}
    }
  }

  /// Message lisible si l'adresse n'est pas téléchargeable, sinon null.
  static String? _checkUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return 'Adresse invalide.';
    switch (uri.scheme.toLowerCase()) {
      case 'https':
      case 'http':
        return null;
      case 'ftp':
        return 'Le téléchargement FTP n’est pas pris en charge par cette version.';
      case 'rtmp':
      case 'rtsp':
        return 'Flux en direct (${uri.scheme}) : lecture seulement, pas de téléchargement.';
      default:
        return 'Protocole « ${uri.scheme} » non pris en charge.';
    }
  }

  static String _explain(DioException e) {
    final code = e.response?.statusCode;
    if (code != null) return 'Le serveur répond avec l’erreur $code.';
    final detail = '${e.error ?? ''} ${e.message ?? ''}';
    if (detail.contains('Cleartext')) {
      return 'Lien http bloqué par Android. Mettez à jour l’appli ou utilisez un lien https.';
    }
    if (e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.receiveTimeout) {
      return 'Délai dépassé. Vérifiez votre connexion.';
    }
    return 'Connexion impossible. Réessayez.';
  }

  /// « bytes 100-999/1000 » -> 1000
  static int _totalFromRange(String? header) {
    final m = RegExp(r'/(\d+)$').firstMatch(header ?? '');
    return m == null ? 0 : int.parse(m.group(1)!);
  }

  Future<void> _run(String id) async {
    final item = _find(id);
    if (item == null) return;

    final bad = _checkUrl(item.url);
    if (bad != null) {
      _patch(id, (e) => e.copyWith(status: DlStatus.error, error: bad));
      _save();
      return;
    }

    final token = CancelToken();
    _tokens[id] = token;
    _patch(id, (e) => e.copyWith(status: DlStatus.downloading, clearError: true));

    IOSink? sink;
    try {
      final path = await localPath(item);
      final part = File('$path.part');
      var offset = await part.exists() ? await part.length() : 0;

      Response<ResponseBody> res = await _open(item.url, offset, token);
      if (res.statusCode == 416) {
        // Reprise impossible : on repart de zéro.
        if (await part.exists()) await part.delete();
        offset = 0;
        res = await _open(item.url, 0, token);
      }
      final resumed = res.statusCode == 206 && offset > 0;
      if (!resumed) offset = 0; // le serveur renvoie tout le fichier

      var total = resumed
          ? _totalFromRange(res.headers.value('content-range'))
          : int.tryParse(res.headers.value('content-length') ?? '') ?? 0;
      if (total == 0) total = item.totalBytes;

      var received = offset;
      var lastUi = DateTime.fromMillisecondsSinceEpoch(0);
      sink = part.openWrite(mode: resumed ? FileMode.append : FileMode.write);

      await for (final chunk in res.data!.stream) {
        sink.add(chunk);
        received += chunk.length;
        _ref.read(usageProvider.notifier).add(chunk.length); // compteur de data
        final now = DateTime.now();
        if (now.difference(lastUi).inMilliseconds >= 400) {
          lastUi = now;
          final r = received, t = total;
          _patch(id, (e) => e.copyWith(received: r, totalBytes: t));
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;

      await part.rename(path);
      final size = await File(path).length();
      _patch(id, (e) => e.copyWith(status: DlStatus.done, received: size, totalBytes: size, clearError: true));
    } on DioException catch (e) {
      await sink?.close();
      sink = null;
      if (CancelToken.isCancel(e)) {
        if (_find(id) != null) _patch(id, (x) => x.copyWith(status: DlStatus.paused));
      } else {
        _patch(id, (x) => x.copyWith(status: DlStatus.error, error: _explain(e)));
      }
    } catch (_) {
      await sink?.close();
      sink = null;
      _patch(id, (x) => x.copyWith(status: DlStatus.error, error: 'Enregistrement impossible sur ce téléphone.'));
    } finally {
      _tokens.remove(id);
      _save();
    }
  }

  Future<Response<ResponseBody>> _open(String url, int offset, CancelToken token) => _dio.get<ResponseBody>(
        url,
        cancelToken: token,
        options: Options(
          responseType: ResponseType.stream,
          headers: offset > 0 ? {'Range': 'bytes=$offset-'} : null,
          validateStatus: (s) => s != null && (s < 400 || s == 416),
        ),
      );
}

final downloadsProvider = StateNotifierProvider<DownloadsNotifier, List<DownloadItem>>(
  (ref) => DownloadsNotifier(ref),
);

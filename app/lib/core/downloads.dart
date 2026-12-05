import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';
import '../providers/settings.dart';

enum DlStatus { queued, downloading, paused, done, error }

String fmtMb(int bytes) => '${(bytes / 1048576).toStringAsFixed(1)} Mo';

class DownloadItem {
  DownloadItem({
    required this.id,
    required this.title,
    required this.url,
    required this.fileName,
    required this.totalBytes,
    this.poster,
    this.received = 0,
    this.status = DlStatus.queued,
  });

  final String id, title, url, fileName;
  final String? poster;
  final int totalBytes;
  int received;
  DlStatus status;

  double get progress =>
      totalBytes <= 0 ? 0.0 : (received / totalBytes).clamp(0.0, 1.0).toDouble();

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'url': url,
        'fileName': fileName,
        'poster': poster,
        'totalBytes': totalBytes,
        'received': received,
        'status': status.name,
      };

  factory DownloadItem.fromJson(Map<String, dynamic> j) => DownloadItem(
        id: j['id'],
        title: j['title'] ?? '',
        url: j['url'],
        fileName: j['fileName'],
        poster: j['poster'],
        totalBytes: (j['totalBytes'] ?? 0).toInt(),
        received: (j['received'] ?? 0).toInt(),
        status: DlStatus.values.firstWhere(
          (s) => s.name == j['status'],
          orElse: () => DlStatus.paused,
        ),
      );
}

/// Gestionnaire de téléchargements : reprise après coupure (en-tête Range),
/// pause, suppression, comptage de la data consommée.
class DownloadsNotifier extends StateNotifier<List<DownloadItem>> {
  DownloadsNotifier(this._ref) : super(_load());

  final Ref _ref;
  final Map<String, CancelToken> _tokens = {};
  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 20),
    receiveTimeout: const Duration(seconds: 60),
  ));

  static List<DownloadItem> _load() {
    final raw = Hive.box('app').get('downloads');
    if (raw == null) return [];
    final list = (jsonDecode(raw) as List)
        .map((e) => DownloadItem.fromJson(e))
        .toList();
    // Après un redémarrage de l'app, rien ne tourne : on met en pause.
    for (final d in list) {
      if (d.status == DlStatus.downloading || d.status == DlStatus.queued) {
        d.status = DlStatus.paused;
      }
    }
    return list;
  }

  void _save() => Hive.box('app')
      .put('downloads', jsonEncode(state.map((e) => e.toJson()).toList()));

  void _refresh() {
    state = [...state];
    _save();
  }

  DownloadItem? byId(String id) {
    for (final d in state) {
      if (d.id == id) return d;
    }
    return null;
  }

  Future<String> localPath(DownloadItem item) async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/downloads');
    if (!await dir.exists()) await dir.create(recursive: true);
    return '${dir.path}/${item.fileName}';
  }

  Future<void> start(DownloadItem item) async {
    if (byId(item.id) == null) state = [...state, item];
    await _run(item.id);
  }

  Future<void> resume(String id) => _run(id);

  void pause(String id) => _tokens[id]?.cancel('pause');

  Future<void> remove(String id) async {
    _tokens[id]?.cancel('remove');
    final item = byId(id);
    if (item != null) {
      final f = File(await localPath(item));
      if (await f.exists()) await f.delete();
    }
    state = state.where((d) => d.id != id).toList();
    _save();
  }

  Future<void> _run(String id, {bool retried = false}) async {
    final item = byId(id);
    if (item == null || _tokens.containsKey(id)) return;

    final file = File(await localPath(item));
    final existing = await file.exists() ? await file.length() : 0;
    if (item.totalBytes > 0 && existing >= item.totalBytes) {
      item.received = existing;
      item.status = DlStatus.done;
      _refresh();
      return;
    }

    final token = CancelToken();
    _tokens[id] = token;
    item.status = DlStatus.downloading;
    item.received = existing;
    _refresh();

    var last = existing;
    var pending = 0;
    var lastUi = DateTime.now();
    var restart = false;

    try {
      final resp = await _dio.download(
        item.url,
        file.path,
        cancelToken: token,
        deleteOnError: false,
        fileAccessMode:
            existing > 0 ? FileAccessMode.append : FileAccessMode.write,
        options: Options(
          headers: existing > 0
              ? <String, dynamic>{'Range': 'bytes=$existing-'}
              : <String, dynamic>{},
        ),
        onReceiveProgress: (rec, total) {
          final now = existing + rec;
          pending += now - last;
          last = now;
          item.received = now;
          if (DateTime.now().difference(lastUi).inMilliseconds > 400) {
            lastUi = DateTime.now();
            _ref.read(usageProvider.notifier).add(pending);
            pending = 0;
            state = [...state];
          }
        },
      );
      if (existing > 0 && resp.statusCode == 200 && !retried) {
        // Le serveur a ignoré la reprise : le fichier est corrompu, on recommence.
        await file.delete();
        item.received = 0;
        restart = true;
      } else {
        item.status = DlStatus.done;
        if (item.totalBytes > 0) item.received = item.totalBytes;
      }
    } on DioException catch (e) {
      item.status = CancelToken.isCancel(e) ? DlStatus.paused : DlStatus.error;
    } catch (_) {
      item.status = DlStatus.error;
    } finally {
      if (pending > 0) _ref.read(usageProvider.notifier).add(pending);
      _tokens.remove(id);
      _refresh();
    }
    if (restart) await _run(id, retried: true);
  }
}

final downloadsProvider =
    StateNotifierProvider<DownloadsNotifier, List<DownloadItem>>(
        (ref) => DownloadsNotifier(ref));

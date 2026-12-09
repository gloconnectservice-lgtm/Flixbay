import 'dart:io';
import 'package:archive/archive_io.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../core/theme.dart';
import '../widgets/poster.dart';

/// Lecteur d'images pour webtoons et bandes dessinées : défilement vertical continu.
/// Deux sources possibles :
///  - [pages] : adresses d'images, lues en ligne ;
///  - [localPath] : dossier d'images téléchargées, ou fichier .cbz / .zip (lu hors ligne).
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({super.key, required this.title, this.pages = const [], this.localPath});
  final String title;
  final List<String> pages;
  final String? localPath;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  List<String>? _files; // images locales, dans l'ordre de lecture
  String? _error;
  bool _bars = true;
  final ValueNotifier<int> _seen = ValueNotifier<int>(1);

  bool get _isLocal => widget.localPath != null;
  int get _total => _isLocal ? (_files?.length ?? 0) : widget.pages.length;

  @override
  void initState() {
    super.initState();
    if (_isLocal) _loadLocal();
  }

  @override
  void dispose() {
    _seen.dispose();
    super.dispose();
  }

  static bool _isImage(String path) => RegExp(r'\.(jpe?g|png|webp|gif)$', caseSensitive: false).hasMatch(path);

  /// Tri « naturel » : page2 avant page10.
  static int _natural(String a, String b) {
    final re = RegExp(r'(\d+)|(\D+)');
    final x = re.allMatches(a.toLowerCase()).map((m) => m[0]!).toList();
    final y = re.allMatches(b.toLowerCase()).map((m) => m[0]!).toList();
    for (var i = 0; i < x.length && i < y.length; i++) {
      final nx = int.tryParse(x[i]);
      final ny = int.tryParse(y[i]);
      final c = (nx != null && ny != null) ? nx.compareTo(ny) : x[i].compareTo(y[i]);
      if (c != 0) return c;
    }
    return x.length.compareTo(y.length);
  }

  Future<void> _loadLocal() async {
    try {
      final p = widget.localPath!;
      Directory dir;
      if (await Directory(p).exists()) {
        dir = Directory(p);
      } else if (await File(p).exists()) {
        // Archive .cbz : décompressée une seule fois dans le dossier temporaire
        final tmp = await getTemporaryDirectory();
        final name = p.split(RegExp(r'[\\/]')).last.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
        dir = Directory('${tmp.path}/reader/$name');
        if (!await dir.exists() || await dir.list().isEmpty) {
          await dir.create(recursive: true);
          await extractFileToDisk(p, dir.path);
        }
      } else {
        throw Exception('introuvable');
      }
      final imgs = <String>[];
      await for (final e in dir.list(recursive: true)) {
        if (e is File && _isImage(e.path)) imgs.add(e.path);
      }
      if (imgs.isEmpty) throw Exception('aucune image');
      imgs.sort(_natural);
      if (mounted) setState(() => _files = imgs);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Impossible d’ouvrir ce fichier. Il est peut-être incomplet ou ce n’est pas une bande dessinée.');
      }
    }
  }

  void _mark(int page) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && page > _seen.value) _seen.value = page;
    });
  }

  Widget _page(int i) {
    final broken = SizedBox(
      height: 120,
      child: Center(child: Text('Page ${i + 1} indisponible', style: const TextStyle(color: Colors.white54))),
    );
    if (_isLocal) {
      return Image.file(
        File(_files![i]),
        width: double.infinity,
        fit: BoxFit.fitWidth,
        cacheWidth: 1080,
        errorBuilder: (_, __, ___) => broken,
      );
    }
    return CachedNetworkImage(
      imageUrl: widget.pages[i],
      cacheManager: flixbayImageCache,
      width: double.infinity,
      fit: BoxFit.fitWidth,
      memCacheWidth: 1080,
      placeholder: (_, __) => const SizedBox(
        height: 320,
        child: Center(child: CircularProgressIndicator(color: kRed)),
      ),
      errorWidget: (_, __, ___) => broken,
    );
  }

  Widget _content() {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      );
    }
    if (_isLocal && _files == null) {
      return const Center(child: CircularProgressIndicator(color: kRed));
    }
    if (_total == 0) {
      return const Center(child: Text('Aucune page à afficher.'));
    }
    return ListView.builder(
      cacheExtent: 1500,
      itemCount: _total,
      itemBuilder: (_, i) {
        _mark(i + 1);
        return _page(i);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _bars ? AppBar(title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis)) : null,
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => setState(() => _bars = !_bars), // un toucher masque ou affiche la barre
          child: Stack(children: [
            Positioned.fill(child: _content()),
            if (_total > 0)
              Positioned(
                right: 12,
                bottom: 12,
                child: ValueListenableBuilder<int>(
                  valueListenable: _seen,
                  builder: (_, v, __) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: kSurface, borderRadius: BorderRadius.circular(12)),
                    child: Text('$v / $_total', style: const TextStyle(fontSize: 12, color: Colors.white70)),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

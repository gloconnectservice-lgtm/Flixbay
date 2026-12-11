import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import '../core/theme.dart';
import '../models/title.dart';

final _imgExt = RegExp(r'\.(jpe?g|png|webp|gif|bmp)$', caseSensitive: false);
final _cbzExt = RegExp(r'\.cbz(?:[?#].*)?$', caseSensitive: false);

/// Ouvre une BD / un webtoon depuis un résultat (planches en ligne ou fichier .cbz).
void openComicHit(BuildContext context, SearchHit hit) {
  final vertical = hit.kind == 'webtoon';
  if (hit.pages.isNotEmpty) {
    context.push('/reader', extra: {'title': hit.title, 'pages': hit.pages, 'vertical': vertical});
    return;
  }
  for (final f in hit.files) {
    if (_cbzExt.hasMatch(f.name) || _cbzExt.hasMatch(f.url)) {
      context.push('/reader', extra: {'title': hit.title, 'source': f.url, 'local': false, 'vertical': vertical});
      return;
    }
  }
  ScaffoldMessenger.of(context)
      .showSnackBar(const SnackBar(content: Text('Aucune page disponible pour ce titre.')));
}

/// Tri « naturel » : page2 avant page10.
int _natural(String a, String b) {
  final re = RegExp(r'(\d+)|(\D+)');
  final x = re.allMatches(a.toLowerCase()).map((m) => m[0]!).toList();
  final y = re.allMatches(b.toLowerCase()).map((m) => m[0]!).toList();
  for (var i = 0; i < x.length && i < y.length; i++) {
    final n = int.tryParse(x[i]);
    final m = int.tryParse(y[i]);
    final c = (n != null && m != null) ? n.compareTo(m) : x[i].compareTo(y[i]);
    if (c != 0) return c;
  }
  return x.length.compareTo(y.length);
}

/// Ouvre une archive .cbz (zip d'images) → pages triées. Exécuté dans un isolate.
List<Uint8List> _extractCbz(String path) {
  final archive = ZipDecoder().decodeBytes(File(path).readAsBytesSync());
  final files = archive.files
      .where((f) => f.isFile && _imgExt.hasMatch(f.name) && !f.name.contains('__MACOSX'))
      .toList()
    ..sort((a, b) => _natural(a.name, b.name));
  return [for (final f in files) Uint8List.fromList(f.content as List<int>)];
}

/// Lecteur Manga / Webtoon / BD.
///  - [pages] : adresses d'images (lecture en ligne) ;
///  - [source] : fichier .cbz (adresse https, ou chemin local si [local]).
/// [vertical] = défilement continu (webtoon) ; sinon page par page avec zoom.
/// Le bouton de la barre du haut permet de passer d'un mode à l'autre.
class ComicReaderScreen extends StatefulWidget {
  const ComicReaderScreen({
    super.key,
    required this.title,
    this.pages = const [],
    this.vertical = true,
    this.source,
    this.local = false,
  });

  final String title;
  final List<String> pages;
  final bool vertical;
  final String? source;
  final bool local;

  @override
  State<ComicReaderScreen> createState() => _ComicReaderScreenState();
}

class _ComicReaderScreenState extends State<ComicReaderScreen> {
  List<Uint8List>? _mem; // pages extraites d'un CBZ
  String? _error;
  double? _progress;
  late bool _paged = !widget.vertical;
  int _cur = 0;

  int get _count => _mem?.length ?? widget.pages.length;

  @override
  void initState() {
    super.initState();
    if (widget.pages.isEmpty) _loadCbz();
  }

  Future<void> _loadCbz() async {
    setState(() {
      _error = null;
      _progress = null;
    });
    try {
      final src = widget.source;
      if (src == null || src.isEmpty) throw 'source manquante';
      var path = src;
      if (!widget.local) {
        final dir = await getTemporaryDirectory();
        path = '${dir.path}/reader_${src.hashCode}.cbz';
        if (!File(path).existsSync()) {
          await Dio().download(src, '$path.part', onReceiveProgress: (r, t) {
            if (mounted && t > 0) setState(() => _progress = r / t);
          });
          await File('$path.part').rename(path);
        }
      }
      final imgs = await compute(_extractCbz, path);
      if (imgs.isEmpty) throw 'archive vide';
      if (mounted) setState(() => _mem = imgs);
    } catch (_) {
      if (mounted) setState(() => _error = 'Impossible d’ouvrir cette bande dessinée.');
    }
  }

  Widget _page(int i, BoxFit fit) {
    final mem = _mem;
    if (mem != null) {
      return Image.memory(mem[i], fit: fit, width: double.infinity, cacheWidth: 1080, gaplessPlayback: true);
    }
    return CachedNetworkImage(
      imageUrl: widget.pages[i],
      fit: fit,
      width: double.infinity,
      placeholder: (_, __) =>
          const SizedBox(height: 360, child: Center(child: CircularProgressIndicator(color: kRed))),
      errorWidget: (_, __, ___) =>
          const SizedBox(height: 120, child: Center(child: Icon(Icons.broken_image_outlined))),
    );
  }

  Widget _body() {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.error_outline, color: kRed, size: 40),
            const SizedBox(height: 12),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: _loadCbz, child: const Text('Réessayer')),
          ]),
        ),
      );
    }
    if (_count == 0) {
      if (widget.pages.isEmpty && widget.source == null) {
        return const Center(child: Text('Aucune page disponible pour ce titre.'));
      }
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CircularProgressIndicator(color: kRed, value: _progress),
          if (_progress != null) ...[
            const SizedBox(height: 12),
            Text('Téléchargement ${(_progress! * 100).round()} %'),
          ],
        ]),
      );
    }
    if (_paged) {
      return PageView.builder(
        itemCount: _count,
        onPageChanged: (i) => setState(() => _cur = i),
        itemBuilder: (_, i) => InteractiveViewer(
          minScale: 1,
          maxScale: 4,
          child: Center(child: _page(i, BoxFit.contain)),
        ),
      );
    }
    return ListView.builder(
      cacheExtent: 1500,
      itemCount: _count,
      itemBuilder: (_, i) => _page(i, BoxFit.fitWidth),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text(
          _paged && _count > 0 ? '${widget.title}  ${_cur + 1}/$_count' : widget.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (_count > 0)
            IconButton(
              tooltip: _paged ? 'Défilement vertical' : 'Page par page',
              icon: Icon(_paged ? Icons.view_day_outlined : Icons.auto_stories_outlined),
              onPressed: () => setState(() {
                _paged = !_paged;
                _cur = 0;
              }),
            ),
        ],
      ),
      body: _body(),
    );
  }
}

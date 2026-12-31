import 'media_preview.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/downloads.dart';
import '../core/theme.dart';
import 'browser_screen.dart';

/// Résultats d'Internet Archive (contenus sous licence libre ou du domaine public)
/// présentés en affiches. [site] peut viser une collection : archive.org/details/nom
class ArchiveResults extends ConsumerStatefulWidget {
  const ArchiveResults({super.key, required this.site, required this.query});
  final String site;
  final String query;

  @override
  ConsumerState<ArchiveResults> createState() => _ArchiveResultsState();
}

class _ArchiveResultsState extends ConsumerState<ArchiveResults> {
  final _dio = Dio(BaseOptions(receiveTimeout: const Duration(seconds: 30)));
  late final Future<List> _search = _load();

  Future<List> _load() async {
    final collection = RegExp(r'/details/([\w.\-]+)').firstMatch(widget.site)?.group(1);
    final words = widget.query.replaceAll(RegExp(r'[^\p{L}\p{N} ]', unicode: true), ' ').trim();
    final res = await _dio.get('https://archive.org/advancedsearch.php', queryParameters: {
      'q': '($words) AND mediatype:movies AND licenseurl:*creativecommons*'
          '${collection == null ? '' : ' AND collection:$collection'}',
      'fl[]': ['identifier', 'title', 'year'],
      'sort[]': 'downloads desc',
      'rows': 40,
      'output': 'json',
    }, options: Options(listFormat: ListFormat.multi));
    return res.data['response']['docs'] as List;
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _open(String id, String title) async {
    try {
      final res = await _dio.get('https://archive.org/metadata/$id');
      final files = (res.data['files'] as List)
          .where((f) => '${f['name']}'.toLowerCase().endsWith('.mp4'))
          .toList();
      if (!mounted) return;
      if (files.isEmpty) return _say('Aucune vidéo lisible pour ce titre.');
      final name = '${files.first['name']}';
      final url = Uri(scheme: 'https', host: 'archive.org', pathSegments: [
        'download', id, ...name.split('/')
      ]).toString();
      final wanted = await Navigator.of(context).push<bool>(MaterialPageRoute(
          fullscreenDialog: true, builder: (_) => PreviewPage(url, title, const {})));
      if (wanted != true || !mounted) return;
      var clean = title.replaceAll(RegExp(r'[\\/:*?"<>|\n\r]'), ' ').trim();
      if (clean.length > 80) clean = clean.substring(0, 80).trim();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      ref.read(downloadsProvider.notifier).start(DownloadItem(
          id: 'ia_$stamp', title: '$clean.mp4', url: url, fileName: '$clean ($stamp).mp4'));
      _say('Ajouté aux téléchargements');
    } catch (_) {
      if (mounted) _say('Internet Archive ne répond pas.');
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List>(
        future: _search,
        builder: (_, snap) {
          if (snap.hasError) return const Center(child: Text('Recherche indisponible.'));
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator(color: kRed));
          }
          final docs = snap.data!;
          if (docs.isEmpty) return const Center(child: Text('Aucun résultat libre.'));
          return GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2, childAspectRatio: 0.72, mainAxisSpacing: 14, crossAxisSpacing: 12),
            itemCount: docs.length,
            itemBuilder: (_, i) {
              final id = '${docs[i]['identifier']}';
              final title = '${docs[i]['title'] ?? id}';
              return InkWell(
                onTap: () => _open(id, title),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: CachedNetworkImage(
                        imageUrl: 'https://archive.org/services/img/$id',
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) =>
                            const Center(child: Icon(Icons.movie, size: 48, color: kRed)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text('${docs[i]['year'] ?? ''}',
                      style: const TextStyle(fontSize: 12, color: Colors.white54)),
                ]),
              );
            },
          );
        },
      );
}

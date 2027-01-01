import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/downloads.dart';
import '../core/theme.dart';
import 'media_preview.dart';

const _ua = {'User-Agent': 'Flixbay/1.0 (application Android)'};
final _dio = Dio(BaseOptions(headers: _ua, receiveTimeout: const Duration(seconds: 30)));

class _Video {
  _Video(this.title, this.image, this.credit, this.url, {this.archiveId});
  final String title, image, credit, url;
  final String? archiveId;
}

Future<List<_Video>> _archive(String query) async {
  final res = await _dio.get('https://archive.org/advancedsearch.php', queryParameters: {
    'q': '$query AND mediatype:movies AND licenseurl:*creativecommons*',
    'fl[]': ['identifier', 'title', 'creator', 'licenseurl'],
    'sort[]': 'downloads desc',
    'rows': 20,
    'output': 'json',
  }, options: Options(listFormat: ListFormat.multi));
  return [
    for (final d in res.data['response']['docs'] as List)
      _Video(
          '${d['title'] ?? d['identifier']}',
          'https://archive.org/services/img/${d['identifier']}',
          'Internet Archive · ${d['creator'] ?? 'auteur non indiqué'} · ${'${d['licenseurl']}'.contains('publicdomain') ? 'Domaine public' : 'Creative Commons'}',
          '',
          archiveId: '${d['identifier']}')
  ];
}

Future<List<_Video>> _commons(String query) async {
  final res = await _dio.get('https://commons.wikimedia.org/w/api.php', queryParameters: {
    'action': 'query',
    'format': 'json',
    'generator': 'search',
    'gsrsearch': 'filetype:video $query',
    'gsrnamespace': 6,
    'gsrlimit': 20,
    'prop': 'imageinfo',
    'iiprop': 'url|extmetadata',
    'iiurlwidth': 320,
  });
  final pages = (res.data['query']?['pages'] ?? {}) as Map;
  String plain(dynamic v) => '${v ?? ''}'.replaceAll(RegExp(r'<[^>]*>'), '').trim();
  return [
    for (final p in pages.values)
      if (RegExp(r'\.(webm|mp4)$', caseSensitive: false).hasMatch('${p['imageinfo']?[0]?['url']}'))
        _Video(
            '${p['title']}'.replaceFirst('File:', '').replaceAll(RegExp(r'\.\w+$'), ''),
            '${p['imageinfo'][0]['thumburl'] ?? ''}',
            'Wikimedia · ${plain(p['imageinfo'][0]['extmetadata']?['Artist']?['value'])} · ${plain(p['imageinfo'][0]['extmetadata']?['LicenseShortName']?['value'])}',
            '${p['imageinfo'][0]['url']}')
  ];
}

/// Vidéos libres : rangées par thème et recherche dans les deux sources.
class LibreScreen extends ConsumerStatefulWidget {
  const LibreScreen({super.key});

  @override
  ConsumerState<LibreScreen> createState() => _LibreScreenState();
}

class _LibreScreenState extends ConsumerState<LibreScreen> {
  static final _rows = <String, Future<List<_Video>> Function()>{
    'Films complets': () => _archive('collection:feature_films'),
    'Animés et dessins animés': () => _archive('collection:animationandcartoons'),
    'Documentaires': () => _archive('subject:documentary'),
    'Nature': () => _commons('nature'),
    'Voyage': () => _commons('travel'),
    'Animaux': () => _commons('animals'),
  };
  late Map<String, Future<List<_Video>>> _data = _defaults();

  Map<String, Future<List<_Video>>> _defaults() =>
      {for (final e in _rows.entries) e.key: e.value()};

  void _search(String text) {
    final q = text.replaceAll(RegExp(r'[^\p{L}\p{N} ]', unicode: true), ' ').trim();
    setState(() => _data = q.isEmpty
        ? _defaults()
        : {'Internet Archive': _archive('($q)'), 'Wikimedia Commons': _commons(q)});
  }

  void _say(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _open(_Video v) async {
    try {
      var url = v.url;
      if (v.archiveId != null) {
        final res = await _dio.get('https://archive.org/metadata/${v.archiveId}');
        final file = (res.data['files'] as List)
            .firstWhere((f) => '${f['name']}'.toLowerCase().endsWith('.mp4'), orElse: () => null);
        if (!mounted) return;
        if (file == null) return _say('Aucune vidéo lisible pour ce titre.');
        url = Uri(scheme: 'https', host: 'archive.org', pathSegments: [
          'download', v.archiveId!, ...'${file['name']}'.split('/')
        ]).toString();
      }
      if (!mounted) return;
      final wanted = await Navigator.of(context).push<bool>(MaterialPageRoute(
          builder: (_) => PreviewPage(url, '${v.title}\n${v.credit}', _ua)));
      if (wanted != true || !mounted) return;
      var name = v.title.replaceAll(RegExp(r'[\\/:*?"<>|\n\r]'), ' ').trim();
      if (name.length > 80) name = name.substring(0, 80).trim();
      final ext = url.toLowerCase().endsWith('.webm') ? 'webm' : 'mp4';
      final stamp = DateTime.now().millisecondsSinceEpoch;
      downloadHeaders[url] = _ua;
      ref.read(downloadsProvider.notifier).start(DownloadItem(
          id: 'libre_$stamp', title: '$name.$ext', url: url, fileName: '$name ($stamp).$ext'));
      _say('Ajouté aux téléchargements');
    } catch (_) {
      if (mounted) _say('Source indisponible.');
    }
  }

  Widget _card(_Video v) => SizedBox(
        width: 170,
        child: InkWell(
          onTap: () => _open(v),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: CachedNetworkImage(
                imageUrl: v.image,
                httpHeaders: _ua,
                width: 170,
                height: 110,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) => const SizedBox(
                    height: 110, child: Center(child: Icon(Icons.movie, color: kRed))),
              ),
            ),
            const SizedBox(height: 4),
            Text(v.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            Text(v.credit, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10, color: Colors.white54)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Vidéos libres')),
        body: ListView(padding: const EdgeInsets.all(12), children: [
          TextField(
            textInputAction: TextInputAction.search,
            onSubmitted: _search,
            decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Chercher (en anglais de préférence)',
                border: OutlineInputBorder()),
          ),
          for (final e in _data.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
              child: Text(e.key, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            ),
            SizedBox(
              height: 170,
              child: FutureBuilder<List<_Video>>(
                future: e.value,
                builder: (_, s) {
                  if (s.hasError) return const Center(child: Text('Source indisponible.'));
                  if (!s.hasData) {
                    return const Center(child: CircularProgressIndicator(color: kRed));
                  }
                  if (s.data!.isEmpty) return const Center(child: Text('Aucun résultat.'));
                  return ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: s.data!.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (_, i) => _card(s.data![i]),
                  );
                },
              ),
            ),
          ],
        ]),
      );
}

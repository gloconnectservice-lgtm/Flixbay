import 'media_preview.dart';
import 'dart:convert';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/config.dart';
import '../core/downloads.dart';
import '../core/theme.dart';
import '../providers/session.dart';
import 'browser_screen.dart';

final _api = Dio(BaseOptions(baseUrl: apiBaseUrl));
final _media = RegExp(r'\.(mp4|mkv|mov|webm|mp3|m4a|aac|ogg|wav)(\?|$)', caseSensitive: false);

class _Item {
  _Item(this.title, this.image, this.url);
  final String title, image, url;
}

String _decode(String s) => s
    .replaceAll('<![CDATA[', '')
    .replaceAll(']]>', '')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&amp;', '&')
    .trim();

/// Comprend les flux JSON (liste ou « items ») et RSS / Atom.
List<_Item> _parse(String body) {
  final text = body.trim();
  if (text.startsWith('{') || text.startsWith('[')) {
    final data = jsonDecode(text);
    final list = data is List
        ? data
        : (data['items'] ?? data['results'] ?? data['data'] ?? data['videos'] ?? []) as List;
    return list.whereType<Map>().map((m) {
      String pick(List<String> keys) {
        for (final k in keys) {
          if (m[k] is String && (m[k] as String).isNotEmpty) return m[k] as String;
        }
        return '';
      }

      final att = m['attachments'];
      final file = att is List && att.isNotEmpty && att.first is Map ? '${att.first['url'] ?? ''}' : '';
      return _Item(pick(['title', 'name']), pick(['image', 'thumbnail', 'poster', 'banner_image']),
          file.isNotEmpty ? file : pick(['video', 'file', 'url', 'link']));
    }).where((e) => e.url.isNotEmpty).toList();
  }
  return RegExp(r'<(item|entry)[\s>][\s\S]*?</\1>').allMatches(text).map((match) {
    final x = match.group(0)!;
    String find(String pattern) => _decode(RegExp(pattern).firstMatch(x)?.group(1) ?? '');
    var url = find(r'<(?:enclosure|media:content)[^>]*\surl="([^"]+\.(?:mp4|mkv|mov|webm|mp3|m4a|ogg)[^"]*)"');
    if (url.isEmpty) url = find(r'<link>([\s\S]*?)</link>');
    if (url.isEmpty) url = find(r'<link[^>]*href="([^"]+)"');
    var image = find(r'<media:thumbnail[^>]*\surl="([^"]+)"');
    if (image.isEmpty) image = find(r'<itunes:image[^>]*href="([^"]+)"');
    if (image.isEmpty) image = find(r'<img[^>]*src=(?:"|&quot;)([^"&]+)');
    return _Item(find(r'<title[^>]*>([\s\S]*?)</title>'), image, url);
  }).where((e) => e.url.isNotEmpty).toList();
}

/// Affiche le flux réglé par l'administrateur ; sans flux, garde l'affichage habituel.
class FeedGate extends ConsumerStatefulWidget {
  const FeedGate({super.key, required this.query, required this.child});
  final String query;
  final Widget child;

  @override
  ConsumerState<FeedGate> createState() => _FeedGateState();
}

class _FeedGateState extends ConsumerState<FeedGate> {
  late Future<List<_Item>?> _items = _load();

  @override
  void didUpdateWidget(FeedGate old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query) _items = _load();
  }

  Future<List<_Item>?> _load() async {
    String feed;
    try {
      feed = '${(await _api.get('/api/open-feed')).data['url'] ?? ''}';
    } catch (_) {
      return null;
    }
    if (feed.isEmpty) return null;
    final res = await Dio().get<String>(
        feed.replaceAll('{q}', Uri.encodeQueryComponent(widget.query)),
        options: Options(responseType: ResponseType.plain));
    final all = _parse(res.data ?? '');
    // Sans « {q} », la recherche filtre les titres du flux
    if (feed.contains('{q}')) return all;
    final q = widget.query.toLowerCase();
    return all.where((e) => e.title.toLowerCase().contains(q)).toList();
  }

  Future<void> _open(_Item item) async {
    if (!_media.hasMatch(item.url)) {
      await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => SitePage(item.title, item.url)));
      return;
    }
    final wanted = await Navigator.of(context).push<bool>(MaterialPageRoute(
        fullscreenDialog: true, builder: (_) => PreviewPage(item.url, item.title, const {})));
    if (wanted != true || !mounted) return;
    var name = item.title.replaceAll(RegExp(r'[\\/:*?"<>|\n\r]'), ' ').trim();
    if (name.length > 80) name = name.substring(0, 80).trim();
    final ext = _media.firstMatch(item.url)!.group(1)!.toLowerCase();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    ref.read(downloadsProvider.notifier).start(DownloadItem(
        id: 'feed_$stamp', title: '$name.$ext', url: item.url, fileName: '$name ($stamp).$ext'));
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Ajouté aux téléchargements')));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<_Item>?>(
        future: _items,
        builder: (_, snap) {
          if (snap.hasError) return const Center(child: Text('Flux illisible ou indisponible.'));
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator(color: kRed));
          }
          final items = snap.data;
          if (items == null) return widget.child;
          if (items.isEmpty) return const Center(child: Text('Aucun résultat.'));
          return GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2, childAspectRatio: 0.72, mainAxisSpacing: 14, crossAxisSpacing: 12),
            itemCount: items.length,
            itemBuilder: (_, i) => InkWell(
              onTap: () => _open(items[i]),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: CachedNetworkImage(
                      imageUrl: items[i].image,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => const ColoredBox(
                          color: kSurface,
                          child: Center(child: Icon(Icons.movie, size: 48, color: kRed))),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(items[i].title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            ),
          );
        },
      );
}

/// Champ administrateur : adresse du flux.
class OpenFeedField extends ConsumerStatefulWidget {
  const OpenFeedField({super.key});

  @override
  ConsumerState<OpenFeedField> createState() => _OpenFeedFieldState();
}

class _OpenFeedFieldState extends ConsumerState<OpenFeedField> {
  final _url = TextEditingController();

  @override
  void initState() {
    super.initState();
    _api.get('/api/open-feed').then((r) {
      if (mounted) _url.text = '${r.data['url'] ?? ''}';
    }).catchError((_) {});
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    var message = 'Flux enregistré';
    try {
      await _api.post('/api/admin/open-feed',
          data: {'url': _url.text.trim()},
          options: Options(headers: {
            'Authorization': 'Bearer ${ref.read(sessionProvider)?.token}'
          }));
    } catch (_) {
      message = 'Enregistrement impossible';
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
              controller: _url,
              decoration: const InputDecoration(
                  labelText: 'Flux RSS ou JSON (vide = afficher le site)')),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _save, child: const Text('Enregistrer le flux')),
        ]),
      );
}

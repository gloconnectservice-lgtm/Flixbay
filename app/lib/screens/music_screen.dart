import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../widgets/download_arrow.dart';

class _Track {
  _Track(this.id, this.title, this.artist, this.image, this.audio, this.download, this.license);
  final String id, title, artist, audio, download, license;
  final String? image;
}

/// Section Musique : les titres populaires de Jamendo avec leur pochette, l'écoute et la flèche de téléchargement.
class MusicScreen extends StatefulWidget {
  const MusicScreen({super.key});
  @override
  State<MusicScreen> createState() => _MusicScreenState();
}

class _MusicScreenState extends State<MusicScreen> {
  static const _tags = <(String, String)>[
    ('Tout', ''),
    ('Pop', 'pop'),
    ('Rock', 'rock'),
    ('Électro', 'electronic'),
    ('Hip-hop', 'hiphop'),
    ('Jazz', 'jazz'),
    ('Chill', 'chillout'),
    ('Classique', 'classical'),
  ];

  final _dio = Dio(BaseOptions(
    baseUrl: apiBaseUrl,
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 45),
  ));
  final _scroll = ScrollController();
  final List<_Track> _items = [];
  String _tag = '';
  int _page = 0;
  bool _loading = false;
  bool _more = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 500) _load();
    });
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _reset() async {
    _items.clear();
    _page = 0;
    _more = true;
    _error = null;
    await _load();
  }

  Future<void> _load() async {
    if (_loading || !_more) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await _dio.get('/api/music/feed', queryParameters: {
        'page': _page + 1,
        if (_tag.isNotEmpty) 'tag': _tag,
      });
      final j = Map<String, dynamic>.from(res.data as Map);
      final list = (j['items'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .map((e) => _Track(
                e['id'] as String,
                (e['title'] ?? '') as String,
                (e['artist'] ?? '') as String,
                e['image'] as String?,
                e['audio'] as String,
                e['download'] as String,
                (e['license'] ?? '') as String,
              ))
          .toList();
      if (!mounted) return;
      setState(() {
        _items.addAll(list);
        _page += 1;
        _more = j['hasMore'] == true;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Connexion indisponible. Touchez pour réessayer.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _safe(String s) => s.replaceAll(RegExp(r'[^\p{L}\p{N} ._-]', unicode: true), '').trim();

  void _play(_Track t) => context.push('/audio', extra: {
        'title': t.title,
        'url': t.audio,
        'image': t.image,
        'subtitle': '${t.artist} · ${t.license}',
      });

  Widget _card(_Track t) => InkWell(
        onTap: () => _play(t),
        child: Container(
          decoration: BoxDecoration(color: kSurface, borderRadius: BorderRadius.circular(12)),
          clipBehavior: Clip.antiAlias,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Stack(fit: StackFit.expand, children: [
                t.image == null
                    ? Container(color: Colors.white10, child: const Icon(Icons.music_note, size: 40))
                    : CachedNetworkImage(
                        imageUrl: t.image!,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => Container(color: Colors.white10),
                      ),
                const Positioned(
                  right: 8,
                  bottom: 8,
                  child: CircleAvatar(
                    radius: 16,
                    backgroundColor: Colors.black54,
                    child: Icon(Icons.play_arrow, size: 20),
                  ),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 4, 0),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white60, fontSize: 12)),
                    Text(t.license, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white38, fontSize: 11)),
                  ]),
                ),
                DlArrow(
                  id: 'mu_${t.id}',
                  title: '${t.title} — ${t.artist}',
                  url: t.download,
                  fileName: '${_safe(t.artist)} - ${_safe(t.title)}.mp3',
                  poster: t.image,
                ),
              ]),
            ),
            const SizedBox(height: 4),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Musique')),
      body: Column(children: [
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: [
              for (final (label, tag) in _tags)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(label),
                    selected: _tag == tag,
                    selectedColor: kRed,
                    onSelected: (_) {
                      setState(() => _tag = tag);
                      _reset();
                    },
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _reset,
            child: CustomScrollView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.all(12),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.78,
                    ),
                    delegate: SliverChildBuilderDelegate((_, i) => _card(_items[i]), childCount: _items.length),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: _loading
                          ? const CircularProgressIndicator(color: kRed)
                          : _error != null
                              ? TextButton(onPressed: _load, child: Text(_error!))
                              : _items.isEmpty
                                  ? const Text('Aucun morceau pour le moment.')
                                  : const SizedBox.shrink(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}

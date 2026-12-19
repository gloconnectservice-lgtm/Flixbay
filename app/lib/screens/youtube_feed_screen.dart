import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/config.dart';
import '../core/theme.dart';

class _Video {
  _Video(this.id, this.title, this.channel, this.poster);
  final String id, title, channel;
  final String? poster;
}

/// Fil YouTube : on fait défiler, on regarde. Aucune recherche, donc aucun quota utilisé.
class YoutubeFeedScreen extends StatefulWidget {
  const YoutubeFeedScreen({super.key});
  @override
  State<YoutubeFeedScreen> createState() => _YoutubeFeedScreenState();
}

class _YoutubeFeedScreenState extends State<YoutubeFeedScreen> {
  final _dio = Dio(BaseOptions(
    baseUrl: apiBaseUrl,
    connectTimeout: const Duration(seconds: 60),
    receiveTimeout: const Duration(seconds: 60),
  ));
  final _scroll = ScrollController();
  final List<_Video> _items = [];
  List<String> _cats = [];
  String _cat = '';
  int _page = 0;
  bool _loading = false;
  bool _more = true;
  String? _error;
  int _gen = 0; // identifie la série de chargements en cours

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 600) _load();
    });
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _reset() async {
    _gen++; // annule les réponses d'un chargement précédent
    _items.clear();
    _page = 0;
    _more = true;
    _error = null;
    _loading = false;
    await _load(refresh: true);
  }

  Future<void> _load({bool refresh = false}) async {
    if (_loading || !_more) return;
    final gen = _gen;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await _dio.get('/api/yt/feed', queryParameters: {
        'page': _page + 1,
        if (_cat.isNotEmpty) 'cat': _cat,
        if (refresh) 'refresh': 1,
      });
      final j = Map<String, dynamic>.from(res.data as Map);
      final list = (j['items'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .map((e) => _Video(
                e['id'] as String,
                (e['title'] ?? '') as String,
                (e['channel'] ?? '') as String,
                e['poster'] as String?,
              ))
          .toList();
      if (!mounted || gen != _gen) return;
      setState(() {
        _items.addAll(list);
        _cats = (j['cats'] as List).map((e) => e.toString()).toList();
        _page += 1;
        _more = j['hasMore'] == true;
      });
    } catch (_) {
      if (mounted && gen == _gen) setState(() => _error = 'Le serveur met du temps à répondre. Touchez pour réessayer.');
    } finally {
      if (mounted && gen == _gen) setState(() => _loading = false);
    }
  }

  Widget _chip(String label, String value) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: _cat == value,
          selectedColor: kRed,
          onSelected: (_) {
            setState(() => _cat = value);
            _reset();
          },
        ),
      );

  Widget _card(_Video v) => InkWell(
        onTap: () => context.push('/yt/${v.id}'),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: v.poster == null
                  ? Container(color: Colors.white10)
                  : CachedNetworkImage(
                      imageUrl: v.poster!,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Container(color: Colors.white10),
                      errorWidget: (_, __, ___) => Container(color: Colors.white10),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Text(v.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
              child: Text(v.channel, style: const TextStyle(color: Colors.white60, fontSize: 12)),
            ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('YouTube')),
      body: Column(children: [
        if (_cats.isNotEmpty)
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: [_chip('Tout', ''), for (final c in _cats) _chip(c, c)],
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _reset,
            child: ListView.builder(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: _items.length + 1,
              itemBuilder: (_, i) {
                if (i < _items.length) return _card(_items[i]);
                if (_loading) {
                  return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator(color: kRed)));
                }
                if (_error != null) {
                  return TextButton(onPressed: _load, child: Text(_error!));
                }
                if (_items.isEmpty) {
                  return const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: Text('Aucune vidéo pour le moment.')));
                }
                return const SizedBox(height: 40);
              },
            ),
          ),
        ),
      ]),
    );
  }
}

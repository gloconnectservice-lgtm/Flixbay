import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../widgets/download_arrow.dart';

class _Film {
  _Film(this.id, this.title, this.channel, this.poster, this.stream, this.license, this.minutes,
      this.dlName, this.dlSize, this.dlUrl);
  final String id, title, channel, stream, license;
  final String? poster, dlName, dlUrl;
  final int minutes, dlSize;
}

/// Fil PeerTube : des films libres qui défilent. On fait glisser vers le haut pour passer au suivant,
/// la flèche de téléchargement est à côté du titre (quand l'instance propose un fichier).
class PeertubeFeedScreen extends StatefulWidget {
  const PeertubeFeedScreen({super.key});
  @override
  State<PeertubeFeedScreen> createState() => _PeertubeFeedScreenState();
}

class _PeertubeFeedScreenState extends State<PeertubeFeedScreen> {
  final _dio = Dio(BaseOptions(
    baseUrl: apiBaseUrl,
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 60),
  ));
  final List<_Film> _items = [];
  int _page = 0;
  int _cur = 0;
  bool _loading = false;
  bool _more = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading || !_more) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await _dio.get('/api/pt/feed', queryParameters: {'page': _page + 1, 'lang': 'fr'});
      final j = Map<String, dynamic>.from(res.data as Map);
      final list = (j['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)).map((e) {
        final d = e['download'] == null ? null : Map<String, dynamic>.from(e['download'] as Map);
        return _Film(
          e['id'] as String,
          (e['title'] ?? '') as String,
          (e['channel'] ?? '') as String,
          e['poster'] as String?,
          e['stream'] as String,
          (e['license'] ?? '') as String,
          ((e['minutes'] ?? 0) as num).toInt(),
          d?['name'] as String?,
          ((d?['size'] ?? 0) as num).toInt(),
          d?['url'] as String?,
        );
      }).toList();
      if (!mounted) return;
      setState(() {
        _items.addAll(list);
        _page += 1;
        _more = j['hasMore'] == true;
      });
      // Une page entière peut ne contenir aucun film lisible : on passe à la suivante.
      if (list.isEmpty && _more && _items.isEmpty) {
        _loading = false;
        await _load();
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Connexion indisponible. Touchez pour réessayer.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, title: const Text('PeerTube'), actions: [
        IconButton(
          tooltip: 'Actualiser',
          icon: const Icon(Icons.refresh),
          onPressed: () {
            if (_loading) return;
            setState(() {
              _items.clear();
              _page = 0;
              _cur = 0;
              _more = true;
            });
            _load();
          },
        ),
      ]),
      body: _items.isEmpty
          ? Center(
              child: _loading
                  ? const CircularProgressIndicator(color: kRed)
                  : TextButton(onPressed: _load, child: Text(_error ?? 'Aucun film pour le moment.')),
            )
          : PageView.builder(
              scrollDirection: Axis.vertical,
              itemCount: _items.length,
              onPageChanged: (i) {
                setState(() => _cur = i);
                if (i >= _items.length - 2) _load();
              },
              itemBuilder: (_, i) => _FilmPage(film: _items[i], active: i == _cur),
            ),
    );
  }
}

class _FilmPage extends StatelessWidget {
  const _FilmPage({required this.film, required this.active});
  final _Film film;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      Center(
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: active
              ? _FilmPlayer(key: ValueKey(film.id), film: film)
              : (film.poster == null
                  ? Container(color: Colors.white10)
                  : CachedNetworkImage(imageUrl: film.poster!, fit: BoxFit.cover)),
        ),
      ),
      Positioned(
        left: 16,
        right: 8,
        bottom: 24,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(film.title, maxLines: 3, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text('${film.channel} · ${film.minutes} min · ${film.license}',
                  style: const TextStyle(color: Colors.white60, fontSize: 12)),
            ]),
          ),
          if (film.dlUrl != null)
            DlArrow(
              id: 'pt_${film.id}',
              title: film.title,
              url: film.dlUrl!,
              fileName: film.dlName ?? '${film.id}.mp4',
              size: film.dlSize,
              poster: film.poster,
            ),
        ]),
      ),
      const Positioned(
        top: 8,
        left: 0,
        right: 0,
        child: Center(child: Icon(Icons.keyboard_arrow_up, color: Colors.white30)),
      ),
    ]);
  }
}

class _FilmPlayer extends StatefulWidget {
  const _FilmPlayer({super.key, required this.film});
  final _Film film;
  @override
  State<_FilmPlayer> createState() => _FilmPlayerState();
}

class _FilmPlayerState extends State<_FilmPlayer> {
  VideoPlayerController? _c;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final c = VideoPlayerController.networkUrl(Uri.parse(widget.film.stream));
      _c = c;
      await c.initialize();
      if (!mounted) return;
      setState(() {});
      await c.play();
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (_error) {
      return const Center(child: Text('Lecture impossible', style: TextStyle(color: Colors.white60)));
    }
    if (c == null || !c.value.isInitialized) {
      return const Center(child: CircularProgressIndicator(color: kRed));
    }
    return GestureDetector(
      onTap: () => setState(() => c.value.isPlaying ? c.pause() : c.play()),
      child: Stack(alignment: Alignment.bottomCenter, children: [
        VideoPlayer(c),
        VideoProgressIndicator(c, allowScrubbing: true, colors: const VideoProgressColors(playedColor: kRed)),
        if (!c.value.isPlaying) const Center(child: Icon(Icons.play_circle, size: 56, color: Colors.white70)),
      ]),
    );
  }
}

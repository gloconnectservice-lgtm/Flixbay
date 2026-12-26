import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../core/theme.dart';

/// Lecteur audio / live (radio, podcast).
/// Utilise video_player qui gère aussi les flux audio et certains HLS.
/// Radio & TV live : pas de bouton téléchargement (live only).
class AudioPlayerScreen extends StatefulWidget {
  const AudioPlayerScreen({
    super.key,
    required this.title,
    required this.url,
    this.subtitle = '',
    this.isLive = false,
  });

  final String title;
  final String url;
  final String subtitle;
  final bool isLive;

  @override
  State<AudioPlayerScreen> createState() => _AudioPlayerScreenState();
}

class _AudioPlayerScreenState extends State<AudioPlayerScreen> {
  VideoPlayerController? _c;
  String? _error;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final c = VideoPlayerController.networkUrl(Uri.parse(widget.url));
      await c.initialize();
      await c.setLooping(widget.isLive);
      await c.play();
      if (!mounted) return;
      setState(() {
        _c = c;
        _ready = true;
      });
      c.addListener(() {
        if (mounted) setState(() {});
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Lecture impossible. Vérifiez le flux ou le réseau.');
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: Center(
        child: _error != null
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!, textAlign: TextAlign.center),
              )
            : !_ready
                ? const CircularProgressIndicator(color: kRed)
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _Vinyl(spinning: _c?.value.isPlaying ?? false, live: widget.isLive),
                      const SizedBox(height: 24),
                      Text(
                        widget.title,
                        style: Theme.of(context).textTheme.titleLarge,
                        textAlign: TextAlign.center,
                      ),
                      if (widget.subtitle.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(widget.subtitle, style: const TextStyle(color: Colors.white70)),
                      ],
                      if (widget.isLive) ...[
                        const SizedBox(height: 8),
                        const Chip(
                          label: Text('EN DIRECT'),
                          backgroundColor: kDeepRed,
                        ),
                      ],
                      const SizedBox(height: 32),
                      if (_c != null) ...[
                        IconButton(
                          iconSize: 64,
                          color: kRed,
                          icon: Icon(_c!.value.isPlaying ? Icons.pause_circle : Icons.play_circle),
                          onPressed: () {
                            setState(() {
                              _c!.value.isPlaying ? _c!.pause() : _c!.play();
                            });
                          },
                        ),
                        if (!widget.isLive && _c!.value.duration.inMilliseconds > 0)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: VideoProgressIndicator(
                              _c!,
                              allowScrubbing: true,
                              colors: const VideoProgressColors(playedColor: kRed),
                            ),
                          ),
                      ],
                    ],
                  ),
      ),
    );
  }
}

/// Disque vinyle aux couleurs de l'application : tourne pendant la lecture.
class _Vinyl extends StatefulWidget {
  const _Vinyl({required this.spinning, required this.live});
  final bool spinning;
  final bool live;

  @override
  State<_Vinyl> createState() => _VinylState();
}

class _VinylState extends State<_Vinyl> with SingleTickerProviderStateMixin {
  late final AnimationController _turn =
      AnimationController(vsync: this, duration: const Duration(seconds: 4));

  void _sync() {
    if (widget.spinning && !_turn.isAnimating) _turn.repeat();
    if (!widget.spinning) _turn.stop();
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_Vinyl old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _turn,
      child: Container(
        width: 220,
        height: 220,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: SweepGradient(colors: [
            Colors.black, Color(0xFF2A2A2A), Colors.black,
            Color(0xFF2A2A2A), Colors.black,
          ]),
          boxShadow: [BoxShadow(color: kDeepRed, blurRadius: 30)],
        ),
        child: Container(
          width: 92,
          height: 92,
          decoration: const BoxDecoration(shape: BoxShape.circle, color: kRed),
          child: Icon(widget.live ? Icons.radio : Icons.podcasts,
              size: 46, color: Colors.white),
        ),
      ),
    );
  }
}

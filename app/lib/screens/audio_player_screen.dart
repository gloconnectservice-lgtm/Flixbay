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
                      Icon(
                        widget.isLive ? Icons.radio : Icons.podcasts,
                        size: 96,
                        color: kRed,
                      ),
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

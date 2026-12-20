import 'dart:async';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import '../core/theme.dart';

/// Lecteur YouTube : la vidéo se lance dès l'ouverture (l'utilisateur a déjà touché la vignette).
/// Bouton plein écran du lecteur actif ; en tournant le téléphone en paysage, le lecteur passe
/// automatiquement en plein écran. Si YouTube bloque la lecture, on propose de l'ouvrir dans YouTube.
class YoutubeScreen extends StatefulWidget {
  const YoutubeScreen(this.videoId, {super.key});
  final String videoId;

  @override
  State<YoutubeScreen> createState() => _YoutubeScreenState();
}

class _YoutubeScreenState extends State<YoutubeScreen> {
  late final YoutubePlayerController _c;
  Timer? _timer;
  bool _failed = false;

  Future<void> _openExternal() => launchUrl(
        Uri.parse('https://www.youtube.com/watch?v=${widget.videoId}'),
        mode: LaunchMode.externalApplication,
      );

  @override
  void initState() {
    super.initState();
    _c = YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      autoPlay: true,
      params: const YoutubePlayerParams(
        showFullscreenButton: true,
        origin: 'https://com.flixbay.moviebay',
      ),
    );
    // Si rien ne se lance au bout de 12 s, on propose l'ouverture dans YouTube.
    _timer = Timer(const Duration(seconds: 12), () {
      final s = _c.value.playerState;
      if (mounted &&
          s != PlayerState.playing &&
          s != PlayerState.buffering &&
          s != PlayerState.paused) {
        setState(() => _failed = true);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return YoutubePlayerScaffold(
      controller: _c,
      aspectRatio: 16 / 9,
      builder: (context, player) {
        return Scaffold(
          appBar: AppBar(),
          body: ListView(children: [
            if (_failed)
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Container(
                  color: kSurface,
                  padding: const EdgeInsets.all(16),
                  child: const Center(
                    child: Text(
                      'YouTube bloque la lecture dans l’application.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70),
                    ),
                  ),
                ),
              )
            else
              player,
            Padding(
              padding: const EdgeInsets.all(16),
              child: OutlinedButton.icon(
                onPressed: _openExternal,
                icon: const Icon(Icons.open_in_new),
                label: const Text('Ouvrir dans l’application YouTube'),
              ),
            ),
          ]),
        );
      },
    );
  }
}

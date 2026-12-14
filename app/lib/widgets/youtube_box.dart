import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import '../core/theme.dart';

/// Lecteur YouTube : affiche d'abord la miniature (économise la data), lance la lecture
/// intégrée au toucher et, si YouTube la bloque (erreur 153 fréquente dans les applis),
/// propose d'ouvrir la vidéo dans l'application YouTube.
class YoutubeBox extends StatefulWidget {
  const YoutubeBox(this.videoId, {super.key});
  final String videoId;

  @override
  State<YoutubeBox> createState() => _YoutubeBoxState();
}

class _YoutubeBoxState extends State<YoutubeBox> {
  YoutubePlayerController? _c;
  Timer? _timer;
  bool _failed = false;

  Future<void> _openExternal() => launchUrl(
        Uri.parse('https://www.youtube.com/watch?v=${widget.videoId}'),
        mode: LaunchMode.externalApplication,
      );

  void _start() {
    final c = YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      autoPlay: true,
      // YouTube exige que le lecteur indique qui l'intègre (erreurs 152/153 sinon).
      // Avec la version 6.x du paquet, on donne l'identifiant de l'application comme origine.
      params: const YoutubePlayerParams(
        showFullscreenButton: true,
        origin: 'https://com.flixbay.moviebay',
      ),
    );
    setState(() {
      _c = c;
      _failed = false;
    });
    // Si rien ne se lance au bout de 12 s, on bascule sur l'ouverture dans YouTube.
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 12), () {
      final s = c.value.playerState;
      if (mounted && s != PlayerState.playing && s != PlayerState.buffering && s != PlayerState.paused) {
        setState(() => _failed = true);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: _body(),
      ),
    );
  }

  Widget _body() {
    if (_failed) {
      return Container(
        color: kSurface,
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Text(
            'YouTube bloque la lecture dans l’application.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _openExternal,
            icon: const Icon(Icons.open_in_new),
            label: const Text('Ouvrir dans YouTube'),
          ),
        ]),
      );
    }
    if (_c == null) {
      return InkWell(
        onTap: _start,
        child: Stack(fit: StackFit.expand, children: [
          CachedNetworkImage(
            imageUrl: 'https://img.youtube.com/vi/${widget.videoId}/hqdefault.jpg',
            fit: BoxFit.cover,
            errorWidget: (_, __, ___) => Container(color: kSurface),
          ),
          const Center(child: Icon(Icons.play_circle_fill, size: 64, color: kRed)),
        ]),
      );
    }
    return YoutubePlayer(controller: _c!, aspectRatio: 16 / 9);
  }
}

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'theme.dart';

/// Lecture audio unique : elle continue quand on quitte l'écran du lecteur.
class AudioHub extends ChangeNotifier {
  AudioHub._();
  static final AudioHub instance = AudioHub._();

  VideoPlayerController? controller;
  String title = '';
  String? _url;

  Future<void> play(String url, String name, bool live) async {
    if (url == _url && controller != null) return;
    await stop();
    _url = url;
    title = name;
    // Fichier téléchargé (chemin local) ou flux en ligne : même lecteur, même mini-lecteur, même arrière-plan
    final opts = VideoPlayerOptions(allowBackgroundPlayback: true);
    final c = url.startsWith('http')
        ? VideoPlayerController.networkUrl(Uri.parse(url), videoPlayerOptions: opts)
        : VideoPlayerController.file(File(url), videoPlayerOptions: opts);
    try {
      await c.initialize();
      // Une autre lecture ou un arrêt a été demandé entre-temps
      if (_url != url) return c.dispose();
      await c.setLooping(live);
      controller = c;
      c.addListener(notifyListeners);
      await c.play();
      notifyListeners();
    } catch (_) {
      await c.dispose();
      if (_url == url) _url = null;
      rethrow;
    }
  }

  void toggle() {
    final c = controller;
    if (c != null) c.value.isPlaying ? c.pause() : c.play();
  }

  Future<void> stop() async {
    final c = controller;
    controller = null;
    _url = null;
    c?.removeListener(notifyListeners);
    notifyListeners();
    await c?.dispose();
  }
}

/// Petite barre en bas : titre, pause et arrêt définitif.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AudioHub.instance,
        builder: (_, __) {
          final hub = AudioHub.instance;
          final c = hub.controller;
          if (c == null) return const SizedBox.shrink();
          return Material(
            color: kSurface,
            child: SafeArea(
              top: false,
              child: Row(children: [
                const SizedBox(width: 14),
                const Icon(Icons.graphic_eq, color: kRed),
                const SizedBox(width: 10),
                Expanded(child: Text(hub.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
                IconButton(
                    onPressed: hub.toggle,
                    icon: Icon(c.value.isPlaying ? Icons.pause : Icons.play_arrow)),
                IconButton(onPressed: hub.stop, icon: const Icon(Icons.close)),
              ]),
            ),
          );
        },
      );
}

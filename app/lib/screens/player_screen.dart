import 'dart:io';
import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../core/theme.dart';

/// Lecteur vidéo : fichier téléchargé (hors ligne) ou lecture en ligne.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    required this.title,
    required this.source,
    required this.local,
  });

  final String title, source;
  final bool local;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  VideoPlayerController? _video;
  ChewieController? _chewie;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final v = widget.local
          ? VideoPlayerController.file(File(widget.source))
          : VideoPlayerController.networkUrl(Uri.parse(widget.source));
      await v.initialize();
      if (!mounted) {
        await v.dispose();
        return;
      }
      setState(() {
        _video = v;
        _chewie = ChewieController(
          videoPlayerController: v,
          autoPlay: true,
          looping: false,
          allowFullScreen: true,
        );
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Lecture impossible.');
    }
  }

  @override
  void dispose() {
    _chewie?.dispose();
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final err = _error;
    final ch = _chewie;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: Center(
        child: err != null
            ? Padding(padding: const EdgeInsets.all(24), child: Text(err))
            : ch == null
                ? const CircularProgressIndicator(color: kRed)
                : Chewie(controller: ch),
      ),
    );
  }
}

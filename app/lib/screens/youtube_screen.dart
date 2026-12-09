import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../widgets/youtube_box.dart';

class YoutubeScreen extends StatelessWidget {
  const YoutubeScreen(this.videoId, {super.key});
  final String videoId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          YoutubeBox(videoId),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => launchUrl(
              Uri.parse('https://www.youtube.com/watch?v=$videoId'),
              mode: LaunchMode.externalApplication,
            ),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Ouvrir dans l’application YouTube'),
          ),
        ]),
      ),
    );
  }
}

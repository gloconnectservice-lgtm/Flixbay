import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/theme.dart';

/// Directs publiés par les chaînes, lus dans le lecteur TV habituel.
const _channels = [
  ('France 24', 'https://live.france24.com/hls/live/2037179/F24_FR_HI_HLS/master_2300.m3u8'),
  ('Al Jazeera English', 'https://live-hls-web-aje.getaj.net/AJE/index.m3u8'),
  ('DW', 'https://dwamdstream102.akamaized.net/hls/live/2015525/dwstream102/index.m3u8'),
];

class OfficialChannels extends StatelessWidget {
  const OfficialChannels({super.key});

  @override
  Widget build(BuildContext context) => ListView(children: [
        for (final (name, url) in _channels)
          ListTile(
            leading: const Icon(Icons.live_tv, color: kRed),
            title: Text(name),
            onTap: () => context.push('/player',
                extra: {'title': name, 'source': url, 'local': false}),
          ),
      ]);
}

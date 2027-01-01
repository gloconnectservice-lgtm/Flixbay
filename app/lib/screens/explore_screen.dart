import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/theme.dart';
import '../widgets/social_row.dart';

/// Explorer : toutes les sections de l'application au même endroit.
/// Les futures sections (nouveaux réseaux, etc.) s'ajoutent ici sans toucher à la barre du bas.
class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key});

  static const _tiles = <(IconData, String, String)>[
    (Icons.public, 'Navigateur', '/browser'),
    (Icons.smart_display, 'YouTube', '/youtube'),
    (Icons.library_music, 'Musique', '/music'),
    (Icons.theaters, 'PeerTube', '/pt'),
    (Icons.slow_motion_video, 'Dailymotion', '/social?n=Dailymotion&u=https%3A%2F%2Fwww.dailymotion.com%2Ffr'),
    (Icons.radio, 'Radio', '/radio'),
    (Icons.live_tv, 'TV en direct', '/tv'),
    (Icons.podcasts, 'Podcasts', '/podcasts'),
    (Icons.menu_book_outlined, 'BD et mangas', '/comics'),
    (Icons.movie_filter, 'Feuilletons', '/series'),
    (Icons.video_library, 'Vidéos libres', '/libre'),
  ];

  static const _colors = <List<Color>>[
    [Color(0xFFE50914), Color(0xFF7A0008)],
    [Color(0xFF7B2FF7), Color(0xFF2A0A6B)],
    [Color(0xFFFF7A18), Color(0xFF9A2A00)],
    [Color(0xFF0FB9B1), Color(0xFF04524E)],
    [Color(0xFF2F80ED), Color(0xFF0B2F66)],
    [Color(0xFFD6336C), Color(0xFF5C0F2C)],
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Explorer'),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () => context.push('/search'),
          ),
        ],
      ),
      body: ListView(children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text('Réseaux', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
        const SocialRow(),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Text('Catégories', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.45,
            children: [
              for (final t in _tiles)
                Ink(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: _colors[_tiles.indexOf(t) % _colors.length],
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => context.push(t.$3),
                    child: Stack(children: [
                      Positioned(
                        right: -8,
                        bottom: -10,
                        child: Icon(t.$1, size: 76, color: Colors.white24),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Icon(t.$1, color: Colors.white, size: 28),
                            Text(t.$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ),
                    ]),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
      ]),
    );
  }
}

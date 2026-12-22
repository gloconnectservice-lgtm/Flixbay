import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/theme.dart';
import '../widgets/social_row.dart';

/// Explorer : toutes les sections de l'application au même endroit.
/// Les futures sections (nouveaux réseaux, etc.) s'ajoutent ici sans toucher à la barre du bas.
class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key});

  static const _tiles = <(IconData, String, String)>[
    (Icons.smart_display, 'YouTube', '/youtube'),
    (Icons.library_music, 'Musique', '/music'),
    (Icons.theaters, 'PeerTube', '/pt'),
    (Icons.slow_motion_video, 'Dailymotion', '/dm'),
    (Icons.radio, 'Radio', '/radio'),
    (Icons.live_tv, 'TV en direct', '/tv'),
    (Icons.podcasts, 'Podcasts', '/podcasts'),
    (Icons.menu_book_outlined, 'BD et mangas', '/comics'),
    (Icons.movie_filter, 'Feuilletons', '/series'),
    (Icons.lock_outline, 'Adulte 18+', '/adult'),
    (Icons.workspace_premium, 'Abonnement', '/paywall'),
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
            childAspectRatio: 2.6,
            children: [
              for (final t in _tiles)
                Material(
                  color: kSurface,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => context.push(t.$3),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Row(children: [
                        Icon(t.$1, color: kRed),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(t.$2,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                      ]),
                    ),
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

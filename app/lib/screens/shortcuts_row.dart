import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/theme.dart';

/// Raccourcis de l'accueil vers les nouvelles sections et l'abonnement.
class ShortcutsRow extends StatelessWidget {
  const ShortcutsRow({super.key});

  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.smart_display, 'YouTube', '/youtube'),
      (Icons.radio, 'Radio', '/radio'),
      (Icons.live_tv, 'TV', '/tv'),
      (Icons.podcasts, 'Podcasts', '/podcasts'),
      (Icons.menu_book_outlined, 'BD', '/comics'),
      (Icons.movie_filter, 'Feuilletons', '/series'),
      (Icons.lock_outline, 'Adulte 18+', '/adult'),
      (Icons.workspace_premium, 'Abonnement', '/paywall'),
    ];
    return SizedBox(
      height: 52,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) => ActionChip(
          avatar: Icon(items[i].$1, size: 18, color: kRed),
          label: Text(items[i].$2),
          onPressed: () => context.push(items[i].$3),
        ),
      ),
    );
  }
}

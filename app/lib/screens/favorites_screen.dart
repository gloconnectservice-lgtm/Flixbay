import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/data.dart';
import '../widgets/poster.dart';

/// Grille des favoris (affichée dans l'onglet « Ma liste »).
class FavoritesScreen extends ConsumerWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favs = ref.watch(favoritesProvider);
    if (favs.isEmpty) {
      return const Center(child: Text('Aucun favori pour le moment'));
    }
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          childAspectRatio: 0.55,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10),
      itemCount: favs.length,
      itemBuilder: (_, i) => Poster(favs[i]),
    );
  }
}

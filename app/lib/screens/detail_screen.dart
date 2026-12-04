import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers/data.dart';
import '../widgets/poster.dart';

class DetailScreen extends ConsumerWidget {
  const DetailScreen(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(detailProvider(id));
    final favs = ref.watch(favoritesProvider);

    return Scaffold(
      appBar: AppBar(),
      body: detail.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Fiche indisponible')),
        data: (d) {
          final isFav = favs.any((t) => t.id == d.item.id);
          final meta = [
            d.item.typeLabel,
            if (d.item.year.isNotEmpty) d.item.year,
            if (d.runtime != null) '${d.runtime} min',
            if (d.seasons != null) '${d.seasons} saison(s)',
            if (d.chapters != null) '${d.chapters} chapitres',
            if (d.status != null) d.status!,
          ].join(' • ');

          return ListView(children: [
            if (d.backdrop != null)
              CachedNetworkImage(
                  imageUrl: d.backdrop!,
                  cacheManager: flixbayImageCache,
                  height: 190,
                  fit: BoxFit.cover),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d.item.title, style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 6),
                Text(meta),
                const SizedBox(height: 6),
                Row(children: [
                  const Icon(Icons.star, size: 18, color: Colors.amber),
                  const SizedBox(width: 4),
                  Text(d.item.rating.toStringAsFixed(1)),
                ]),
                const SizedBox(height: 10),
                Wrap(spacing: 6, children: [
                  for (final g in d.genres) Chip(label: Text(g)),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  FilledButton.icon(
                    onPressed: () =>
                        ref.read(favoritesProvider.notifier).toggle(d.item),
                    icon: Icon(isFav ? Icons.favorite : Icons.favorite_border),
                    label: Text(isFav ? 'Dans mes favoris' : 'Ajouter aux favoris'),
                  ),
                  const SizedBox(width: 8),
                  if (d.trailerKey != null)
                    OutlinedButton.icon(
                      onPressed: () => launchUrl(
                          Uri.parse('https://www.youtube.com/watch?v=${d.trailerKey}'),
                          mode: LaunchMode.externalApplication),
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Bande-annonce'),
                    ),
                ]),
                const SizedBox(height: 16),
                Text(d.overview.isEmpty ? 'Synopsis indisponible.' : d.overview),
              ]),
            ),
          ]);
        },
      ),
    );
  }
}

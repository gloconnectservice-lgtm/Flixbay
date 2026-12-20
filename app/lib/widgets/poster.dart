import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:go_router/go_router.dart';
import '../core/theme.dart';
import '../models/title.dart';

// Cache disque limité (400 images max, 30 jours)
final flixbayImageCache = CacheManager(Config(
  'moviebayImages',
  stalePeriod: const Duration(days: 30),
  maxNrOfCacheObjects: 400,
));

class NewBadge extends StatelessWidget {
  const NewBadge({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: kRed,
          borderRadius: BorderRadius.circular(4),
        ),
        child: const Text('NOUVEAU',
            style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
      );
}

class Poster extends StatelessWidget {
  const Poster(this.item, {super.key, this.width = 110});
  final TitleItem item;
  final double width;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => context.push('/title/${item.id}'),
      child: SizedBox(
        width: width,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: item.poster == null
                    ? Container(
                        color: Theme.of(context).colorScheme.surfaceContainerHighest,
                        child: const Center(child: Icon(Icons.movie_outlined)),
                      )
                    : CachedNetworkImage(
                        imageUrl: item.poster!,
                        cacheManager: flixbayImageCache,
                        memCacheWidth: 300,
                        fit: BoxFit.cover,
                        width: double.infinity,
                        placeholder: (_, __) => Container(
                            color: Theme.of(context).colorScheme.surfaceContainerHighest),
                        errorWidget: (_, __, ___) =>
                            const Center(child: Icon(Icons.broken_image_outlined)),
                      ),
              ),
              if (item.isNew)
                const Positioned(left: 6, top: 6, child: NewBadge()),
              if (item.id.startsWith('tmdb:'))
                Positioned(
                  left: 6,
                  bottom: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text('FICHE',
                        style: TextStyle(fontSize: 8, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 4),
          Text(item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
    );
  }
}

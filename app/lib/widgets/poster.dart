import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:go_router/go_router.dart';
import '../models/title.dart';

// Cache disque limité (400 images max, 30 jours)
final flixbayImageCache = CacheManager(Config(
  'moviebayImages',
  stalePeriod: const Duration(days: 30),
  maxNrOfCacheObjects: 400,
));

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
            child: ClipRRect(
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

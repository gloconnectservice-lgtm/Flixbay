import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme.dart';
import '../features/subscription/access.dart';
import '../features/subscription/subscription_models.dart';
import '../models/title.dart';
import '../providers/data.dart';
import '../providers/feed.dart';
import '../widgets/poster.dart';
import 'comic_reader_screen.dart';

final comicsProvider = FutureProvider.family<List<SearchHit>, String>(
    (ref, kind) => ref.watch(apiProvider).browse(kind));

/// Hub Manga · Webtoon · BD.
/// - Mangas : fiches du catalogue AniList (accueil) — libre.
/// - Webtoons / BD : sources ajoutées par l'administrateur (catalogue partenaire,
///   fichiers .cbz…) — Premium.
class ComicsHubScreen extends ConsumerWidget {
  const ComicsHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Manga · Webtoon · BD'),
          bottom: const TabBar(tabs: [
            Tab(text: 'Mangas'),
            Tab(text: 'Webtoons'),
            Tab(text: 'BD'),
          ]),
        ),
        body: const TabBarView(children: [
          _MangaTab(),
          AccessGate(type: ContentType.webtoon, child: _HitsTab(kind: 'webtoon')),
          AccessGate(type: ContentType.comic, child: _HitsTab(kind: 'comic')),
        ]),
      ),
    );
  }
}

class _MangaTab extends ConsumerWidget {
  const _MangaTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(feedProvider);
    return feed.when(
      loading: () => const Center(child: CircularProgressIndicator(color: kRed)),
      error: (_, __) => const Center(child: Text('Catalogue manga indisponible')),
      data: (d) {
        final items = <TitleItem>[
          for (final s in d.sections)
            if (s.key == 'mangas') ...s.items,
        ];
        if (items.isEmpty) return const Center(child: Text('Aucun manga pour le moment.'));
        return SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Wrap(spacing: 10, runSpacing: 14, children: [for (final it in items) Poster(it)]),
        );
      },
    );
  }
}

class _HitsTab extends ConsumerWidget {
  const _HitsTab({required this.kind});
  final String kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(comicsProvider(kind));
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator(color: kRed)),
      error: (_, __) => const Center(child: Text('Contenu indisponible')),
      data: (items) => items.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  kind == 'webtoon'
                      ? 'Aucun webtoon pour le moment.\n\nAdmin → Sources → « Catalogue partenaire (JSON) » avec "kind": "webtoon" et "pages": [...].'
                      : 'Aucune BD pour le moment.\n\nAdmin → Sources → « Catalogue partenaire (JSON) » (kind "comic") ou « Lien direct » vers un fichier .cbz.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                childAspectRatio: 0.58,
                crossAxisSpacing: 8,
                mainAxisSpacing: 10,
              ),
              itemCount: items.length,
              itemBuilder: (_, i) {
                final h = items[i];
                return GestureDetector(
                  onTap: () => openComicHit(context, h),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: SizedBox(
                          width: double.infinity,
                          child: h.poster == null
                              ? Container(color: kSurface, child: const Icon(Icons.menu_book_outlined))
                              : CachedNetworkImage(
                                  imageUrl: h.poster!,
                                  memCacheWidth: 300,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, __, ___) =>
                                      Container(color: kSurface, child: const Icon(Icons.menu_book_outlined)),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(h.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                  ]),
                );
              },
            ),
    );
  }
}

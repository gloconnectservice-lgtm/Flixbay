import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/theme.dart';
import '../models/title.dart';
import '../providers/feed.dart';
import '../providers/settings.dart';
import 'shortcuts_row.dart';
import '../widgets/logo.dart';
import '../widgets/poster.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(feedProvider);
    final usage = ref.watch(usageProvider);
    final limit = ref.watch(settingsProvider.select((s) => s.limitMb));
    final mb = usage / 1048576;
    final warn = mb >= limit * 0.8;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Logo(size: 26),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Chip(
              avatar: Icon(Icons.signal_cellular_alt,
                  size: 16, color: warn ? kRed : Colors.white70),
              label: Text('${mb.toStringAsFixed(1)} Mo'),
              backgroundColor: warn ? kDeepRed : Colors.black54,
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(feedProvider.notifier).refresh(),
        child: feed.when(
          loading: () => const Center(child: CircularProgressIndicator(color: kRed)),
          error: (e, _) => ListView(children: const [
            SizedBox(height: 160),
            Icon(Icons.wifi_off, size: 48),
            SizedBox(height: 12),
            Center(
                child: Text('Connexion indisponible.\nTirez pour réessayer.',
                    textAlign: TextAlign.center)),
          ]),
          data: (d) {
            final sections = d.sections;
            final hero = sections.isNotEmpty && sections.first.items.isNotEmpty
                ? sections.first.items.first
                : null;
            return ListView(padding: EdgeInsets.zero, children: [
              if (hero != null) _Hero(hero),
              const ShortcutsRow(),
              if (warn)
                Container(
                  color: kDeepRed,
                  padding: const EdgeInsets.all(10),
                  child: Text('Vous approchez de votre plafond de $limit Mo cette semaine.'),
                ),
              for (var i = 0; i < sections.length; i++)
                _Row(
                  sections[i].title,
                  i == 0 ? sections[i].items.skip(1).toList() : sections[i].items,
                ),
              const SizedBox(height: 24),
            ]);
          },
        ),
      ),
    );
  }
}

// Bandeau vedette
class _Hero extends StatelessWidget {
  const _Hero(this.item);
  final TitleItem item;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 430,
      child: Stack(fit: StackFit.expand, children: [
        if (item.poster != null)
          CachedNetworkImage(
            imageUrl: item.poster!,
            cacheManager: flixbayImageCache,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            errorWidget: (_, __, ___) => const ColoredBox(color: kWine),
          )
        else
          const ColoredBox(color: kWine),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black54, Colors.transparent, kWine, kBlack],
              stops: [0, 0.35, 0.8, 1],
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 16,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('${item.typeLabel} • ${item.year}',
                  style: const TextStyle(color: Colors.white70)),
              if (item.isNew) ...[const SizedBox(width: 8), const NewBadge()],
            ]),
            const SizedBox(height: 4),
            Text(item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => context.push('/title/${item.id}'),
              icon: const Icon(Icons.info_outline),
              label: const Text('Voir la fiche'),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.title, this.items);
  final String title;
  final List<TitleItem> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
        child: Text(title,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700)),
      ),
      SizedBox(
        height: 200,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) => Poster(items[i]),
        ),
      ),
    ]);
  }
}

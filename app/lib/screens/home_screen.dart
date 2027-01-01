import 'shorts.dart';
import 'ads.dart';
import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/theme.dart';
import '../models/mix.dart';
import '../models/title.dart';
import '../providers/feed.dart';
import '../providers/mix_provider.dart';
import '../providers/settings.dart';
import '../widgets/logo.dart';
import '../widgets/poster.dart';
import '../widgets/social_row.dart';

/// Ouvre un élément de l'accueil selon sa nature.
/// Fiche TMDB / vidéo YouTube / musique : il faut toucher la vignette.
/// Radio et TV : on passe par leur écran (accès selon l'abonnement).
void openMix(BuildContext context, MixItem it) {
  final r = it.ref;
  if (it.kind == 'tmdb' && r != null) {
    context.push('/title/$r');
  } else if (it.kind == 'youtube' && r != null) {
    context.push('/yt/$r');
  } else if (it.kind == 'music' && r != null) {
    context.push('/audio', extra: {
      'title': it.title,
      'url': r,
      'isLive': false,
      'subtitle': it.subtitle,
    });
  } else if (it.kind == 'pt' && r != null) {
    context.push('/player', extra: {
      'title': it.title,
      'source': r,
      'local': false,
      'poster': it.image,
    });
  } else if (it.kind == 'radio') {
    context.push('/radio');
  } else if (it.kind == 'tv') {
    context.push('/tv');
  }
}

IconData _iconOf(String kind) {
  switch (kind) {
    case 'youtube':
      return Icons.smart_display;
    case 'music':
      return Icons.music_note;
    case 'pt':
      return Icons.theaters;
    case 'radio':
      return Icons.radio;
    case 'tv':
      return Icons.live_tv;
    default:
      return Icons.movie_outlined;
  }
}

String _labelOf(String kind) {
  switch (kind) {
    case 'youtube':
      return 'YouTube';
    case 'music':
      return 'Musique';
    case 'pt':
      return 'Film';
    case 'radio':
      return 'Radio';
    case 'tv':
      return 'TV';
    default:
      return 'Fiche';
  }
}

String _buttonOf(String kind) {
  switch (kind) {
    case 'youtube':
    case 'pt':
      return 'Regarder';
    case 'music':
      return 'Écouter';
    case 'radio':
    case 'tv':
      return 'Voir le direct';
    default:
      return 'Voir la fiche';
  }
}

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(feedProvider);
    final mix = ref.watch(mixProvider).valueOrNull;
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
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () => context.push('/search'),
          ),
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
        onRefresh: () async {
          ref.read(mixProvider.notifier).load(force: true);
          await ref.read(feedProvider.notifier).refresh();
        },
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
            final fallback = <MixItem>[
              for (final sec in sections)
                for (final t in sec.items.take(2))
                  if (t.poster != null)
                    MixItem(
                      kind: 'tmdb',
                      id: t.id,
                      title: t.title,
                      subtitle: 'Fiche • ${t.typeLabel} ${t.year}',
                      image: t.poster,
                      ref: t.id,
                    ),
            ].take(8).toList();
            final banner = (mix != null && mix.banner.isNotEmpty) ? mix.banner : fallback;

            // Rangées TMDB (fiches d'information)
            final tmdbRows = <Widget>[
              for (var i = 0; i < sections.length; i++)
                _Row(sections[i].title, sections[i].items),
            ];

            // Rangées YouTube, musique, radios, TV
            final extraRows = <Widget>[
              if (mix != null && mix.youtube.isNotEmpty)
                _MixRow('YouTube à regarder', mix.youtube,
                    ar: 16 / 9, width: 170, route: '/youtube'),
              if (mix != null && mix.music.isNotEmpty)
                _MixRow('Musique libre', mix.music, ar: 1, width: 120, route: '/music'),
              if (mix != null && mix.peertube.isNotEmpty)
                _MixRow('Films PeerTube', mix.peertube,
                    ar: 16 / 9, width: 170, route: '/pt'),
              if (mix != null && mix.radio.isNotEmpty)
                _MixRow('Radios en direct', mix.radio,
                    ar: 1, width: 120, route: '/radio'),
              if (mix != null && mix.tv.isNotEmpty)
                _MixRow('TV en direct', mix.tv,
                    ar: 16 / 9, width: 170, route: '/tv'),
            ];

            // On alterne : une rangée TMDB, une rangée d'une autre source...
            final body = <Widget>[];
            for (var i = 0; i < tmdbRows.length || i < extraRows.length; i++) {
              if (i < tmdbRows.length) body.add(tmdbRows[i]);
              if (i < extraRows.length) body.add(extraRows[i]);
            }

            return ListView(padding: EdgeInsets.zero, children: [
              if (banner.isNotEmpty) AdSlot(child: _Banner(banner)),
              const ShortsRow(),
              const SocialRow(),
              if (warn)
                Container(
                  color: kDeepRed,
                  padding: const EdgeInsets.all(10),
                  child: Text('Vous approchez de votre plafond de $limit Mo cette semaine.'),
                ),
              ...body,
              const SizedBox(height: 24),
            ]);
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Bandeau d'annonces : défile tout seul (toutes les 5 s), mélange TMDB / YouTube / musique.
class _Banner extends StatefulWidget {
  const _Banner(this.items);
  final List<MixItem> items;

  @override
  State<_Banner> createState() => _BannerState();
}

class _BannerState extends State<_Banner> {
  final PageController _ctrl = PageController();
  Timer? _timer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_ctrl.hasClients || widget.items.length < 2) return;
      final next = (_page + 1) % widget.items.length;
      _ctrl.animateToPage(
        next,
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    return SizedBox(
      height: 430,
      child: Stack(children: [
        PageView.builder(
          controller: _ctrl,
          itemCount: items.length,
          onPageChanged: (i) => setState(() => _page = i),
          itemBuilder: (_, i) => _BannerSlide(items[i]),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 8,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < items.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 2.5),
                width: i == _page ? 16 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: i == _page ? kRed : Colors.white38,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _BannerSlide extends StatelessWidget {
  const _BannerSlide(this.item);
  final MixItem item;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => openMix(context, item),
      child: Stack(fit: StackFit.expand, children: [
        if (item.image != null)
          CachedNetworkImage(
            imageUrl: item.image!,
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
          bottom: 28,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: kDeepRed,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(_iconOf(item.kind), size: 14),
                const SizedBox(width: 4),
                Text(_labelOf(item.kind),
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
              ]),
            ),
            const SizedBox(height: 8),
            Text(item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            if (item.subtitle.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(item.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70)),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => openMix(context, item),
              icon: Icon(item.kind == 'tmdb' ? Icons.info_outline : Icons.play_arrow),
              label: Text(_buttonOf(item.kind)),
            ),
          ]),
        ),
      ]),
    );
  }
}

// Rangée d'affiches TMDB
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

// Rangée YouTube / musique / radios / TV
class _MixRow extends StatelessWidget {
  const _MixRow(this.title, this.items,
      {required this.ar, required this.width, this.route});
  final String title;
  final List<MixItem> items;
  final double ar, width; // ar = rapport largeur/hauteur de la vignette
  final String? route;

  @override
  Widget build(BuildContext context) {
    final imgH = width / ar;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 8, 4),
        child: Row(children: [
          Expanded(
            child: Text(title,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
          ),
          if (route != null)
            TextButton(
              onPressed: () => context.push(route!),
              child: const Text('Voir tout'),
            ),
        ]),
      ),
      SizedBox(
        height: imgH + 66,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) => _MixCard(items[i], width: width, ar: ar),
        ),
      ),
    ]);
  }
}

class _MixCard extends StatelessWidget {
  const _MixCard(this.item, {required this.width, required this.ar});
  final MixItem item;
  final double width, ar;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      color: kSurface,
      child: Center(child: Icon(_iconOf(item.kind))),
    );
    return GestureDetector(
      onTap: () => openMix(context, item),
      child: SizedBox(
        width: width,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AspectRatio(
            aspectRatio: ar,
            child: Stack(fit: StackFit.expand, children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: item.image == null
                    ? placeholder
                    : CachedNetworkImage(
                        imageUrl: item.image!,
                        cacheManager: flixbayImageCache,
                        memCacheWidth: 400,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => Container(color: kSurface),
                        errorWidget: (_, __, ___) => placeholder,
                      ),
              ),
              Positioned(
                right: 6,
                bottom: 6,
                child: Icon(_iconOf(item.kind), size: 18, color: Colors.white70),
              ),
            ]),
          ),
          const SizedBox(height: 4),
          Text(item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall),
          if (item.subtitle.isNotEmpty)
            Text(item.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: Colors.white54)),
        ]),
      ),
    );
  }
}

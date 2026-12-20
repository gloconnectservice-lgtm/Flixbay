import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import '../core/downloads.dart';
import '../core/theme.dart';
import '../features/subscription/access.dart';
import '../features/subscription/subscription_models.dart' as sub;
import '../models/title.dart';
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
        loading: () => const Center(child: CircularProgressIndicator(color: kRed)),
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
                width: double.infinity,
                fit: BoxFit.cover,
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (d.files.isEmpty && d.item.id.startsWith('tmdb:')) const _InfoNotice(),
                Text(d.item.title, style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 6),
                Text(meta),
                if (d.item.rating > 0) ...[
                  const SizedBox(height: 6),
                  Row(children: [
                    const Icon(Icons.star, size: 18, color: Colors.amber),
                    const SizedBox(width: 4),
                    Text(d.item.rating.toStringAsFixed(1)),
                  ]),
                ],
                const SizedBox(height: 10),
                Wrap(spacing: 6, children: [
                  for (final g in d.genres) Chip(label: Text(g)),
                ]),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: () =>
                      ref.read(favoritesProvider.notifier).toggle(d.item),
                  icon: Icon(isFav ? Icons.favorite : Icons.favorite_border),
                  label: Text(isFav ? 'Dans mes favoris' : 'Ajouter aux favoris'),
                ),
                if (d.trailerKey != null) ...[
                  const SizedBox(height: 16),
                  TrailerBox(d.trailerKey!),
                ],
                if (d.files.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text('Gratuit et légal',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    'Licence : ${d.license}${d.creator.isEmpty ? '' : ' • ${d.creator}'}',
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                  const SizedBox(height: 4),
                  for (final f in d.files) _FileRow(d, f),
                ],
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

/// Bande-annonce lue dans l'app (lecteur officiel YouTube intégré).
/// Rien n'est chargé avant que l'utilisateur appuie : pas de data gaspillée.
class TrailerBox extends StatefulWidget {
  const TrailerBox(this.videoId, {super.key});
  final String videoId;

  @override
  State<TrailerBox> createState() => _TrailerBoxState();
}

class _TrailerBoxState extends State<TrailerBox> {
  YoutubePlayerController? _c;

  void _start() {
    setState(() {
      _c = YoutubePlayerController.fromVideoId(
        videoId: widget.videoId,
        autoPlay: true,
        params: const YoutubePlayerParams(
          showFullscreenButton: true,
          strictRelatedVideos: true,
          origin: 'https://com.flixbay.moviebay',
        ),
      );
    });
  }

  @override
  void dispose() {
    _c?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: c == null
          ? InkWell(
              onTap: _start,
              child: Container(
                color: kSurface,
                child: const Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.play_circle_outline, size: 56),
                    SizedBox(height: 6),
                    Text('Voir la bande-annonce'),
                  ]),
                ),
              ),
            )
          : YoutubePlayer(controller: c),
    );
  }
}

class _FileRow extends ConsumerWidget {
  const _FileRow(this.detail, this.file);
  final TitleDetail detail;
  final MediaFile file;

  String get _dlId => '${detail.item.id}::${file.name}';

  /// Contenu libre (Internet Archive / domaine public / Creative Commons) :
  /// toujours accessible. Tout autre fichier demande un abonnement.
  bool get _free =>
      detail.item.id.startsWith('archive:') || detail.license.isNotEmpty;

  Future<void> _play(BuildContext context, WidgetRef ref) async {
    if (!_free && !await ensureAccess(context, ref, sub.ContentType.video)) return;
    if (!context.mounted) return;
    context.push('/player', extra: {
      'title': detail.item.title,
      'source': file.url,
      'local': false,
      'poster': detail.item.poster,
    });
  }

  Future<void> _download(BuildContext context, WidgetRef ref) async {
    if (!_free && !await ensureAccess(context, ref, sub.ContentType.download)) return;
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Télécharger ce film ?'),
        content: Text(
            'Taille : ${file.sizeLabel}. Cela consommera cette quantité de data mobile si vous n’êtes pas en Wi-Fi.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Télécharger')),
        ],
      ),
    );
    if (ok != true) return;
    final safe = '${detail.item.id}_${file.name}'
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    ref.read(downloadsProvider.notifier).start(DownloadItem(
          id: _dlId,
          title: detail.item.title,
          url: file.url,
          fileName: safe,
          totalBytes: file.size,
          poster: detail.item.poster,
        ));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Téléchargement lancé. Suivez-le dans « Ma liste ».')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(downloadsProvider);
    DownloadItem? mine;
    for (final d in all) {
      if (d.id == _dlId) mine = d;
    }
    final done = mine != null && mine.status == DlStatus.done;

    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(file.sizeLabel),
      subtitle: Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          tooltip: 'Regarder en ligne',
          icon: const Icon(Icons.play_arrow),
          onPressed: () => _play(context, ref),
        ),
        IconButton(
          tooltip: done ? 'Déjà téléchargé' : 'Télécharger',
          icon: Icon(done ? Icons.check_circle : Icons.download, color: kRed),
          onPressed: done ? null : () => _download(context, ref),
        ),
      ]),
    );
  }
}


/// Mention affichée sur les fiches TMDB : le contenu lui-même n'est pas dans l'application.
class _InfoNotice extends StatelessWidget {
  const _InfoNotice();

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0x597A0C16),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0x80D1202F)),
        ),
        child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.info_outline, size: 20, color: kRed),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Fiche d’information : ce film ou cette série n’est pas disponible dans l’application. '
              'Vous voyez ici les informations liées à ce contenu (synopsis, note, bande-annonce).',
              style: TextStyle(fontSize: 13),
            ),
          ),
        ]),
      );
}

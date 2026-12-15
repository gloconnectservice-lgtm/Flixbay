import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/downloads.dart';
import '../core/theme.dart';
import '../features/subscription/access.dart';
import '../features/subscription/subscription_models.dart';
import '../models/title.dart';
import '../providers/data.dart';
import '../widgets/poster.dart';
import 'comic_reader_screen.dart';

final searchAllProvider =
    FutureProvider.family<List<SearchHit>, String>((ref, q) async {
  return ref.watch(apiProvider).searchAll(q);
});

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});
  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  Timer? _debounce;
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    // Attend 500 ms après la dernière frappe pour économiser la data
    _debounce = Timer(const Duration(milliseconds: 500),
        () => setState(() => _query = v.trim().toLowerCase()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          onChanged: _onChanged,
          decoration: const InputDecoration(
              hintText: 'Rechercher un film, une série, un titre…',
              border: InputBorder.none),
        ),
      ),
      body: _query.length < 2
          ? const Center(child: Text('Tapez au moins 2 lettres'))
          : ref.watch(searchAllProvider(_query)).when(
                loading: () => const Center(child: CircularProgressIndicator(color: kRed)),
                error: (_, __) => const Center(child: Text('Recherche impossible')),
                data: (hits) => hits.isEmpty
                    ? const Center(child: Text('Aucun résultat'))
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 24),
                        itemCount: hits.length,
                        itemBuilder: (_, i) => _HitRow(hits[i]),
                      ),
              ),
    );
  }
}

class _HitRow extends ConsumerWidget {
  const _HitRow(this.hit);
  final SearchHit hit;

  IconData get _icon {
    switch (hit.kind) {
      case 'audio':
      case 'podcast':
        return Icons.headphones;
      case 'radio':
        return Icons.radio;
      case 'tv':
        return Icons.live_tv;
      case 'catalog':
        return Icons.movie_outlined;
      case 'comic':
      case 'webtoon':
        return Icons.menu_book;
      default:
        return Icons.play_circle_outline;
    }
  }

  /// Droit nécessaire pour ouvrir ce résultat (null = libre).
  ContentType? get _required {
    switch (hit.kind) {
      case 'catalog':
      case 'audio':
      case 'podcast':
        return null;
      case 'radio':
        return ContentType.radio;
      case 'tv':
        return ContentType.tv;
      case 'webtoon':
        return ContentType.webtoon;
      case 'comic':
        return ContentType.comic;
      default:
        return hit.free ? null : ContentType.video;
    }
  }

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    if (hit.isCatalog) {
      context.push('/title/${hit.id}');
      return;
    }
    final need = _required;
    if (need != null && !await ensureAccess(context, ref, need)) return;
    if (!context.mounted) return;
    if (hit.kind == 'comic' || hit.kind == 'webtoon') {
      openComicHit(context, hit);
      return;
    }
    if (hit.youtubeId != null) {
      context.push('/yt/${hit.youtubeId}');
      return;
    }
    if (hit.externalUrl != null) {
      await launchUrl(Uri.parse(hit.externalUrl!), mode: LaunchMode.externalApplication);
      return;
    }
    final url = hit.streamUrl ?? (hit.files.isNotEmpty ? hit.files.first.url : null);
    if (url != null) {
      if (hit.kind == 'radio' || hit.kind == 'podcast' || hit.kind == 'audio') {
        context.push('/audio', extra: {
          'title': hit.title,
          'url': url,
          'isLive': hit.kind == 'radio',
          'subtitle': hit.note,
        });
        return;
      }
      context.push('/player', extra: {
        'title': hit.title,
        'source': url,
        'local': false,
        'poster': hit.poster,
      });
    } else if (hit.detailId != null) {
      context.push('/title/${hit.detailId}');
    }
  }

  void _snack(BuildContext context, String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _download(BuildContext context, WidgetRef ref) async {
    // Webtoon / BD : réservés Premium ; autres contenus : téléchargement Standard ou Premium.
    final need = hit.kind == 'webtoon'
        ? ContentType.webtoon
        : hit.kind == 'comic'
            ? ContentType.comic
            : ContentType.download;
    if (!hit.free && !await ensureAccess(context, ref, need)) return;
    if (!context.mounted) return;
    // Webtoon sans fichier : on télécharge directement les pages
    if (hit.pages.isNotEmpty && hit.files.isEmpty) {
      ref.read(downloadsProvider.notifier).start(DownloadItem(
            id: '${hit.id}::pages',
            title: hit.title,
            url: hit.pages.first,
            fileName: '${hit.id}_pages'.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_'),
            poster: hit.poster,
            pages: hit.pages,
          ));
      _snack(context, 'Téléchargement lancé. Suivez-le dans « Ma liste ».');
      return;
    }
    var files = hit.files;
    if (files.isEmpty && hit.detailId != null) {
      try {
        files = (await ref.read(apiProvider).detail(hit.detailId!)).files;
      } catch (_) {}
    }
    if (!context.mounted) return;
    if (files.isEmpty) {
      _snack(context, 'Téléchargement indisponible pour ce contenu.');
      return;
    }
    final file = await showDialog<MediaFile>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Télécharger'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(hit.title, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 8),
          const Text('Choisissez la taille. Cela consommera de la data mobile hors Wi-Fi.',
              style: TextStyle(fontSize: 12, color: Colors.white70)),
          const SizedBox(height: 8),
          for (final f in files)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.download, color: kRed),
              title: Text(f.size > 0 ? f.sizeLabel : 'Taille inconnue'),
              onTap: () => Navigator.pop(ctx, f),
            ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
        ],
      ),
    );
    if (file == null) return;
    final safe = '${hit.id}_${file.name}'.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    ref.read(downloadsProvider.notifier).start(DownloadItem(
          id: '${hit.id}::${file.name}',
          title: hit.title,
          url: file.url,
          fileName: safe,
          totalBytes: file.size,
          poster: hit.poster,
        ));
    if (context.mounted) {
      _snack(context, 'Téléchargement lancé. Suivez-le dans « Ma liste ».');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subtitle = [if (hit.year.isNotEmpty) hit.year, if (hit.note.isNotEmpty) hit.note].join(' • ');
    return InkWell(
      onTap: () => _open(context, ref),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: 56,
              height: 80,
              child: hit.poster == null
                  ? Container(color: kSurface, child: Icon(_icon))
                  : CachedNetworkImage(
                      imageUrl: hit.poster!,
                      cacheManager: flixbayImageCache,
                      memCacheWidth: 200,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => Container(color: kSurface, child: Icon(_icon)),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(hit.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Colors.white60)),
              ],
            ]),
          ),
          const SizedBox(width: 8),
          if (hit.downloadable)
            IconButton.filled(
              tooltip: 'Télécharger',
              style: IconButton.styleFrom(backgroundColor: kRed),
              onPressed: () => _download(context, ref),
              icon: const Icon(Icons.download, color: Colors.white),
            )
          else if (hit.externalUrl != null)
            IconButton.filled(
              tooltip: 'Ouvrir dans Telegram',
              style: IconButton.styleFrom(backgroundColor: kRed),
              onPressed: () => launchUrl(Uri.parse(hit.externalUrl!), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.download, color: Colors.white),
            )
          else
            Icon(hit.isCatalog ? Icons.chevron_right : _icon, color: Colors.white54),
        ]),
      ),
    );
  }
}

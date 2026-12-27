import 'dart:io';

import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/downloads.dart';
import '../core/theme.dart';
import 'favorites_screen.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Ma liste'),
          bottom: const TabBar(
            indicatorColor: kRed,
            tabs: [Tab(text: 'Téléchargements'), Tab(text: 'Favoris')],
          ),
        ),
        body: const TabBarView(children: [DownloadsView(), FavoritesScreen()]),
      ),
    );
  }
}

class DownloadsView extends ConsumerWidget {
  const DownloadsView({super.key});

  String _label(DownloadItem d) {
    switch (d.status) {
      case DlStatus.done:
        return d.pages.isNotEmpty
            ? 'Terminé • ${d.pages.length} pages'
            : 'Terminé • ${fmtMb(d.totalBytes > 0 ? d.totalBytes : d.received)}';
      case DlStatus.downloading:
        return d.pages.isNotEmpty
            ? '${(d.progress * 100).round()} % • ${d.pagesDone} / ${d.pages.length} pages'
            : '${(d.progress * 100).round()} % • ${fmtMb(d.received)} / ${fmtMb(d.totalBytes)}';
      case DlStatus.error:
        return 'Échec • touchez ▶ pour réessayer';
      case DlStatus.paused:
      case DlStatus.queued:
        return 'En pause • ${(d.progress * 100).round()} %';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(downloadsProvider);
    final n = ref.read(downloadsProvider.notifier);

    if (items.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Aucun téléchargement.\nOuvrez l’onglet « Gratuits » pour en ajouter.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final d = items[i];
        return Card(
          color: kSurface,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 4, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(d.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
                const SizedBox(height: 8),
                if (d.status != DlStatus.done)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: LinearProgressIndicator(
                      value: d.progress,
                      color: kRed,
                      backgroundColor: Colors.white12,
                    ),
                  ),
                Row(children: [
                  Expanded(
                    child: Text(_label(d),
                        style: const TextStyle(fontSize: 12, color: Colors.white70)),
                  ),
                  if (d.status == DlStatus.downloading)
                    IconButton(
                      icon: const Icon(Icons.pause),
                      onPressed: () => n.pause(d.id),
                    ),
                  if (d.status == DlStatus.paused ||
                      d.status == DlStatus.error ||
                      d.status == DlStatus.queued)
                    IconButton(
                      icon: const Icon(Icons.play_arrow),
                      onPressed: () => n.resume(d.id),
                    ),
                  if (d.status == DlStatus.done)
                    IconButton(
                      icon: Icon(d.isComic ? Icons.menu_book : Icons.play_circle_fill, color: kRed),
                      onPressed: () async {
                        final path = await n.localPath(d);
                        if (!context.mounted) return;
                        if (d.pages.isNotEmpty) {
                          // Webtoon téléchargé page par page : dossier d'images
                          context.push('/reader', extra: {'title': d.title, 'path': path});
                          return;
                        }
                        if (d.fileName.toLowerCase().endsWith('.cbz')) {
                          context.push('/reader', extra: {
                            'title': d.title,
                            'source': path,
                            'local': true,
                            'vertical': false,
                          });
                          return;
                        }
                        // Musique ou podcast téléchargé : même lecteur que celui des flux en ligne
                        // (disque qui tourne, mini-lecteur, lecture en arrière-plan)
                        if (RegExp(r'\.(mp3|m4a|aac|ogg|oga|opus|wav|flac|wma)$', caseSensitive: false)
                            .hasMatch(d.fileName)) {
                          context.push('/audio', extra: {
                            'title': d.title,
                            'url': path,
                            'isLive': false,
                            'subtitle': 'Téléchargé',
                            'image': d.poster,
                          });
                          return;
                        }
                        context.push('/player', extra: {
                          'title': d.title,
                          'source': path,
                          'local': true,
                        });
                      },
                    ),
                  if (RegExp(r'\.(mp4|mkv|mov|webm|3gp|jpg|jpeg|png|mp3|m4a|aac|ogg|oga|opus|wav|flac)$', caseSensitive: false)
                      .hasMatch(d.fileName))
                    IconButton(
                      tooltip: 'Save',
                      icon: const Icon(Icons.save_alt),
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        var message = 'Enregistré dans la galerie';
                        try {
                          final path = await n.localPath(d);
                          // Audio : copié dans le dossier Music du téléphone
                          if (RegExp(r'\.(mp3|m4a|aac|ogg|oga|opus|wav|flac)$', caseSensitive: false)
                              .hasMatch(d.fileName)) {
                            await File(path).copy('/storage/emulated/0/Music/${d.fileName}');
                            messenger.showSnackBar(const SnackBar(
                                content: Text('Enregistré dans le dossier Music')));
                            return;
                          }
                          await Gal.requestAccess();
                          RegExp(r'\.(jpg|jpeg|png)$', caseSensitive: false).hasMatch(d.fileName)
                              ? await Gal.putImage(path)
                              : await Gal.putVideo(path);
                        } catch (_) {
                          message = 'Enregistrement impossible';
                        }
                        messenger.showSnackBar(SnackBar(content: Text(message)));
                      },
                    ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => n.remove(d.id),
                  ),
                ]),
              ],
            ),
          ),
        );
      },
    );
  }
}

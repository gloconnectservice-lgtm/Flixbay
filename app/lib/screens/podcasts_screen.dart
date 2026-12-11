import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/downloads.dart';
import '../core/theme.dart';
import '../features/subscription/access.dart';
import '../features/subscription/subscription_models.dart';
import '../models/title.dart';
import '../providers/data.dart';

final podcastsProvider =
    FutureProvider.family<List<SearchHit>, String>(
        (ref, q) => ref.watch(apiProvider).browse('podcast', q));

class PodcastsScreen extends ConsumerStatefulWidget {
  const PodcastsScreen({super.key});
  @override
  ConsumerState<PodcastsScreen> createState() => _PodcastsScreenState();
}

class _PodcastsScreenState extends ConsumerState<PodcastsScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(podcastsProvider(_q));
    return Scaffold(
      appBar: AppBar(title: const Text('Podcasts')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Rechercher un podcast…',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (v) => setState(() => _q = v.trim()),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              'Écoute libre. Le téléchargement demande un abonnement Standard ou Premium.',
              style: TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ),
          Expanded(
            child: async.when(
              loading: () => const Center(child: CircularProgressIndicator(color: kRed)),
              error: (_, __) => const Center(child: Text('Podcasts indisponibles')),
              data: (items) => items.isEmpty
                  ? const Center(
                      child: Text(
                        'Aucun podcast.\nAjoutez un flux RSS via Admin → Sources.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView.builder(
                      itemCount: items.length,
                      itemBuilder: (_, i) {
                        final h = items[i];
                        final url = h.streamUrl ??
                            (h.files.isNotEmpty ? h.files.first.url : null);
                        return ListTile(
                          leading: const Icon(Icons.podcasts, color: kRed),
                          title: Text(h.title),
                          subtitle: Text(h.note.isEmpty ? 'Podcast' : h.note),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (h.downloadable && h.files.isNotEmpty)
                                IconButton(
                                  icon: const Icon(Icons.download),
                                  onPressed: () async {
                                    if (!h.free &&
                                        !await ensureAccess(context, ref, ContentType.download)) {
                                      return;
                                    }
                                    final f = h.files.first;
                                    ref.read(downloadsProvider.notifier).start(
                                          DownloadItem(
                                            id: h.id,
                                            title: h.title,
                                            url: f.url,
                                            fileName: f.name,
                                            totalBytes: f.size,
                                          ),
                                        );
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('Téléchargement ajouté')),
                                    );
                                  },
                                ),
                              IconButton(
                                icon: const Icon(Icons.play_arrow),
                                onPressed: url == null
                                    ? null
                                    : () => context.push('/audio', extra: {
                                          'title': h.title,
                                          'url': url,
                                          'isLive': false,
                                        }),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

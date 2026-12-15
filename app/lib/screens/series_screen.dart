import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/theme.dart';
import '../features/subscription/access.dart';
import '../features/subscription/subscription_models.dart';
import '../models/title.dart';
import '../providers/data.dart';

final seriesProvider = FutureProvider.family<List<SearchHit>, String>(
    (ref, q) => ref.watch(apiProvider).browse('series', q));

/// Section Feuilletons : épisodes des sources « Feuilletons » ajoutées par l'administrateur.
class SeriesScreen extends StatelessWidget {
  const SeriesScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Feuilletons')),
        body: const AccessGate(type: ContentType.video, child: _SeriesBody()),
      );
}

class _SeriesBody extends ConsumerStatefulWidget {
  const _SeriesBody();
  @override
  ConsumerState<_SeriesBody> createState() => _SeriesBodyState();
}

class _SeriesBodyState extends ConsumerState<_SeriesBody> {
  String _q = '';

  static final _audio = RegExp(r'\.(mp3|m4a|aac|ogg)(\?|#|$)', caseSensitive: false);

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(seriesProvider(_q));
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Rechercher un feuilleton…',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (v) => setState(() => _q = v.trim()),
        ),
      ),
      Expanded(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator(color: kRed)),
          error: (_, __) => const Center(child: Text('Feuilletons indisponibles')),
          data: (items) => items.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Aucun feuilleton pour le moment.\n\nAdmin → Sources → « Feuilletons (flux RSS vidéo / audio) ».',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (_, i) {
                    final h = items[i];
                    final url = h.streamUrl ?? (h.files.isNotEmpty ? h.files.first.url : null);
                    return ListTile(
                      leading: const Icon(Icons.movie_filter, color: kRed),
                      title: Text(h.title),
                      subtitle: Text(h.note.isEmpty ? 'Feuilleton' : h.note),
                      trailing: const Icon(Icons.play_arrow),
                      onTap: url == null
                          ? null
                          : () => _audio.hasMatch(url)
                              ? context.push('/audio', extra: {
                                  'title': h.title,
                                  'url': url,
                                  'isLive': false,
                                  'subtitle': h.note,
                                })
                              : context.push('/player', extra: {
                                  'title': h.title,
                                  'source': url,
                                  'local': false,
                                  'poster': h.poster,
                                }),
                    );
                  },
                ),
        ),
      ),
    ]);
  }
}

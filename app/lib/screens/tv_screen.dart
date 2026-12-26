import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/theme.dart';
import '../features/subscription/access.dart';
import '../features/subscription/subscription_models.dart';
import '../models/title.dart';
import '../providers/data.dart';

final tvProvider = FutureProvider.family<List<SearchHit>, String>(
    (ref, q) => ref.watch(apiProvider).browse('tv', q));

/// Chaînes TV en direct uniquement (Premium).
class TvScreen extends StatelessWidget {
  const TvScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Télévision'), actions: [
          Consumer(
            builder: (_, ref, __) => IconButton(
              tooltip: 'Actualiser les chaînes',
              icon: const Icon(Icons.refresh),
              onPressed: () => ref.invalidate(tvProvider),
            ),
          ),
        ]),
        body: const AccessGate(type: ContentType.tv, child: _TvBody()),
      );
}

class _TvBody extends ConsumerStatefulWidget {
  const _TvBody();
  @override
  ConsumerState<_TvBody> createState() => _TvBodyState();
}

class _TvBodyState extends ConsumerState<_TvBody> {
  String _q = '';

  // Thèmes : le mot-clé filtre sur le nom ou la catégorie de la chaîne (playlists iptv-org).
  static const _themes = <(String, String)>[
    ('Tout', ''),
    ('Journal', 'news'),
    ('Jeunesse', 'kids'),
    ('Sport', 'sports'),
    ('Documentaire', 'documentary'),
  ];

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(tvProvider(_q));
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Rechercher une chaîne…',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (v) => setState(() => _q = v.trim()),
        ),
      ),
      SizedBox(
        height: 44,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          children: [
            for (final t in _themes)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(t.$1),
                  selected: _q == t.$2,
                  onSelected: (_) => setState(() => _q = t.$2),
                ),
              ),
          ],
        ),
      ),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 12),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text('Direct uniquement — pas de téléchargement',
              style: TextStyle(fontSize: 12, color: Colors.white70)),
        ),
      ),
      Expanded(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator(color: kRed)),
          error: (_, __) => const Center(child: Text('Chaînes indisponibles')),
          data: (items) => items.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Aucune chaîne pour le moment.\n\nAdmin → Sources → « Chaîne de télévision (flux) ».',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (_, i) {
                    final h = items[i];
                    final url = h.streamUrl;
                    return ListTile(
                      leading: const Icon(Icons.live_tv, color: kRed),
                      title: Text(h.title),
                      subtitle: const Text('EN DIRECT'),
                      trailing: const Icon(Icons.play_arrow),
                      onTap: url == null
                          ? null
                          : () => context.push('/player', extra: {
                                'title': h.title,
                                'source': url,
                                'local': false,
                              }),
                    );
                  },
                ),
        ),
      ),
    ]);
  }
}

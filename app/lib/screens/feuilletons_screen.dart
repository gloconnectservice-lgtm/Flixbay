import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/theme.dart';
import '../features/subscription/access.dart';
import '../features/subscription/subscription_models.dart';
import '../models/title.dart';
import '../providers/data.dart';
import 'series_screen.dart';

final _serialsProvider = FutureProvider<List<SearchHit>>(
    (ref) => ref.watch(apiProvider).tvChannels('series'));

/// Feuilletons : les chaînes de feuilletons et novelas, puis les fiches de séries.
class FeuilletonsScreen extends ConsumerWidget {
  const FeuilletonsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: const Text('Feuilletons'), actions: [
          TextButton(
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const SeriesScreen())),
            child: const Text('Fiches séries'),
          ),
        ]),
        body: AccessGate(
          type: ContentType.tv,
          child: Consumer(
            builder: (_, ref, __) => ref.watch(_serialsProvider).when(
                  loading: () => const Center(child: CircularProgressIndicator(color: kRed)),
                  error: (_, __) => const Center(child: Text('Chaînes indisponibles')),
                  data: (items) => items.isEmpty
                      ? const Center(child: Text('Aucune chaîne pour le moment.'))
                      : ListView.builder(
                          itemCount: items.length,
                          itemBuilder: (_, i) {
                            final h = items[i];
                            return ListTile(
                              leading: const Icon(Icons.live_tv, color: kRed),
                              title: Text(h.title),
                              onTap: h.streamUrl == null
                                  ? null
                                  : () => context.push('/player', extra: {
                                        'title': h.title,
                                        'source': h.streamUrl,
                                        'local': false
                                      }),
                            );
                          },
                        ),
                ),
          ),
        ),
      );
}

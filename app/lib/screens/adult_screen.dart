import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/theme.dart';
import '../features/subscription/access.dart';
import '../features/subscription/subscription_models.dart';
import '../models/title.dart';
import '../providers/data.dart';

final adultProvider = FutureProvider.family<List<SearchHit>, String>(
    (ref, q) => ref.watch(apiProvider).browse('adult', q));

/// Section 18+ : chaînes réservées aux adultes, ouvertes chaque nuit de 23 h à 8 h.
/// Le serveur applique aussi cette plage horaire : hors plage, il ne renvoie aucune chaîne.
class AdultScreen extends StatefulWidget {
  const AdultScreen({super.key});
  @override
  State<AdultScreen> createState() => _AdultScreenState();
}

class _AdultScreenState extends State<AdultScreen> {
  bool _confirmed = false;

  bool get _open {
    final h = DateTime.now().hour;
    return h >= 23 || h < 8;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Adulte 18+')),
        body: !_confirmed
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.lock_outline, size: 48, color: kRed),
                    const SizedBox(height: 16),
                    const Text(
                      'Cette section est réservée aux personnes majeures (18 ans et plus).',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: kRed),
                      onPressed: () => setState(() => _confirmed = true),
                      child: const Text('J’ai 18 ans ou plus'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: const Text('Retour'),
                    ),
                  ]),
                ),
              )
            : !_open
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Cette section est accessible chaque nuit de 23 h à 8 h.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : const AccessGate(type: ContentType.tv, child: _AdultBody()),
      );
}

class _AdultBody extends ConsumerStatefulWidget {
  const _AdultBody();
  @override
  ConsumerState<_AdultBody> createState() => _AdultBodyState();
}

class _AdultBodyState extends ConsumerState<_AdultBody> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(adultProvider(_q));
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
      Expanded(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator(color: kRed)),
          error: (_, __) => const Center(child: Text('Chaînes indisponibles')),
          data: (items) => items.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Aucune chaîne pour le moment.\n(Section ouverte de 23 h à 8 h.)',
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

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/theme.dart';
import '../features/subscription/access.dart';
import '../features/subscription/subscription_models.dart';
import '../models/title.dart';
import '../providers/data.dart';

final radioProvider = FutureProvider.family<List<SearchHit>, String>(
    (ref, q) => ref.watch(apiProvider).browse('radio', q));

/// Radio : lecture en direct uniquement (Standard ou Premium).
class RadioScreen extends StatelessWidget {
  const RadioScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Radio')),
        body: const AccessGate(type: ContentType.radio, child: _RadioBody()),
      );
}

class _RadioBody extends ConsumerStatefulWidget {
  const _RadioBody();
  @override
  ConsumerState<_RadioBody> createState() => _RadioBodyState();
}

class _RadioBodyState extends ConsumerState<_RadioBody> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(radioProvider(_q));
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Rechercher une radio…',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (v) => setState(() => _q = v.trim()),
        ),
      ),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 12),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text('Lecture en direct uniquement — pas de téléchargement',
              style: TextStyle(fontSize: 12, color: Colors.white70)),
        ),
      ),
      Expanded(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator(color: kRed)),
          error: (_, __) => const Center(child: Text('Radios indisponibles')),
          data: (items) => items.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Aucune radio pour le moment.\n\nAdmin → Sources → « Radios en direct » ou « Radio (flux manuel) ».',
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
                      leading: const Icon(Icons.radio, color: kRed),
                      title: Text(h.title),
                      subtitle: Text(h.note.isEmpty ? 'En direct' : h.note),
                      trailing: const Icon(Icons.play_arrow),
                      onTap: url == null
                          ? null
                          : () => context.push('/audio', extra: {
                                'title': h.title,
                                'url': url,
                                'isLive': true,
                                'subtitle': h.note,
                              }),
                    );
                  },
                ),
        ),
      ),
    ]);
  }
}

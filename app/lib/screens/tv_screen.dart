import 'official_channels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/theme.dart';
import '../features/subscription/access.dart';
import '../features/subscription/subscription_models.dart';
import '../models/title.dart';
import '../providers/data.dart';

final tvGroupsProvider = FutureProvider<List<Map<String, dynamic>>>(
    (ref) => ref.watch(apiProvider).tvGroups());
final tvChannelsProvider = FutureProvider.family<List<SearchHit>, String>(
    (ref, id) => ref.watch(apiProvider).tvChannels(id));

/// Chaînes TV : pays puis catégories à gauche, chaînes à droite.
class TvScreen extends StatelessWidget {
  const TvScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Télévision'), actions: [
          Consumer(
            builder: (_, ref, __) => IconButton(
              tooltip: 'Actualiser les chaînes',
              icon: const Icon(Icons.refresh),
              onPressed: () {
                ref.invalidate(tvGroupsProvider);
                ref.invalidate(tvChannelsProvider);
              },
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
  String? _id;
  String _q = '';

  static String _flag(String code) => String.fromCharCodes(
      code.toUpperCase().codeUnits.map((c) => 0x1F1E6 + c - 65));

  Widget _group(Map<String, dynamic> g, String selected) => Material(
        color: g['id'] == selected ? kSurface : Colors.transparent,
        child: InkWell(
          onTap: () => setState(() => _id = g['id'] as String),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Row(children: [
              g['country'] != null
                  ? Text(_flag(g['country']), style: const TextStyle(fontSize: 20))
                  : const Icon(Icons.category_outlined, size: 20, color: kRed),
              const SizedBox(width: 8),
              Expanded(
                  child: Text('${g['name']}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12))),
            ]),
          ),
        ),
      );

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
        child: Text(t,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: kRed)),
      );

  Widget _channels(String id) => ref.watch(tvChannelsProvider(id)).when(
        loading: () => const Center(child: CircularProgressIndicator(color: kRed)),
        error: (_, __) => const Center(child: Text('Chaînes indisponibles')),
        data: (all) {
          final items = all.where((h) => h.title.toLowerCase().contains(_q)).toList();
          return ListView.builder(
            itemCount: items.length,
            itemBuilder: (_, i) {
              final h = items[i];
              final url = h.streamUrl;
              return ListTile(
                leading: SizedBox(
                  width: 44,
                  height: 32,
                  child: Image.network(h.poster ?? '',
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Icon(Icons.live_tv, color: kRed)),
                ),
                title: Text(h.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                onTap: url == null
                    ? null
                    : () => context.push('/player',
                        extra: {'title': h.title, 'source': url, 'local': false}),
              );
            },
          );
        },
      );

  @override
  Widget build(BuildContext context) => ref.watch(tvGroupsProvider).when(
        loading: () => const Center(child: CircularProgressIndicator(color: kRed)),
        error: (_, __) => const Center(child: Text('Chaînes indisponibles')),
        data: (groups) {
          if (groups.isEmpty) return const Center(child: Text('Aucune chaîne pour le moment.'));
          final countries = groups.where((g) => g['country'] != null).toList();
          final others = groups.where((g) => g['country'] == null).toList();
          final selected = _id ?? (countries.isNotEmpty ? countries : others).first['id'] as String;
          return Column(children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: TextField(
                decoration: const InputDecoration(
                    isDense: true,
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Chercher dans cette liste…',
                    border: OutlineInputBorder()),
                onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
              ),
            ),
            Expanded(
              child: Row(children: [
                SizedBox(
                  width: 128,
                  child: ListView(children: [
                    _group(const {'id': 'official', 'name': 'Chaînes officielles', 'country': null}, selected),
                    _title('PAYS'),
                    for (final g in countries) _group(g, selected),
                    _title('CATÉGORIES'),
                    for (final g in others) _group(g, selected),
                  ]),
                ),
                const VerticalDivider(width: 1),
                Expanded(
                    child: selected == 'official' ? const OfficialChannels() : _channels(selected)),
              ]),
            ),
          ]);
        },
      );
}

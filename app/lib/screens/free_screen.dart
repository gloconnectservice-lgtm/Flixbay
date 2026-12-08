import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/theme.dart';
import '../models/title.dart';
import '../providers/data.dart';
import '../widgets/poster.dart';

final freeProvider =
    FutureProvider.family<List<TitleItem>, String>((ref, q) async {
  return ref.watch(apiProvider).free(q);
});

final freeHomeProvider = FutureProvider<List<FeedSection>>((ref) async {
  return ref.watch(apiProvider).freeHome();
});

class FreeScreen extends ConsumerStatefulWidget {
  const FreeScreen({super.key});
  @override
  ConsumerState<FreeScreen> createState() => _FreeScreenState();
}

class _FreeScreenState extends ConsumerState<FreeScreen> {
  final _ctl = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Widget _loading() => const Center(child: CircularProgressIndicator(color: kRed));

  Widget _error(VoidCallback retry) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Chargement impossible.', textAlign: TextAlign.center),
          TextButton(onPressed: retry, child: const Text('Réessayer')),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Gratuits')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _ctl,
            textInputAction: TextInputAction.search,
            onSubmitted: (v) => setState(() => _q = v.trim().toLowerCase()),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Chercher un film gratuit…',
              border: const OutlineInputBorder(),
              suffixIcon: _q.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _ctl.clear();
                        setState(() => _q = '');
                      },
                    ),
            ),
          ),
        ),
        Expanded(child: _q.isEmpty ? _home() : _results()),
      ]),
    );
  }

  Widget _home() {
    return ref.watch(freeHomeProvider).when(
          loading: _loading,
          error: (_, __) => _error(() => ref.invalidate(freeHomeProvider)),
          data: (sections) => RefreshIndicator(
            onRefresh: () async => ref.refresh(freeHomeProvider.future),
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                for (final s in sections) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                    child: Text(s.title,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700)),
                  ),
                  for (final it in s.items) _FilmRow(it),
                ],
              ],
            ),
          ),
        );
  }

  Widget _results() {
    return ref.watch(freeProvider(_q)).when(
          loading: _loading,
          error: (_, __) => _error(() => ref.invalidate(freeProvider(_q))),
          data: (list) => list.isEmpty
              ? const Center(child: Text('Aucun résultat'))
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: list.length,
                  itemBuilder: (_, i) => _FilmRow(list[i]),
                ),
        );
  }
}

/// Une ligne de la liste : vignette, titre, année et licence.
class _FilmRow extends StatelessWidget {
  const _FilmRow(this.item);
  final TitleItem item;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => context.push('/title/${item.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: 64,
              height: 92,
              child: item.poster == null
                  ? Container(color: kSurface, child: const Icon(Icons.movie_outlined))
                  : CachedNetworkImage(
                      imageUrl: item.poster!,
                      cacheManager: flixbayImageCache,
                      memCacheWidth: 200,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) =>
                          Container(color: kSurface, child: const Icon(Icons.movie_outlined)),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(
                [if (item.year.isNotEmpty) item.year, if (item.note != null) item.note!].join(' • '),
                style: const TextStyle(fontSize: 12, color: Colors.white60),
              ),
            ]),
          ),
          const Icon(Icons.chevron_right, color: Colors.white38),
        ]),
      ),
    );
  }
}

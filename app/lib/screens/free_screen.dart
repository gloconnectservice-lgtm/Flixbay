import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme.dart';
import '../models/title.dart';
import '../providers/data.dart';
import '../widgets/poster.dart';

final freeProvider =
    FutureProvider.family<List<TitleItem>, String>((ref, q) async {
  return ref.watch(apiProvider).free(q);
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Gratuits et légaux')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _ctl,
            textInputAction: TextInputAction.search,
            onSubmitted: (v) => setState(() => _q = v.trim().toLowerCase()),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Chercher un film libre de droits…',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
            'Films du domaine public et sous licence libre (source : Internet Archive). Téléchargement autorisé.',
            style: TextStyle(fontSize: 12, color: Colors.white60),
          ),
        ),
        Expanded(
          child: ref.watch(freeProvider(_q)).when(
                loading: () =>
                    const Center(child: CircularProgressIndicator(color: kRed)),
                error: (_, __) => const Center(
                    child: Text('Chargement impossible.\nRéessayez plus tard.',
                        textAlign: TextAlign.center)),
                data: (list) => list.isEmpty
                    ? const Center(child: Text('Aucun résultat'))
                    : GridView.builder(
                        padding: const EdgeInsets.all(12),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 3,
                                childAspectRatio: 0.55,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10),
                        itemCount: list.length,
                        itemBuilder: (_, i) => Poster(list[i]),
                      ),
              ),
        ),
      ]),
    );
  }
}

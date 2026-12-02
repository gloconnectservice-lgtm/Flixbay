import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/data.dart';
import '../widgets/poster.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});
  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  Timer? _debounce;
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    // Attend 500 ms après la dernière frappe pour économiser les requêtes
    _debounce = Timer(const Duration(milliseconds: 500),
        () => setState(() => _query = v.trim().toLowerCase()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: false,
          onChanged: _onChanged,
          decoration: const InputDecoration(
              hintText: 'Rechercher un film, une série, un manga…',
              border: InputBorder.none),
        ),
      ),
      body: _query.length < 2
          ? const Center(child: Text('Tapez au moins 2 lettres'))
          : ref.watch(searchProvider(_query)).when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, __) => const Center(child: Text('Recherche impossible')),
                data: (list) => list.isEmpty
                    ? const Center(child: Text('Aucun résultat'))
                    : GridView.builder(
                        padding: const EdgeInsets.all(12),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            childAspectRatio: 0.55,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10),
                        itemCount: list.length,
                        itemBuilder: (_, i) => Poster(list[i]),
                      ),
              ),
    );
  }
}

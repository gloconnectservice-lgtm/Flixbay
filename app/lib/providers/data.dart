import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../core/api_client.dart';
import '../models/title.dart';
import 'settings.dart';

final apiProvider = Provider<ApiClient>((ref) {
  final eco = ref.watch(settingsProvider.select((s) => s.eco));
  return ApiClient(eco, (b) => ref.read(usageProvider.notifier).add(b));
});

// Accueil : réseau d'abord, sinon dernière copie locale (fonctionne hors ligne)
final homeProvider = FutureProvider<HomeData>((ref) async {
  final api = ref.watch(apiProvider);
  final box = Hive.box('app');
  try {
    final data = await api.home();
    box.put('cache_home', jsonEncode(data.toJson()));
    return data;
  } catch (_) {
    final c = box.get('cache_home');
    if (c != null) return HomeData.fromJson(jsonDecode(c));
    rethrow;
  }
});

final searchProvider =
    FutureProvider.family<List<TitleItem>, String>((ref, q) async {
  return ref.watch(apiProvider).search(q);
});

final detailProvider =
    FutureProvider.family<TitleDetail, String>((ref, id) async {
  return ref.watch(apiProvider).detail(id);
});

// Favoris stockés sur le téléphone
class FavoritesNotifier extends StateNotifier<List<TitleItem>> {
  FavoritesNotifier() : super(_load());

  static List<TitleItem> _load() {
    final raw = Hive.box('app').get('favorites');
    if (raw == null) return [];
    return (jsonDecode(raw) as List).map((e) => TitleItem.fromJson(e)).toList();
  }

  bool has(String id) => state.any((t) => t.id == id);

  void toggle(TitleItem t) {
    state = has(t.id) ? state.where((x) => x.id != t.id).toList() : [...state, t];
    Hive.box('app')
        .put('favorites', jsonEncode(state.map((e) => e.toJson()).toList()));
  }
}

final favoritesProvider =
    StateNotifierProvider<FavoritesNotifier, List<TitleItem>>(
        (_) => FavoritesNotifier());

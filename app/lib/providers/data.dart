import '../features/subscription/access.dart' show previewFreeProvider;
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../core/api_client.dart';
import '../models/title.dart';
import 'session.dart';
import 'settings.dart';

final apiProvider = Provider<ApiClient>((ref) {
  final eco = ref.watch(settingsProvider.select((s) => s.eco));
  return ApiClient(
    eco,
    (b) => ref.read(usageProvider.notifier).add(b),
    tokenOf: () => ref.read(sessionProvider)?.token,
    previewFree: () => ref.read(previewFreeProvider),
  );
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

// Favoris : stockés sur le téléphone, et synchronisés avec le compte si connecté
class FavoritesNotifier extends StateNotifier<List<TitleItem>> {
  FavoritesNotifier(this._ref) : super(_load()) {
    Future.microtask(() {
      if (_ref.read(sessionProvider) != null) syncAfterLogin();
    });
  }

  final Ref _ref;

  static List<TitleItem> _load() {
    final raw = Hive.box('app').get('favorites');
    if (raw == null) return [];
    return (jsonDecode(raw) as List).map((e) => TitleItem.fromJson(e)).toList();
  }

  void _persist() => Hive.box('app')
      .put('favorites', jsonEncode(state.map((e) => e.toJson()).toList()));

  void _push() {
    if (_ref.read(sessionProvider) == null) return;
    _ref
        .read(sessionProvider.notifier)
        .pushFavorites(state.map((e) => e.toJson()).toList());
  }

  bool has(String id) => state.any((t) => t.id == id);

  void toggle(TitleItem t) {
    state = has(t.id) ? state.where((x) => x.id != t.id).toList() : [...state, t];
    _persist();
    _push();
  }

  /// Fusionne les favoris du téléphone avec ceux du compte, puis enregistre le tout.
  Future<void> syncAfterLogin() async {
    final remote = await _ref.read(sessionProvider.notifier).fetchFavorites();
    if (remote == null) return;
    final byId = <String, TitleItem>{for (final t in state) t.id: t};
    for (final j in remote) {
      try {
        final t = TitleItem.fromJson(Map<String, dynamic>.from(j as Map));
        byId.putIfAbsent(t.id, () => t);
      } catch (_) {}
    }
    state = byId.values.toList();
    _persist();
    _push();
  }

  /// À la déconnexion : on vide les favoris locaux (téléphone partagé).
  void clearLocal() {
    state = [];
    _persist();
  }
}

final favoritesProvider =
    StateNotifierProvider<FavoritesNotifier, List<TitleItem>>(
        (ref) => FavoritesNotifier(ref));

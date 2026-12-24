import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/title.dart';
import 'data.dart';
import 'settings.dart';

/// Fil d'accueil : affiche la dernière copie enregistrée et ne redemande
/// le serveur au démarrage que si elle a plus de 30 minutes.
class FeedNotifier extends StateNotifier<AsyncValue<FeedData>> {
  FeedNotifier(this._ref) : super(const AsyncValue.loading()) {
    final raw = Hive.box('app').get('cache_feed');
    if (raw != null) {
      try {
        state = AsyncValue.data(FeedData.fromJson(jsonDecode(raw)));
      } catch (_) {}
    }
    final at = Hive.box('app').get('cache_feed_at', defaultValue: 0) as int;
    final age = DateTime.now().millisecondsSinceEpoch - at;
    if (!state.hasValue || age < 0 || age >= _maxAge.inMilliseconds) load();
  }

  static const _maxAge = Duration(minutes: 30);

  final Ref _ref;
  Timer? _timer;

  Future<void> load({bool force = false}) async {
    try {
      final data = await _ref.read(apiProvider).feed(force: force);
      Hive.box('app').put('cache_feed', jsonEncode(data.toJson()));
      Hive.box('app').put('cache_feed_at', DateTime.now().millisecondsSinceEpoch);
      state = AsyncValue.data(data);
    } catch (e, st) {
      if (!state.hasValue) state = AsyncValue.error(e, st);
    }
  }

  /// Tirer pour actualiser : le serveur reconstruit le fil.
  Future<void> refresh() => load(force: true);

  void schedule(int minutes) {
    _timer?.cancel();
    if (minutes > 0) {
      _timer = Timer.periodic(Duration(minutes: minutes), (_) => load());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

final feedProvider =
    StateNotifierProvider<FeedNotifier, AsyncValue<FeedData>>((ref) {
  final n = FeedNotifier(ref);
  ref.listen<int>(
    settingsProvider.select((s) => s.autoRefreshMin),
    (_, minutes) => n.schedule(minutes),
    fireImmediately: true,
  );
  return n;
});

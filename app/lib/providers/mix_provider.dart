import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/mix.dart';
import 'data.dart';

/// Accueil « mélange » : affiche la dernière copie enregistrée et ne redemande
/// le serveur que si elle a plus de 30 minutes ou si elle est incomplète.
class MixNotifier extends StateNotifier<AsyncValue<MixData>> {
  MixNotifier(this._ref) : super(const AsyncValue.loading()) {
    final raw = Hive.box('app').get('cache_mix');
    if (raw != null) {
      try {
        state = AsyncValue.data(MixData.fromJson(jsonDecode(raw)));
      } catch (_) {}
    }
    final at = Hive.box('app').get('cache_mix_at', defaultValue: 0) as int;
    final age = DateTime.now().millisecondsSinceEpoch - at;
    final complete = state.valueOrNull?.youtube.isNotEmpty ?? false;
    if (!complete || age < 0 || age >= _maxAge.inMilliseconds) load();
    _timer = Timer.periodic(_maxAge, (_) => load());
  }

  static const _maxAge = Duration(minutes: 30);

  final Ref _ref;
  Timer? _timer;
  Timer? _retry;
  int _tries = 0;

  Future<void> load({bool force = false}) async {
    try {
      final data = await _ref.read(apiProvider).homeMix(force: force);
      if (!mounted) return;
      Hive.box('app').put('cache_mix', jsonEncode(data.toJson()));
      Hive.box('app').put('cache_mix_at', DateTime.now().millisecondsSinceEpoch);
      state = AsyncValue.data(data);
      // Le fil YouTube se prépare en arrière-plan côté serveur : si la rangée est encore vide,
      // on redemande dans 40 secondes (4 essais au plus).
      if (data.youtube.isEmpty && _tries < 4) {
        _tries++;
        _retry?.cancel();
        _retry = Timer(const Duration(seconds: 40), () => load());
      }
    } catch (e, st) {
      if (mounted && !state.hasValue) state = AsyncValue.error(e, st);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _retry?.cancel();
    super.dispose();
  }
}

final mixProvider =
    StateNotifierProvider<MixNotifier, AsyncValue<MixData>>((ref) => MixNotifier(ref));

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

Box get _box => Hive.box('app');

class Settings {
  const Settings({this.eco = true, this.limitMb = 200});
  final bool eco;
  final int limitMb;
  Settings copyWith({bool? eco, int? limitMb}) =>
      Settings(eco: eco ?? this.eco, limitMb: limitMb ?? this.limitMb);
}

class SettingsNotifier extends StateNotifier<Settings> {
  SettingsNotifier()
      : super(Settings(
          eco: _box.get('eco', defaultValue: true),
          limitMb: _box.get('limitMb', defaultValue: 200),
        ));

  void setEco(bool v) {
    _box.put('eco', v);
    state = state.copyWith(eco: v);
  }

  void setLimit(int mb) {
    _box.put('limitMb', mb);
    state = state.copyWith(limitMb: mb);
  }
}

final settingsProvider =
    StateNotifierProvider<SettingsNotifier, Settings>((_) => SettingsNotifier());

// Data consommée depuis le début de la semaine (en octets)
class UsageNotifier extends StateNotifier<int> {
  UsageNotifier() : super(0) {
    if (_box.get('usageWeek') != _week) {
      _box.put('usageWeek', _week);
      _box.put('usageBytes', 0);
    }
    state = _box.get('usageBytes', defaultValue: 0);
  }

  static int get _week =>
      DateTime.now().millisecondsSinceEpoch ~/ (7 * 24 * 3600 * 1000);

  void add(int bytes) {
    state += bytes;
    _box.put('usageBytes', state);
  }

  void reset() {
    state = 0;
    _box.put('usageBytes', 0);
  }
}

final usageProvider =
    StateNotifierProvider<UsageNotifier, int>((_) => UsageNotifier());

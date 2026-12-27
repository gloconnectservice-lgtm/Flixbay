import 'dart:math';
import 'package:android_id/android_id.dart';
import 'package:hive_flutter/hive_flutter.dart';

/// Identifiant du téléphone (ANDROID_ID) : il reste le même après une réinstallation
/// et ne dépend ni de l'adresse IP ni d'un VPN. Android interdit de lire le numéro de série.
Future<void> initDeviceId() async {
  String? id;
  try {
    id = await const AndroidId().getId();
  } catch (_) {}
  if (id != null && id.length >= 8) await Hive.box('app').put('deviceId', id);
}

/// Envoyé au serveur (en-tête X-Device-Id) ; identifiant aléatoire si Android n'en donne pas.
String appDeviceId() {
  final box = Hive.box('app');
  final saved = box.get('deviceId');
  if (saved is String && saved.length >= 8) return saved;
  final r = Random.secure();
  final id = List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
  box.put('deviceId', id);
  return id;
}

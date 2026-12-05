import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../core/config.dart';

class Session {
  const Session(this.token, this.email, this.role);
  final String token, email, role;
  bool get isAdmin => role == 'admin';
}

/// Connexion de l'utilisateur. Le rôle (utilisateur / admin) vient du serveur
/// et c'est le serveur qui contrôle l'accès : l'app ne fait que l'afficher.
class SessionNotifier extends StateNotifier<Session?> {
  SessionNotifier() : super(_load());

  final Dio _dio = Dio(BaseOptions(
    baseUrl: apiBaseUrl,
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 30),
    validateStatus: (s) => s != null && s < 500,
  ));

  static Session? _load() {
    final raw = Hive.box('app').get('session');
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return Session(m['token'], m['email'], m['role']);
    } catch (_) {
      return null;
    }
  }

  void _store(Session s) {
    Hive.box('app').put(
        'session', jsonEncode({'token': s.token, 'email': s.email, 'role': s.role}));
    state = s;
  }

  Options get _auth =>
      Options(headers: {'Authorization': 'Bearer ${state?.token ?? ''}'});

  /// Renvoie null si tout va bien, sinon le message d'erreur à afficher.
  Future<String?> _authenticate(String path, String email, String password) async {
    try {
      final r = await _dio.post(path, data: {'email': email, 'password': password});
      final d = r.data;
      if (r.statusCode == 200 && d is Map) {
        final u = d['user'] as Map;
        _store(Session(d['token'] as String, u['email'] as String, u['role'] as String));
        return null;
      }
      if (d is Map && d['error'] is String) return d['error'] as String;
      return 'Échec de la connexion.';
    } catch (_) {
      return 'Connexion impossible. Vérifiez votre réseau.';
    }
  }

  Future<String?> login(String email, String password) =>
      _authenticate('/api/auth/login', email, password);

  Future<String?> register(String email, String password) =>
      _authenticate('/api/auth/register', email, password);

  void logout() {
    Hive.box('app').delete('session');
    state = null;
  }

  /// Favoris enregistrés sur le serveur (null en cas d'échec).
  Future<List<dynamic>?> fetchFavorites() async {
    if (state == null) return null;
    try {
      final r = await _dio.get('/api/me/favorites', options: _auth);
      if (r.statusCode == 401) {
        logout();
        return null;
      }
      final d = r.data;
      if (r.statusCode == 200 && d is Map && d['items'] is List) {
        return d['items'] as List;
      }
    } catch (_) {}
    return null;
  }

  Future<void> pushFavorites(List<Map<String, dynamic>> items) async {
    if (state == null) return;
    try {
      await _dio.put('/api/me/favorites', data: {'items': items}, options: _auth);
    } catch (_) {}
  }

  /// Vrai seulement si le serveur confirme que ce compte est administrateur.
  Future<bool> adminPing() async {
    try {
      final r = await _dio.get('/api/admin/ping', options: _auth);
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
}

final sessionProvider =
    StateNotifierProvider<SessionNotifier, Session?>((_) => SessionNotifier());

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/session.dart';
import 'config.dart';

class AdminError implements Exception {
  AdminError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Appels réservés à l'administrateur. Le serveur vérifie le rôle à chaque appel.
class AdminApi {
  AdminApi(this._token)
      : _dio = Dio(BaseOptions(
          baseUrl: apiBaseUrl,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 40),
          validateStatus: (s) => s != null && s < 500,
        ));

  final String _token;
  final Dio _dio;

  Options get _o => Options(headers: {'Authorization': 'Bearer $_token'});

  dynamic _ok(Response r) {
    final d = r.data;
    if ((r.statusCode ?? 500) >= 400) {
      throw AdminError(d is Map && d['error'] is String
          ? d['error'] as String
          : 'Erreur ${r.statusCode}');
    }
    return d;
  }

  List<Map<String, dynamic>> _list(dynamic raw) =>
      (raw as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<List<Map<String, dynamic>>> types() async {
    final d = _ok(await _dio.get('/api/admin/source-types', options: _o));
    return _list(d['types']);
  }

  Future<List<Map<String, dynamic>>> sources() async {
    final d = _ok(await _dio.get('/api/admin/sources', options: _o));
    return _list(d['sources']);
  }

  /// Comptes qui semblent partagés : trop d'adresses IP, ou un appareil en trop refusé.
  Future<List<Map<String, dynamic>>> suspects() async {
    final d = _ok(await _dio.get('/api/admin/users/suspects', options: _o));
    return _list(d['suspects']);
  }

  /// Remet à zéro les appareils et l'alerte d'un compte.
  Future<void> resetDevices(String email) async {
    _ok(await _dio.post('/api/admin/users/devices/reset', data: {'email': email}, options: _o));
  }

  /// Accorde, prolonge ou retire (plan « free ») l'abonnement d'un compte.
  Future<void> grantPlan(String email, String plan, int days) async {
    _ok(await _dio.post('/api/admin/users/plan', data: {'email': email, 'plan': plan, 'days': days}, options: _o));
  }

  /// Trafic réseau de l'analyse des chaînes (YouTube, TV, radios) ce mois-ci.
  Future<Map<String, dynamic>> traffic() async {
    final d = _ok(await _dio.get('/api/admin/traffic', options: _o));
    return Map<String, dynamic>.from(d as Map);
  }

  Future<void> create(Map<String, dynamic> body) async {
    _ok(await _dio.post('/api/admin/sources', data: body, options: _o));
  }

  Future<void> update(String id, Map<String, dynamic> body) async {
    _ok(await _dio.patch('/api/admin/sources/$id', data: body, options: _o));
  }

  Future<void> remove(String id) async {
    _ok(await _dio.delete('/api/admin/sources/$id', options: _o));
  }

  /// Réglages du moteur MovieBox (stockés sur le serveur).
  Future<Map<String, dynamic>> engineConfig() async {
    final d = _ok(await _dio.get('/api/admin/engine', options: _o));
    return Map<String, dynamic>.from(d['config'] as Map);
  }

  Future<Map<String, dynamic>> saveEngineConfig(Map<String, dynamic> body) async {
    final d = _ok(await _dio.put('/api/admin/engine', data: body, options: _o));
    return Map<String, dynamic>.from(d['config'] as Map);
  }

  /// Détection automatique : essaie l'authentification, lit la réponse et propose le schéma.
  Future<Map<String, dynamic>> probe(Map<String, dynamic> body) async {
    final d = _ok(await _dio.post('/api/admin/sources/probe', data: body, options: _o));
    return Map<String, dynamic>.from(d as Map);
  }

  Future<Map<String, dynamic>> test(String id) async {
    final d = _ok(await _dio.post('/api/admin/sources/$id/test', options: _o));
    return Map<String, dynamic>.from(d['lastTest'] as Map);
  }
}

final adminApiProvider = Provider<AdminApi?>((ref) {
  final s = ref.watch(sessionProvider);
  return s == null ? null : AdminApi(s.token);
});

import 'device_id.dart';
import 'dart:convert';
import 'package:dio/dio.dart';
import '../models/mix.dart';
import '../models/title.dart';
import 'config.dart';

class ApiClient {
  ApiClient(this.eco, this.onBytes, {this.tokenOf, this.previewFree})
      : _dio = Dio(BaseOptions(
          baseUrl: apiBaseUrl,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 45),
          responseType: ResponseType.plain,
        ));

  final bool eco;
  final void Function(int bytes) onBytes; // compteur de data
  final Dio _dio;

  /// Jeton de connexion : le serveur en déduit l'abonnement du compte.
  final String? Function()? tokenOf;

  /// Aperçu administrateur « comme un utilisateur gratuit » (le serveur ne l'accepte que pour l'admin).
  final bool Function()? previewFree;

  Map<String, String> _headers() {
    final t = tokenOf?.call();
    String? device;
    try {
      device = appDeviceId();
    } catch (_) {}
    return {
      if (t != null && t.isNotEmpty) 'Authorization': 'Bearer $t',
      if (device != null) 'X-Device-Id': device,
      if (previewFree?.call() == true) 'X-Preview-Plan': 'free',
    };
  }

  Future<dynamic> _get(String path, [Map<String, dynamic>? q]) async {
    final res = await _dio.get<String>(path,
        queryParameters: {...?q, if (eco) 'eco': '1'},
        options: Options(headers: _headers()));
    final len = int.tryParse(res.headers.value('content-length') ?? '') ??
        (res.data?.length ?? 0);
    onBytes(len);
    return jsonDecode(res.data!);
  }

  Future<HomeData> home() async => HomeData.fromJson(await _get('/api/home'));

  Future<List<TitleItem>> search(String q) async {
    final j = await _get('/api/search', {'q': q});
    return (j['results'] as List).map((e) => TitleItem.fromJson(e)).toList();
  }

  /// Films gratuits et légaux (domaine public / licences libres).
  Future<List<TitleItem>> free(String q) async {
    final j = await _get('/api/free', {'q': q});
    return (j['results'] as List).map((e) => TitleItem.fromJson(e)).toList();
  }

  Future<TitleDetail> detail(String id) async =>
      TitleDetail.fromJson(await _get('/api/title/$id'));

  /// Fil d'accueil. force = true : le serveur recharge ses données (tirer pour actualiser).
  Future<FeedData> feed({bool force = false}) async =>
      FeedData.fromJson(await _get('/api/feed', {if (force) 'refresh': '1'}));

  /// Accueil « mélange » : bandeau, YouTube, musique, radios, TV.
  Future<MixData> homeMix({bool force = false}) async =>
      MixData.fromJson(await _get('/api/home/mix', {if (force) 'refresh': '1'}));

  /// Sélections de l'onglet « Gratuits » (films libres de droits).
  Future<List<FeedSection>> freeHome() async {
    final j = await _get('/api/free/home');
    return (j['sections'] as List).map((e) => FeedSection.fromJson(e)).toList();
  }

  /// Recherche unifiée : catalogue + toutes les sources légales activées.
  /// Parcourt un type de contenu (radio, tv, podcast, comic, webtoon) sans mot-clé.
  Future<List<Map<String, dynamic>>> tvGroups() async {
    final j = await _get('/api/tv/groups', {});
    return (j['groups'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<List<SearchHit>> tvChannels(String id) async {
    final j = await _get('/api/tv/group/$id', {});
    return (j['hits'] as List).map((e) => SearchHit.fromJson(e)).toList();
  }

  Future<List<SearchHit>> browse(String kind, [String q = '']) async {
    final j = await _get('/api/browse', {'kind': kind, if (q.isNotEmpty) 'q': q});
    return (j['hits'] as List).map((e) => SearchHit.fromJson(e)).toList();
  }

  /// Abonnement enregistré sur le serveur pour le compte connecté (null : hors ligne ou non connecté).
  Future<Map<String, dynamic>?> mySubscription() async {
    try {
      final j = await _get('/api/me/subscription');
      return Map<String, dynamic>.from(j as Map);
    } catch (_) {
      return null;
    }
  }

  /// Demande au serveur d'enregistrer l'abonnement payé. Renvoie les données, ou le message d'erreur.
  Future<({Map<String, dynamic>? data, String? error})> activateSubscription(String plan, String? transactionId) async {
    try {
      final res = await _dio.post<String>('/api/me/subscription/activate',
          data: jsonEncode({'plan': plan, 'transactionId': transactionId}),
          options: Options(headers: _headers(), contentType: 'application/json'));
      return (data: Map<String, dynamic>.from(jsonDecode(res.data!) as Map), error: null);
    } on DioException catch (e) {
      var msg = 'Connexion impossible. Réessayez.';
      try {
        final j = jsonDecode(e.response?.data as String) as Map;
        msg = '${j['error'] ?? msg}';
      } catch (_) {}
      return (data: null, error: msg);
    }
  }

  /// « Utiliser cet appareil » : ne garde que cet appareil sur le compte. Renvoie un message d'erreur, ou null si c'est fait.
  Future<String?> resetDevices() async {
    try {
      await _dio.post<String>('/api/me/devices/reset', options: Options(headers: _headers()));
      return null;
    } on DioException catch (e) {
      try {
        final j = jsonDecode(e.response?.data as String) as Map;
        return '${j['error'] ?? 'Action impossible.'}';
      } catch (_) {
        return 'Connexion impossible. Réessayez.';
      }
    }
  }

  Future<List<SearchHit>> searchAll(String q) async {
    final j = await _get('/api/search/all', {'q': q});
    return (j['hits'] as List).map((e) => SearchHit.fromJson(e)).toList();
  }
}

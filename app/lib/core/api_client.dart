import 'dart:convert';
import 'package:dio/dio.dart';
import '../models/mix.dart';
import '../models/title.dart';
import 'config.dart';

class ApiClient {
  ApiClient(this.eco, this.onBytes)
      : _dio = Dio(BaseOptions(
          baseUrl: apiBaseUrl,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 45),
          responseType: ResponseType.plain,
        ));

  final bool eco;
  final void Function(int bytes) onBytes; // compteur de data
  final Dio _dio;

  Future<dynamic> _get(String path, [Map<String, dynamic>? q]) async {
    final res = await _dio.get<String>(path,
        queryParameters: {...?q, if (eco) 'eco': '1'});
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
  Future<List<SearchHit>> browse(String kind, [String q = '']) async {
    final j = await _get('/api/browse', {'kind': kind, if (q.isNotEmpty) 'q': q});
    return (j['hits'] as List).map((e) => SearchHit.fromJson(e)).toList();
  }

  Future<List<SearchHit>> searchAll(String q) async {
    final j = await _get('/api/search/all', {'q': q});
    return (j['hits'] as List).map((e) => SearchHit.fromJson(e)).toList();
  }
}

import 'dart:convert';
import 'package:dio/dio.dart';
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
}

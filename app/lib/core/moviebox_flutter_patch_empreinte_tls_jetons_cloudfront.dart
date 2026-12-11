import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

const String kModernUserAgent =
    'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) '
    'Chrome/120.0.0.0 Mobile Safari/537.36 MovieBoxNative/2.5.0';

const String kWebUserAgent =
    'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) '
    'Chrome/120.0.0.0 Mobile Safari/537.36';

const List<String> kWebDomains = <String>[
  'https://moviebox.ng',
  'https://moviebox.com',
  'https://www.moviebox.pro',
];

const String kNativeApiBase = 'https://api.moviebox.native/v2';

const Duration kMinTimeout = Duration(seconds: 12);
const Duration kMaxTimeout = Duration(seconds: 25);

const String kBannedHash = 'b164fbfb4347792950bdfbfb563d39d9';

const List<int> kQualityLadder = <int>[
  2160, 1440, 1080, 720, 480, 360, 240,
];

class MovieBoxFlow {
  final String url;
  final String? quality;
  final int qualityValue;
  final Map<String, String>? signCookie;

  const MovieBoxFlow({
    required this.url,
    required this.qualityValue,
    this.quality,
    this.signCookie,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'url': url,
        'quality': quality,
        'quality_value': qualityValue,
        if (signCookie != null) 'sign_cookie': signCookie,
      };
}

class MovieBoxTlsSession {
  HttpClient? _fallback;

  Future<HttpClientResponse> Function(HttpClientRequest request)?
      impersonation;

  bool get isImpersonating => impersonation != null;

  Map<String, String> defaultHeaders({required bool web}) {
    return <String, String>{
      'user-agent': web ? kWebUserAgent : kModernUserAgent,
      'accept': '*/*',
      'accept-language': 'en-US,en;q=0.9',
      if (web) 'sec-ch-ua': '"Not_A Brand";v="8", "Chromium";v="120"',
      if (web) 'sec-ch-ua-platform': '"Android"',
    };
  }

  Future<HttpClientResponse> get(
    Uri uri, {
    Map<String, String>? headers,
    bool web = false,
    Duration timeout = kMaxTimeout,
  }) async {
    final client = _fallback ??= HttpClient()
      ..connectionTimeout = timeout
      ..autoUncompress = true;
    final request = await client.getUrl(uri)
      ..headers.set('user-agent', web ? kWebUserAgent : kModernUserAgent)
      ..followRedirects = true;
    headers?.forEach(request.headers.set);
    final adapter = impersonation;
    if (adapter != null) {
      return adapter(request);
    }
    return request.close().timeout(timeout);
  }

  Future<HttpClientResponse> post(
    Uri uri, {
    Map<String, String>? headers,
    Object? body,
    bool web = false,
    Duration timeout = kMaxTimeout,
  }) async {
    final client = _fallback ??= HttpClient()
      ..connectionTimeout = timeout
      ..autoUncompress = true;
    final request = await client.postUrl(uri)
      ..headers.set('user-agent', web ? kWebUserAgent : kModernUserAgent);
    headers?.forEach(request.headers.set);
    if (body != null) {
      request.add(utf8.encode(jsonEncode(body)));
    }
    final adapter = impersonation;
    if (adapter != null) return adapter(request);
    return request.close().timeout(timeout);
  }

  void close() {
    _fallback?.close(force: true);
    _fallback = null;
  }
}

class MovieBoxEngine {
  MovieBoxEngine._();
  static final MovieBoxEngine instance = MovieBoxEngine._();

  final MovieBoxTlsSession session = MovieBoxTlsSession();

  final Set<String> _seenUrls = <String>{};

  Future<HttpClientResponse> get(
    Uri uri, {
    Map<String, String>? headers,
    bool web = false,
  }) =>
      session.get(uri, headers: headers, web: web);

  Future<HttpClientResponse> post(
    Uri uri, {
    Map<String, String>? headers,
    Object? body,
    bool web = false,
  }) =>
      session.post(uri, headers: headers, body: body, web: web);

  Map<String, String> buildAuthHeaders({
    required String secretKey,
    Map<String, String> extraHeaders = const <String, String>{},
  }) =>
      build_auth_headers(secretKey: secretKey, extraHeaders: extraHeaders);

  String? extract_policy_resource(Map<String, String> signCookie) =>
      extractPolicyResource(signCookie);

  Future<List<MovieBoxFlow>> getFlows({
    required String contentId,
    required String secretKey,
  }) async {
    final headers = buildAuthHeaders(secretKey: secretKey);
    final response = await session.get(
      Uri.parse('$kNativeApiBase/content/$contentId/streams'),
      headers: headers,
    );
    if (response.statusCode != 200) {
      throw HttpException('Native CDN a renvoyé ${response.statusCode}');
    }
    final body =
         jsonDecode(await utf8.decodeStream(response)) as Map<String, dynamic>;
    final rawFlows = (body['streams'] as List<dynamic>? ?? <dynamic>[])
        .cast<Map<String, dynamic>>();

    final flows = <MovieBoxFlow>[];
    for (final raw in rawFlows) {
      final url = raw['url'] as String?;
      final signCookie = (raw['signCookie'] as Map<String, dynamic>? ?? const {})
          .map((k, v) => MapEntry(k, v.toString()));

      final extractedMpd = extractPolicyResource(signCookie);
      final finalUrl = extractedMpd ?? url;
      if (finalUrl == null || finalUrl.isEmpty) continue;

      if (finalUrl.contains(kBannedHash)) continue;

      if (!_seenUrls.add(finalUrl)) continue;

      flows.add(MovieBoxFlow(
        url: finalUrl,
        quality: raw['resolution'] as String?,
        qualityValue: quality_value(raw['resolution'] as String?),
        signCookie: signCookie.isEmpty ? null : signCookie,
      ));
    }

    flows.sort((a, b) => b.qualityValue.compareTo(a.qualityValue));
    return flows;
  }

  Future<String?> fetchWebHtml(String path) async {
    for (final domain in kWebDomains) {
      try {
        final response = await session.get(
          Uri.parse('$domain$path'),
          web: true,
          timeout: kMinTimeout,
        );
        if (response.statusCode == 200) {
          return utf8.decodeStream(response);
        }
      } catch (_) {
        continue;
      }
    }
    return null;
  }
}

String? _b64decode(String value) {
  var normalized = value.trim().replaceAll('\n', '');
  normalized = normalized.replaceAll('-', '+').replaceAll('_', '=');
  final urlSafe = value.trim().replaceAll('+', '-').replaceAll('/', '_');
  for (final candidate in <String>[normalized, urlSafe]) {
    var padded = candidate;
    final mod = padded.length % 4;
    if (mod > 0) {
      padded += '=' * (4 - mod);
    }
    try {
      return utf8.decode(base64.decode(padded));
    } on FormatException {
      continue;
    }
  }
  return null;
}

String? extractPolicyResource(Map<String, String> signCookie) {
  for (final entry in signCookie.entries) {
    final value = entry.value;
    if (value.startsWith('urlprefix=')) {
      final decoded = _b64decode(value.substring('urlprefix='.length));
      if (decoded != null && decoded.isNotEmpty) {
        final prefix = decoded.endsWith('/')
            ? decoded.substring(0, decoded.length - 1)
            : decoded;
        return '$prefix/index.mpd';
      }
    }
    if (entry.key == 'Edge-Cache-Cookie') {
      final decoded = _b64decode(value);
      if (decoded != null && decoded.isNotEmpty) {
        final prefix = decoded.endsWith('/')
            ? decoded.substring(0, decoded.length - 1)
            : decoded;
        return '$prefix/index.mpd';
      }
    }
  }

  final policyValue = signCookie['CloudFront-Policy'] ??
      signCookie['CloudFront-Policy'.toLowerCase()] ??
      (signCookie.containsKey('policy') ? signCookie['policy'] : null);
  if (policyValue == null) return null;

  final decoded = _b64decode(policyValue);
  if (decoded == null) return null;

  try {
    final policy = jsonDecode(decoded);
    final statements = policy['Statement'];
    if (statements is List && statements.isNotEmpty) {
      final resource = statements.first['Resource'];
      if (resource is String && resource.isNotEmpty) {
        var cleaned = resource.replaceAll('*', '');
        while (cleaned.endsWith('/')) {
          cleaned = cleaned.substring(0, cleaned.length - 1);
        }
        if (cleaned.isNotEmpty) return '$cleaned/index.mpd';
      }
    }
  } on FormatException {
    return null;
  }
  return null;
}

String build_canonical_string({
  required String timestamp,
  required String method,
  required String path,
  String body = '',
}) =>
    '$timestamp|2|$method|$path|$body';

Map<String, String> build_auth_headers({
  required String secretKey,
  String method = 'GET',
  String path = '/',
  String body = '',
  Map<String, String> extraHeaders = const <String, String>{},
}) {
  final timestamp = (DateTime.now().millisecondsSinceEpoch ~/ 1000).toString();
  final reversed = String.fromCharCodes(timestamp.codeUnits.reversed);
  final clientToken = md5.convert(utf8.encode(reversed)).toString();

  final canonical = build_canonical_string(
      timestamp: timestamp, method: method, path: path, body: body);
  final hmacKey = utf8.encode(secretKey);
  final signature =
      base64.encode(Hmac(md5, hmacKey).convert(utf8.encode(canonical)).bytes);

  return <String, String>{
    'x-client-token': '$timestamp$clientToken',
    'x-tr-signature': '$timestamp|2|$signature',
    'user-agent': kModernUserAgent,
    ...extraHeaders,
  };
}

int quality_value(String? resolutions) {
  if (resolutions == null) return 0;
  for (final q in kQualityLadder) {
    if (resolutions.contains(q.toString())) return q;
  }
  return 0;
}

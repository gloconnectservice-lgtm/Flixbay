import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';

const String kModernUserAgent =
    'com.community.mbox.in/50020130 (Linux; U; Android 14; en_IN; Pixel 8; '
    'Build/UD1A.230803.041; Cronet/145.0.7582.0)';

const String kWebUserAgent =
    'Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/154.0.0.0 Mobile Safari/537.36';

const String kApiBase = 'https://h5-api.aoneroom.com/wefeed-h5api-bff';

const String kNativeApiBase = 'https://api3.aoneroom.com';

const String kBootstrapUrl =
    'https://apig.inmoviebox.com/wefeed-mobile-bff/tab/ranking-list'
    '?tabId=0&categoryType=4516404531735022304&page=1&perPage=1';

const List<String> kWebDomains = <String>[
  'https://123moviesfree.club',
  'https://movie-box.co',
  'https://movieboxonline.net',
  'https://sflix.film',
  'https://h5-api.aoneroom.com',
  'https://netnaija.film',
  'https://movieboxhd.net',
];

const String kSecretKeyDefaultB64 =
    'NzZpUmwwN3MweFNOOWpxbUVXQXQ3OUVCSlp1bElRSXNWNjRGWnIyTw==';

const String kSecretKeyAltB64 =
    'WHFuMm5uTzQxL0w5Mm8xaXVYaFNMSFRiWHZZNFo1Wlo2Mm04bVNMQQ==';

const List<String> kAdminEngineRoutes = <String>[
  'https://api3.aoneroom.com/',
  'https://h5-api.aoneroom.com/wefeed-h5api-bff',
  'https://123moviesfree.club',
  'https://movie-box.co',
  'https://movieboxonline.net',
  'https://sflix.film',
  'https://netnaija.film',
  'https://movieboxhd.net',
];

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

Uint8List getSecretBytes({bool useAltKey = false}) {
  final outer = useAltKey ? kSecretKeyAltB64 : kSecretKeyDefaultB64;
  final inner = utf8.decode(base64.decode(outer));
  return base64.decode(inner);
}

String md5Hex(List<int> data) => md5.convert(data).toString();

String generateXClientToken(int timestampMs) {
  final tsStr = timestampMs.toString();
  final reversed = tsStr.split('').reversed.join();
  return '$tsStr,${md5Hex(utf8.encode(reversed))}';
}

String generateClientInfo(String deviceId) {
  final info = <String, dynamic>{
    'package_name': 'com.community.mbox.in',
    'version_name': '4.0.03.0920.03',
    'version_code': 50020130,
    'os': 'android',
    'os_version': '14',
    'device_id': deviceId,
    'install_store': 'official',
    'gaid': '1b2212c1-dadf-43c3-a0c8-bd6ce48ae22d',
    'brand': 'Google',
    'model': 'Pixel 8',
    'system_language': 'en',
    'net': 'NETWORK_WIFI',
    'region': 'IN',
    'timezone': 'Asia/Calcutta',
    'sp_code': '',
  };
  return jsonEncode(info);
}

String buildCanonicalString({
  required String method,
  required String accept,
  required String contentType,
  required String url,
  String? body,
  required int timestampMs,
}) {
  final uri = Uri.parse(url);
  final path = uri.path.isEmpty ? '/' : uri.path;
  String canonicalUrl = path;
  if (uri.query.isNotEmpty) {
    final pairs = <List<String>>[];
    for (final segment in uri.query.split('&')) {
      if (segment.isEmpty) continue;
      final idx = segment.indexOf('=');
      if (idx == -1) {
        pairs.add(<String>[segment, '']);
      } else {
        pairs.add(<String>[segment.substring(0, idx), segment.substring(idx + 1)]);
      }
    }
    pairs.sort((a, b) => a[0].compareTo(b[0]));
    final canonicalQuery = pairs.map((p) => '${p[0]}=${p[1]}').join('&');
    canonicalUrl = '$path?$canonicalQuery';
  }

  String bodyLength = '';
  String bodyHash = '';
  if (body != null && body.isNotEmpty) {
    final bodyBytes = utf8.encode(body);
    bodyLength = bodyBytes.length.toString();
    bodyHash = md5Hex(bodyBytes.length > 102400
        ? bodyBytes.sublist(0, 102400)
        : bodyBytes);
  }

  return [
    method.toUpperCase(),
    accept,
    contentType,
    bodyLength,
    timestampMs.toString(),
    bodyHash,
    canonicalUrl,
  ].join('\n');
}

String generateXTrSignature({
  required String method,
  required String accept,
  required String contentType,
  required String url,
  String? body,
  required int timestampMs,
  bool useAltKey = false,
}) {
  final canonical = buildCanonicalString(
    method: method,
    accept: accept,
    contentType: contentType,
    url: url,
    body: body,
    timestampMs: timestampMs,
  );
  final digest = Hmac(md5, getSecretBytes(useAltKey: useAltKey))
      .convert(utf8.encode(canonical))
      .bytes;
  final sigB64 = base64.encode(digest);
  return '$timestampMs|2|$sigB64';
}

Map<String, String> build_auth_headers({
  required String method,
  required String url,
  String? body,
  String? token,
  String? deviceId,
  bool useAltKey = false,
  String contentType = 'application/json',
  String accept = 'application/json',
}) {
  final ts = DateTime.now().millisecondsSinceEpoch;
  final devId = deviceId ?? generate_device_id();
  final headers = <String, String>{
    'user-agent': kModernUserAgent,
    'accept': accept,
    'content-type': contentType,
    'connection': 'keep-alive',
    'x-client-token': generateXClientToken(ts),
    'x-tr-signature': generateXTrSignature(
      method: method,
      accept: accept,
      contentType: contentType,
      url: url,
      body: body,
      timestampMs: ts,
      useAltKey: useAltKey,
    ),
    'x-client-info': generateClientInfo(devId),
    'x-client-status': '0',
  };
  if (token != null && token.isNotEmpty) {
    headers['authorization'] = 'Bearer $token';
  }
  return headers;
}

String generate_device_id() {
  final rnd = <int>[];
  for (var i = 0; i < 16; i++) {
    rnd.add(DateTime.now().microsecondsSinceEpoch >> (i * 3) & 0xff);
  }
  return rnd.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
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
      if (web) 'sec-ch-ua': '"Not_A Brand";v="8", "Chromium";v="154"',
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

bool _uriAllowed(Uri uri) =>
    kAdminEngineRoutes.any((route) => uri.toString().startsWith(route));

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

  Future<HttpClientResponse> route(
    Uri uri, {
    Map<String, String>? headers,
    Object? body,
    bool web = false,
    String? token,
    bool useAltKey = false,
  }) {
    if (!_uriAllowed(uri)) {
      throw HttpException('Route non autorisée par la config admin : $uri');
    }
    final method = body == null ? 'GET' : 'POST';
    final signedHeaders = build_auth_headers(
      method: method,
      url: uri.toString(),
      body: body == null ? null : jsonEncode(body),
      token: token,
      useAltKey: useAltKey,
    );
    final merged = <String, String>{...signedHeaders, ...?headers};
    return body == null
        ? get(uri, headers: merged, web: web)
        : post(uri, headers: merged, body: body, web: web);
  }

  Future<List<MovieBoxFlow>> getFlows({
    required String contentId,
    String? token,
    bool useAltKey = false,
  }) async {
    final url = '$kNativeApiBase/content/$contentId/streams';
    final headers = build_auth_headers(
      method: 'GET',
      url: url,
      token: token,
      useAltKey: useAltKey,
    );
    final response = await session.get(
      Uri.parse(url),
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
      final rawCookie = raw['signCookie'];
      final signCookieStr = rawCookie is String
          ? rawCookie
          : rawCookie is Map
              ? rawCookie.entries
                  .map((e) => '${e.key}=${e.value}')
                  .join('; ')
              : null;

      final extractedMpd = extract_policy_resource(signCookieStr);
      final finalUrl = extractedMpd ?? url;
      if (finalUrl == null || finalUrl.isEmpty) continue;

      if (finalUrl.contains(kBannedHash)) continue;

      if (!_seenUrls.add(finalUrl)) continue;

      flows.add(MovieBoxFlow(
        url: finalUrl,
        quality: raw['resolution'] as String?,
        qualityValue: quality_value(raw['resolution'] as String?),
        signCookie: signCookieStr == null ? null : <String, String>{'cookie': signCookieStr},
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
          return await utf8.decodeStream(response);
        }
      } catch (_) {
        continue;
      }
    }
    return null;
  }
}

Uint8List? _b64decodeBytes(String value) {
  var normalized = value.trim().replaceAll('\n', '');
  normalized = normalized.replaceAll('-', '+').replaceAll('_', '/');
  final padded = normalized +
      '=' * (-normalized.length % 4);
  try {
    return base64.decode(padded);
  } on FormatException {
    return null;
  }
}

String? _b64decode(String value) {
  final bytes = _b64decodeBytes(value);
  if (bytes == null) return null;
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return null;
  }
}

String? extract_policy_resource(String? signCookie) {
  if (signCookie == null || signCookie.isEmpty) return null;

  final mEdge =
      RegExp(r'Edge-Cache-Cookie=urlprefix=([^:;\s]+)').firstMatch(signCookie);
  if (mEdge != null) {
    final decoded = _b64decode(mEdge.group(1)!);
    if (decoded != null && decoded.isNotEmpty) {
      final prefix = decoded.endsWith('/')
          ? decoded.substring(0, decoded.length - 1)
          : decoded;
      return '$prefix/index.mpd';
    }
  }

  final mCf = RegExp(r'CloudFront-Policy=([^;]+)').firstMatch(signCookie);
  if (mCf != null) {
    final decoded = _b64decode(mCf.group(1)!);
    if (decoded != null) {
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
    }
  }
  return null;
}

int quality_value(String? resolutions) {
  if (resolutions == null) return 0;
  for (final q in kQualityLadder) {
    if (resolutions.contains(q.toString())) return q;
  }
  return 0;
}

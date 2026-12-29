import 'dart:collection';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import '../core/ad_filter.dart';
import '../core/config.dart';
import '../core/downloads.dart';
import '../core/theme.dart';
import '../providers/session.dart';

/// Navigateur : le site principal remplit l'écran, les autres sont des icônes à droite.
class BrowserScreen extends ConsumerStatefulWidget {
  const BrowserScreen({super.key});

  @override
  ConsumerState<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends ConsumerState<BrowserScreen> {
  List _links = [];
  bool _loading = true;
  bool _open = true;
  int _current = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await Dio(BaseOptions(baseUrl: apiBaseUrl)).get('/api/browser');
      _links = res.data['links'] as List;
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Widget _icon(int i) => GestureDetector(
        onTap: () => setState(() => _current = i),
        child: Container(
          width: 42,
          height: 42,
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: i == _current ? kRed : Colors.transparent, width: 3),
          ),
          child: Image.network(_links[i]['logo'] ?? '',
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const Icon(Icons.public, size: 24, color: kRed)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_loading || _links.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Navigateur')),
        body: Center(
          child: _loading
              ? const CircularProgressIndicator(color: kRed)
              : const Text('Aucun site pour le moment.'),
        ),
      );
    }
    final site = _links[_current];
    return Scaffold(
      body: SafeArea(
        child: Stack(children: [
          Positioned.fill(
            child: _SitePage('${site['name']}', '${site['url']}', key: ValueKey(site['id'])),
          ),
          Positioned(
            right: 6,
            top: 70,
            bottom: 70,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton.filled(
                style: IconButton.styleFrom(backgroundColor: Colors.black87),
                icon: Icon(_open ? Icons.chevron_right : Icons.apps, color: Colors.white),
                onPressed: () => setState(() => _open = !_open),
              ),
              if (_open)
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(children: [
                      for (var i = 0; i < _links.length; i++) _icon(i),
                    ]),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _SitePage extends ConsumerStatefulWidget {
  const _SitePage(this.name, this.url, {super.key});
  final String name;
  final String url;

  @override
  ConsumerState<_SitePage> createState() => _SitePageState();
}

class _SitePageState extends ConsumerState<_SitePage> {
  static final _file = RegExp(r'\.(mp4|mkv|mov|webm|3gp|mp3|m4a|aac|ogg|wav|jpg|jpeg|png|pdf|zip|apk)$',
      caseSensitive: false);

  // Domaine du site ajouté ; une fois la page chargée, on y reste (pas de redirection publicitaire)
  late final String _root = siteRoot(Uri.tryParse(widget.url)?.host ?? '');
  bool _ready = false;

  bool _download(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || !_file.hasMatch(uri.path)) return false;
    _save(url, uri.pathSegments.last);
    return true;
  }

  Future<void> _save(String url, String? suggested) async {
    if (!url.startsWith('https://')) return;
    final raw = suggested ?? Uri.parse(url).pathSegments.last;
    final ext = RegExp(r'\.\w{2,4}$').firstMatch(raw)?.group(0) ?? '.mp4';
    // Nom lisible : le titre de la page, sinon le nom proposé par le site
    var title = (await _c?.getTitle() ?? '').replaceAll(RegExp(r'[\\/:*?"<>|\n\r]'), ' ').trim();
    if (title.isEmpty) title = raw.replaceAll(RegExp(r'\.\w{2,4}$'), '');
    if (title.length > 70) title = title.substring(0, 70).trim();
    // Certains sites refusent le fichier sans les cookies et l'adresse de la page
    final page = (await _c?.getUrl())?.toString();
    final cookies = await CookieManager.instance().getCookies(url: WebUri(url));
    downloadHeaders[url] = {
      'User-Agent': _ua,
      if (page != null) 'Referer': page,
      if (cookies.isNotEmpty) 'Cookie': cookies.map((c) => '${c.name}=${c.value}').join('; '),
    };
    final stamp = DateTime.now().millisecondsSinceEpoch;
    ref.read(downloadsProvider.notifier).start(DownloadItem(
        id: 'web_$stamp', title: '$title$ext', url: url, fileName: '$title ($stamp)$ext'));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Ajouté aux téléchargements')));
  }

  // Identité d'un navigateur Chrome classique : beaucoup de sites affichent une page blanche aux « WebView »
  static const _ua =
      'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

  InAppWebViewController? _c;
  double _progress = 0;
  bool _failed = false;

  /// Quatre secondes après le chargement : si la page ne contient rien, on le dit et on propose une solution.
  Future<void> _checkBlank(InAppWebViewController c) async {
    await Future.delayed(const Duration(seconds: 4));
    if (!mounted) return;
    try {
      final n = await c.evaluateJavascript(
        source:
            "document.body ? (document.body.innerText.trim().length + document.images.length + document.querySelectorAll('video,canvas,iframe').length) : 0",
      );
      if (mounted && n is num && n == 0) setState(() => _failed = true);
    } catch (_) {}
  }

  void _reload() {
    setState(() => _failed = false);
    _c?.reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          toolbarHeight: 44,
          title: Text(widget.name, style: const TextStyle(fontSize: 16)),
          actions: [
            IconButton(icon: const Icon(Icons.refresh), onPressed: _reload),
          ],
        ),
        body: Stack(children: [
          InAppWebView(
            initialUrlRequest: URLRequest(url: WebUri(widget.url)),
            initialSettings: InAppWebViewSettings(
              useOnDownloadStart: true,
              useShouldOverrideUrlLoading: true,
              javaScriptCanOpenWindowsAutomatically: false,
              supportMultipleWindows: false,
              userAgent: _ua,
              mixedContentMode: MixedContentMode.MIXED_CONTENT_ALWAYS_ALLOW,
              thirdPartyCookiesEnabled: true,
              mediaPlaybackRequiresUserGesture: false,
              contentBlockers: adContentBlockers(),
            ),
            initialUserScripts: UnmodifiableListView<UserScript>([
              UserScript(
                source: adBlockScript(),
                injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
              ),
            ]),
            onWebViewCreated: (c) => _c = c,
            // Aucune nouvelle fenêtre (pop-up) : elles sont toutes refusées
            onCreateWindow: (_, __) async => false,
            onProgressChanged: (_, p) {
              if (mounted) setState(() => _progress = p / 100);
            },
            onReceivedError: (_, request, error) {
              if (request.isForMainFrame == false) return;
              if (mounted) setState(() => _failed = true);
            },
            onLoadStop: (c, __) async {
              _ready = true;
              if (_failed && mounted) setState(() => _failed = false);
              _checkBlank(c);
            },
            shouldOverrideUrlLoading: (c, action) async {
              final url = action.request.url.toString();
              final uri = Uri.tryParse(url);
              if (uri == null) return NavigationActionPolicy.CANCEL;
              if (url == 'about:blank') return NavigationActionPolicy.ALLOW;
              // Redirection vers une adresse non sécurisée : on charge la version sécurisée (évite la page blanche)
              if (uri.scheme == 'http' && !isAdHost(uri.host)) {
                c.loadUrl(
                  urlRequest: URLRequest(url: WebUri(url.replaceFirst('http://', 'https://'))),
                );
                return NavigationActionPolicy.CANCEL;
              }
              if (uri.scheme != 'https') return NavigationActionPolicy.CANCEL;
              if (_download(url)) return NavigationActionPolicy.CANCEL;
              if (isAdHost(uri.host)) return NavigationActionPolicy.CANCEL;
              // Après le chargement : un autre domaine n'est suivi que si l'utilisateur a touché un lien
              if (_ready && siteRoot(uri.host) != _root && action.hasGesture != true) {
                return NavigationActionPolicy.CANCEL;
              }
              return NavigationActionPolicy.ALLOW;
            },
            onDownloadStartRequest: (_, r) =>
                _save(r.url.toString(), r.suggestedFilename),
          ),
          if (_progress < 1)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(value: _progress, minHeight: 3),
            ),
          if (_failed)
            Positioned.fill(
              child: Container(
                color: Colors.black,
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.web_asset_off, size: 48, color: Colors.white54),
                    const SizedBox(height: 12),
                    const Text(
                      'La page ne s’est pas affichée.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _reload,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Recharger'),
                    ),
                  ]),
                ),
              ),
            ),
        ]),
      );
}

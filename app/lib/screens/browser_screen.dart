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

/// Navigateur : logos ajoutés par l'administrateur. L'adresse n'est jamais affichée.
class BrowserScreen extends ConsumerStatefulWidget {
  const BrowserScreen({super.key});

  @override
  ConsumerState<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends ConsumerState<BrowserScreen> {
  final Dio _dio = Dio(BaseOptions(baseUrl: apiBaseUrl));
  List<Map<String, dynamic>> _links = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _call(() => _dio.get('/api/browser'));
  }

  Options get _auth => Options(headers: {
        'Authorization': 'Bearer ${ref.read(sessionProvider)?.token}'
      });

  Future<void> _call(Future<Response> Function() request) async {
    try {
      final res = await request();
      _links = (res.data['links'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Action impossible. Réessayez.')));
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _add() async {
    final name = TextEditingController();
    final url = TextEditingController();
    final logo = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Ajouter un site'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Nom')),
          TextField(controller: url, decoration: const InputDecoration(labelText: 'Lien https://')),
          TextField(controller: logo, decoration: const InputDecoration(labelText: 'Lien du logo (image)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Ajouter')),
        ],
      ),
    );
    if (ok != true) return;
    await _call(() => _dio.post('/api/admin/browser',
        data: {'name': name.text.trim(), 'url': url.text.trim(), 'logo': logo.text.trim()},
        options: _auth));
  }

  @override
  Widget build(BuildContext context) {
    final admin = ref.watch(sessionProvider)?.isAdmin ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text('Navigateur')),
      floatingActionButton: admin
          ? FloatingActionButton(backgroundColor: kRed, onPressed: _add, child: const Icon(Icons.add))
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kRed))
          : GridView.count(
              crossAxisCount: 4,
              padding: const EdgeInsets.all(16),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              children: [
                for (final l in _links)
                  InkWell(
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => _SitePage(l['name'], l['url']))),
                    onLongPress: admin
                        ? () => _call(() => _dio.delete('/api/admin/browser/${l['id']}', options: _auth))
                        : null,
                    child: Column(children: [
                      Container(
                        width: 56,
                        height: 56,
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                            color: Colors.white, borderRadius: BorderRadius.circular(14)),
                        child: Image.network(l['logo'] ?? '',
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const Icon(Icons.public, size: 32, color: kRed)),
                      ),
                      const SizedBox(height: 6),
                      Text(l['name'], maxLines: 1, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
              ],
            ),
    );
  }
}

class _SitePage extends ConsumerStatefulWidget {
  const _SitePage(this.name, this.url);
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

  void _save(String url, String? suggested) {
    if (!url.startsWith('https://')) return;
    final name = (suggested ?? 'fichier').replaceAll(RegExp(r'[^\w.\-]'), '_');
    final stamp = DateTime.now().millisecondsSinceEpoch;
    ref.read(downloadsProvider.notifier).start(DownloadItem(
        id: 'web_$stamp', title: name, url: url, fileName: '${stamp}_$name'));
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
          title: Text(widget.name),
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

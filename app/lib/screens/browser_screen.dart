import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';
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
              crossAxisCount: 3,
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
                      Expanded(
                        child: Image.network(l['logo'] ?? '',
                            errorBuilder: (_, __, ___) => const Icon(Icons.public, size: 48, color: kRed)),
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

  bool _download(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || !_file.hasMatch(uri.path)) return false;
    final name = uri.pathSegments.last.replaceAll(RegExp(r'[^\w.\-]'), '_');
    final stamp = DateTime.now().millisecondsSinceEpoch;
    ref.read(downloadsProvider.notifier).start(DownloadItem(
        id: 'web_$stamp', title: name, url: url, fileName: '${stamp}_$name'));
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Ajouté aux téléchargements')));
    return true;
  }

  late final WebViewController _web = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setNavigationDelegate(NavigationDelegate(
      onNavigationRequest: (r) => r.url.startsWith('https://') && !_download(r.url)
          ? NavigationDecision.navigate
          : NavigationDecision.prevent,
    ))
    ..loadRequest(Uri.parse(widget.url));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.name)),
        body: WebViewWidget(controller: _web),
      );
}

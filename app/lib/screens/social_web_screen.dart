import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Sites autorisés dans la page intégrée. Tout autre lien s'ouvre à l'extérieur.
const _allowedHosts = [
  'facebook.com', 'fb.com', 'instagram.com', 'tiktok.com', 'x.com', 'twitter.com',
  'youtube.com', 'dailymotion.com', 'twitch.tv',
];

bool _allowed(Uri u) =>
    u.scheme == 'https' && _allowedHosts.any((h) => u.host == h || u.host.endsWith('.$h'));

/// Navigateur intégré (Facebook, Instagram, TikTok…). L'utilisateur se connecte sur la page
/// du site lui-même : l'appli ne lit ni mot de passe ni cookies.
class SocialWebScreen extends StatefulWidget {
  const SocialWebScreen({super.key, required this.name, required this.url});
  final String name, url;
  @override
  State<SocialWebScreen> createState() => _SocialWebScreenState();
}

class _SocialWebScreenState extends State<SocialWebScreen> {
  late final WebViewController _c;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (_) => setState(() => _loading = true),
        onPageFinished: (_) => setState(() => _loading = false),
        onNavigationRequest: (r) {
          final u = Uri.tryParse(r.url);
          if (u != null && _allowed(u)) return NavigationDecision.navigate;
          if (u != null && u.scheme == 'https') {
            launchUrl(u, mode: LaunchMode.externalApplication);
          }
          return NavigationDecision.prevent;
        },
      ));
    final start = Uri.tryParse(widget.url);
    if (start != null && _allowed(start)) _c.loadRequest(start);
  }

  Future<void> _openExternal() async {
    final current = await _c.currentUrl() ?? widget.url;
    await launchUrl(Uri.parse(current), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _c.canGoBack()) {
          await _c.goBack();
        } else if (context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.name),
          actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: () => _c.reload())],
        ),
        body: Column(children: [
          Material(
            color: Colors.white10,
            child: ListTile(
              dense: true,
              leading: const Icon(Icons.open_in_new, size: 20),
              title: const Text('Ouvrir dans l’application', style: TextStyle(fontSize: 14)),
              onTap: _openExternal,
            ),
          ),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          Expanded(child: WebViewWidget(controller: _c)),
        ]),
      ),
    );
  }
}

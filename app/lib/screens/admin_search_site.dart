import 'open_feed.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/config.dart';
import '../core/search_site.dart';
import '../core/theme.dart';
import '../providers/session.dart';
import 'browser_screen.dart';

/// Réglage du site qui tourne derrière la recherche (administrateur).
class AdminSearchSiteScreen extends ConsumerStatefulWidget {
  const AdminSearchSiteScreen({super.key});
  @override
  ConsumerState<AdminSearchSiteScreen> createState() => _State();
}

class _State extends ConsumerState<AdminSearchSiteScreen> {
  final _dio = Dio(BaseOptions(baseUrl: apiBaseUrl));
  final _url = TextEditingController();
  final _hide = TextEditingController(text: 'header, nav, footer, aside');
  final _css = TextEditingController();
  final _word = TextEditingController(text: 'love');

  Map get _site => {'url': _url.text.trim(), 'hide': _hide.text.trim(), 'css': _css.text.trim()};
  Options get _auth =>
      Options(headers: {'Authorization': 'Bearer ${ref.read(sessionProvider)?.token}'});

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = (await _dio.get('/api/search-site')).data['site'] as Map?;
      if (s == null || !mounted) return;
      _url.text = '${s['url']}';
      _hide.text = '${s['hide']}';
      _css.text = '${s['css']}';
    } catch (_) {}
  }

  Future<void> _send(Future<Response> Function() request, String done) async {
    var message = done;
    try {
      await request();
    } catch (_) {
      message = 'Action impossible. Vérifiez le lien https.';
    }
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _input(TextEditingController c, String label, [String? help]) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
            controller: c,
            minLines: 1,
            maxLines: 4,
            decoration: InputDecoration(labelText: label, helperText: help, helperMaxLines: 3)),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Site de la recherche')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const OpenFeedField(),
          _input(_url, 'Lien du site (https://)',
              'Idéal : le lien d’une recherche, avec {q} à la place du mot. Ex. https://site.com/search?q={q}'),
          _input(_hide, 'Éléments à masquer', 'Sélecteurs CSS séparés par des virgules'),
          _input(_css, 'CSS en plus (facultatif)'),
          _input(_word, 'Mot pour le test'),
          OutlinedButton(
            onPressed: () {
              if (!_url.text.trim().startsWith('https://')) return;
              final q = _word.text.trim();
              Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => Scaffold(
                            appBar: AppBar(title: const Text('Aperçu')),
                            body: SitePage('Aperçu', searchUrlFor(_site, q),
                                bare: true, scripts: siteScripts(_site, q)),
                          )));
            },
            child: const Text('Tester'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kRed),
            onPressed: () => _send(
                () => _dio.post('/api/admin/search-site', data: _site, options: _auth),
                'Enregistré'),
            child: const Text('Enregistrer'),
          ),
          TextButton(
            onPressed: () => _send(() async {
              final r = await _dio.delete('/api/admin/search-site', options: _auth);
              _url.clear();
              return r;
            }, 'Site retiré'),
            child: const Text('Retirer le site'),
          ),
        ]),
      );
}

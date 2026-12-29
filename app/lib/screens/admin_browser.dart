import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../providers/session.dart';

/// Gestion des sites du Navigateur (administrateur). Le premier est le site principal.
class AdminBrowserScreen extends ConsumerStatefulWidget {
  const AdminBrowserScreen({super.key});

  @override
  ConsumerState<AdminBrowserScreen> createState() => _AdminBrowserState();
}

class _AdminBrowserState extends ConsumerState<AdminBrowserScreen> {
  final _dio = Dio(BaseOptions(baseUrl: apiBaseUrl));
  final _name = TextEditingController();
  final _url = TextEditingController();
  final _logo = TextEditingController();
  List _links = [];

  Options get _auth => Options(
      headers: {'Authorization': 'Bearer ${ref.read(sessionProvider)?.token}'});

  @override
  void initState() {
    super.initState();
    _call(() => _dio.get('/api/browser'));
  }

  Future<void> _call(Future<Response> Function() request) async {
    try {
      final res = await request();
      if (mounted) setState(() => _links = res.data['links'] as List);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Action impossible. Vérifiez les liens https.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Sites du Navigateur')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nom')),
          TextField(controller: _url, decoration: const InputDecoration(labelText: 'Lien https://')),
          TextField(controller: _logo, decoration: const InputDecoration(labelText: 'Lien du logo (image)')),
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kRed),
            onPressed: () => _call(() => _dio.post('/api/admin/browser',
                data: {'name': _name.text.trim(), 'url': _url.text.trim(), 'logo': _logo.text.trim()},
                options: _auth)),
            child: const Text('Ajouter'),
          ),
          for (var i = 0; i < _links.length; i++)
            ListTile(
              title: Text('${_links[i]['name']}'),
              subtitle: Text(i == 0 ? 'Site principal' : 'Site secondaire'),
              leading: IconButton(
                tooltip: 'Définir comme principal',
                icon: Icon(i == 0 ? Icons.star : Icons.star_border, color: kRed),
                onPressed: () => _call(() => _dio
                    .post('/api/admin/browser/${_links[i]['id']}/main', options: _auth)),
              ),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _call(() =>
                    _dio.delete('/api/admin/browser/${_links[i]['id']}', options: _auth)),
              ),
            ),
        ]),
      );
}

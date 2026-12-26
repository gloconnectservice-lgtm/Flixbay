import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/config.dart';
import '../providers/session.dart';

/// Chaînes désactivées automatiquement (administrateur).
class DeadTvScreen extends ConsumerStatefulWidget {
  const DeadTvScreen({super.key});

  @override
  ConsumerState<DeadTvScreen> createState() => _DeadTvState();
}

class _DeadTvState extends ConsumerState<DeadTvScreen> {
  final _dio = Dio(BaseOptions(baseUrl: apiBaseUrl));
  List _items = [];

  Options get _auth => Options(
      headers: {'Authorization': 'Bearer ${ref.read(sessionProvider)?.token}'});

  @override
  void initState() {
    super.initState();
    _call(() => _dio.get('/api/admin/dead-tv', options: _auth));
  }

  Future<void> _call(Future<Response> Function() request) async {
    try {
      final res = await request();
      if (mounted) setState(() => _items = res.data['items'] as List);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Action impossible. Réessayez.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('Chaînes désactivées (${_items.length})')),
        body: ListView.builder(
          itemCount: _items.length,
          itemBuilder: (_, i) => SwitchListTile(
            title: Text('${_items[i]['name']}'),
            value: false,
            onChanged: (_) => _call(() => _dio.post('/api/admin/dead-tv/enable',
                data: {'url': _items[i]['url']}, options: _auth)),
          ),
        ),
      );
}

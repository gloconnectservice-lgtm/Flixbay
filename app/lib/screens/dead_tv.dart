import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';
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
          itemBuilder: (_, i) => ListTile(
            title: Text('${_items[i]['name']}'),
            subtitle: const Text('Touchez pour regarder'),
            onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => _TestPage('${_items[i]['name']}', '${_items[i]['url']}'))),
            trailing: TextButton(
              onPressed: () => _call(() => _dio.post('/api/admin/dead-tv/enable',
                  data: {'url': _items[i]['url']}, options: _auth)),
              child: const Text('Réactiver'),
            ),
          ),
        ),
      );
}

/// Lecture d'essai d'une chaîne désactivée.
class _TestPage extends StatefulWidget {
  const _TestPage(this.name, this.url);
  final String name;
  final String url;

  @override
  State<_TestPage> createState() => _TestPageState();
}

class _TestPageState extends State<_TestPage> {
  late final VideoPlayerController _v = VideoPlayerController.networkUrl(Uri.parse(widget.url));
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _v.initialize().then((_) {
      if (!mounted) return;
      _v.play();
      setState(() {});
    }).catchError((_) {
      if (mounted) setState(() => _failed = true);
    });
  }

  @override
  void dispose() {
    _v.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.name)),
        body: Center(
          child: _failed
              ? const Text('La chaîne ne répond pas.')
              : _v.value.isInitialized
                  ? AspectRatio(aspectRatio: _v.value.aspectRatio, child: VideoPlayer(_v))
                  : const CircularProgressIndicator(),
        ),
      );
}

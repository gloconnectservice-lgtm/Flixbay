import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../providers/session.dart';

final _dio = Dio(BaseOptions(baseUrl: apiBaseUrl));

List<Map<String, dynamic>> _parse(dynamic data) =>
    (data['ads'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

/// Affiche le bandeau habituel et, de temps en temps, une publicité de 10 s (sans le son).
class AdSlot extends StatefulWidget {
  const AdSlot({super.key, required this.child});
  final Widget child;

  @override
  State<AdSlot> createState() => _AdSlotState();
}

class _AdSlotState extends State<AdSlot> {
  List<Map<String, dynamic>> _ads = [];
  VideoPlayerController? _video;
  Timer? _timer;
  int _next = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _ads = _parse((await _dio.get('/api/ads')).data);
    } catch (_) {}
    if (mounted && _ads.isNotEmpty) _timer = Timer(const Duration(seconds: 20), _show);
  }

  Future<void> _show() async {
    final v = VideoPlayerController.networkUrl(Uri.parse(_ads[_next++ % _ads.length]['url']),
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    try {
      await v.initialize();
      await v.setVolume(0);
      if (!mounted) return v.dispose();
      await v.play();
      setState(() => _video = v);
      _timer = Timer(const Duration(seconds: 10), _hide);
    } catch (_) {
      await v.dispose();
      if (mounted) _timer = Timer(const Duration(seconds: 45), _show);
    }
  }

  void _hide() {
    final v = _video;
    setState(() => _video = null);
    v?.dispose();
    _timer = Timer(const Duration(seconds: 45), _show);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = _video;
    if (v == null) return widget.child;
    return Stack(children: [
      AspectRatio(aspectRatio: 16 / 9, child: VideoPlayer(v)),
      const Positioned(
        left: 10,
        top: 10,
        child: ColoredBox(
          color: Colors.black54,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            child: Text('Sponsorisé', style: TextStyle(fontSize: 11, color: Colors.white)),
          ),
        ),
      ),
    ]);
  }
}

/// Gestion des publicités (administrateur).
class AdminAdsScreen extends ConsumerStatefulWidget {
  const AdminAdsScreen({super.key});

  @override
  ConsumerState<AdminAdsScreen> createState() => _AdminAdsState();
}

class _AdminAdsState extends ConsumerState<AdminAdsScreen> {
  List<Map<String, dynamic>> _ads = [];
  final _name = TextEditingController();
  final _url = TextEditingController();

  Options get _auth => Options(
      headers: {'Authorization': 'Bearer ${ref.read(sessionProvider)?.token}'});

  @override
  void initState() {
    super.initState();
    _call(() => _dio.get('/api/ads'));
  }

  Future<void> _call(Future<Response> Function() request) async {
    try {
      final list = _parse((await request()).data);
      if (mounted) setState(() => _ads = list);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Action impossible. Réessayez.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Publicités')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nom de la marque')),
          TextField(controller: _url, decoration: const InputDecoration(labelText: 'Lien https de la vidéo MP4')),
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kRed),
            onPressed: () => _call(() => _dio.post('/api/admin/ads',
                data: {'name': _name.text.trim(), 'url': _url.text.trim()}, options: _auth)),
            child: const Text('Ajouter'),
          ),
          for (final a in _ads)
            ListTile(
              title: Text(a['name']),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _call(() => _dio.delete('/api/admin/ads/${a['id']}', options: _auth)),
              ),
            ),
        ]),
      );
}

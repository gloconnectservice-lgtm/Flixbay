import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/config.dart';
import '../core/downloads.dart';
import '../core/theme.dart';
import '../providers/session.dart';
import 'soon_screen.dart';

Dio _dio(WidgetRef ref) {
  final token = ref.read(sessionProvider)?.token;
  return Dio(BaseOptions(
      baseUrl: apiBaseUrl, headers: {if (token != null) 'Authorization': 'Bearer $token'}));
}

Future<void> _download(BuildContext context, WidgetRef ref, String title, Map chapter) async {
  final messenger = ScaffoldMessenger.of(context);
  if (chapter['external'] != null) {
    await launchUrl(Uri.parse('${chapter['external']}'), mode: LaunchMode.externalApplication);
    return;
  }
  try {
    final res = await _dio(ref).get('/api/chapter/${chapter['id']}/pages');
    final pages = List<String>.from(res.data['full'] as List);
    final name = '$title - ${chapter['number']}';
    ref.read(downloadsProvider.notifier).start(DownloadItem(
        id: 'md_${chapter['id']}', title: name, url: pages.first, fileName: 'md_${chapter['id']}.cbz', pages: pages));
    messenger.showSnackBar(const SnackBar(content: Text('Téléchargement du chapitre lancé')));
  } catch (_) {
    messenger.showSnackBar(const SnackBar(content: Text('Service momentanément indisponible')));
  }
}

/// Public : « Bientôt sur vos écrans ». Administrateur : la rubrique complète.
class MangaGate extends ConsumerWidget {
  const MangaGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(sessionProvider)?.isAdmin ?? false) return const _MangaHome(admin: true);
    return FutureBuilder(
      future: _dio(ref).get('/api/manga-open'),
      builder: (_, s) => s.data?.data['open'] == true ? const _MangaHome() : const SoonScreen(),
    );
  }
}

class _MangaHome extends ConsumerStatefulWidget {
  const _MangaHome({this.admin = false});
  final bool admin;

  @override
  ConsumerState<_MangaHome> createState() => _MangaHomeState();
}

class _MangaHomeState extends ConsumerState<_MangaHome> {
  late Future<Response> _items = _load('');
  bool _open = false;

  Future<Response> _load(String q) => _dio(ref).get('/api/manga', queryParameters: {'title': q});

  @override
  void initState() {
    super.initState();
    _dio(ref).get('/api/manga-open').then((r) {
      if (mounted) setState(() => _open = r.data['open'] == true);
    }).catchError((_) {});
  }

  Future<void> _setOpen(bool value) async {
    try {
      final r = await _dio(ref).post('/api/admin/manga-open', data: {'open': value});
      if (mounted) setState(() => _open = r.data['open'] == true);
    } catch (_) {}
  }

  Future<void> _first(Map m) async {
    final res = await _dio(ref).get('/api/manga/${m['id']}/chapters');
    final list = res.data['items'] as List;
    if (mounted && list.isNotEmpty) await _download(context, ref, '${m['title']}', list.first as Map);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Mangas / BD / Webtoons')),
        body: Column(children: [
          if (widget.admin)
            SwitchListTile(title: const Text('Ouvrir au public'), value: _open, onChanged: _setOpen),
          Padding(
            padding: const EdgeInsets.all(10),
            child: TextField(
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search), hintText: 'Chercher', border: OutlineInputBorder()),
              onSubmitted: (q) => setState(() {
                _items = _load(q);
              }),
            ),
          ),
          Expanded(
            child: FutureBuilder<Response>(
              future: _items,
              builder: (_, s) {
                if (s.hasError) return const Center(child: Text('Service momentanément indisponible'));
                if (s.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator(color: kRed));
                }
                final items = s.data!.data['items'] as List;
                return GridView.builder(
                  padding: const EdgeInsets.all(10),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2, childAspectRatio: .62, mainAxisSpacing: 10, crossAxisSpacing: 10),
                  itemCount: items.length,
                  itemBuilder: (_, i) {
                    final m = items[i] as Map;
                    return InkWell(
                      onTap: () => Navigator.push(
                          context, MaterialPageRoute(builder: (_) => _Chapters(m))),
                      child: Column(children: [
                        Expanded(
                          child: Image.network('$apiBaseUrl/api/cover/${m['id']}/${m['cover']}',
                              width: double.infinity,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const Icon(Icons.auto_stories, color: kRed)),
                        ),
                        Row(children: [
                          Expanded(child: Text('${m['title']}', maxLines: 2, overflow: TextOverflow.ellipsis)),
                          IconButton(
                              icon: const Icon(Icons.download_rounded, color: kRed),
                              onPressed: () => _first(m)),
                        ]),
                      ]),
                    );
                  },
                );
              },
            ),
          ),
        ]),
      );
}

class _Chapters extends ConsumerWidget {
  const _Chapters(this.manga);
  final Map manga;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: Text('${manga['title']} · MangaDex')),
        body: FutureBuilder<Response>(
          future: _dio(ref).get('/api/manga/${manga['id']}/chapters'),
          builder: (_, s) {
            if (!s.hasData) return const Center(child: CircularProgressIndicator(color: kRed));
            final items = s.data!.data['items'] as List;
            if (items.isEmpty) return const Center(child: Text('Aucun chapitre en français.'));
            return ListView.builder(
              itemCount: items.length,
              itemBuilder: (_, i) {
                final c = items[i] as Map;
                return ListTile(
                  title: Text('Chapitre ${c['number']}'),
                  subtitle: c['external'] != null ? const Text('Chez l’éditeur officiel') : null,
                  onTap: () => c['external'] != null
                      ? _download(context, ref, '${manga['title']}', c)
                      : Navigator.push(context, MaterialPageRoute(builder: (_) => _Reader('${c['id']}'))),
                  trailing: IconButton(
                      icon: Icon(c['external'] != null ? Icons.open_in_new : Icons.download_rounded, color: kRed),
                      onPressed: () => _download(context, ref, '${manga['title']}', c)),
                );
              },
            );
          },
        ),
      );
}

class _Reader extends ConsumerWidget {
  const _Reader(this.chapter);
  final String chapter;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(),
        body: FutureBuilder<Response>(
          future: _dio(ref).get('/api/chapter/$chapter/pages'),
          builder: (_, s) {
            if (!s.hasData) return const Center(child: CircularProgressIndicator(color: kRed));
            final pages = s.data!.data['light'] as List;
            return ListView.builder(
              itemCount: pages.length,
              itemBuilder: (_, i) => Image.network('${pages[i]}', fit: BoxFit.fitWidth),
            );
          },
        ),
      );
}

import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';
import '../core/config.dart';
import '../core/downloads.dart';
import '../core/theme.dart';

final shortsProvider = FutureProvider<List>(
    (ref) async => (await Dio(BaseOptions(baseUrl: apiBaseUrl)).get('/api/shorts')).data['items'] as List);

/// Rangée de l'accueil.
class ShortsRow extends ConsumerWidget {
  const ShortsRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(shortsProvider).valueOrNull ?? const [];
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Padding(
          padding: EdgeInsets.all(12),
          child: Text('Short', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900))),
      SizedBox(
        height: 190,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          itemCount: items.length.clamp(0, 15),
          itemBuilder: (_, i) => GestureDetector(
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => ShortsScreen(items, i))),
            child: Padding(
              padding: const EdgeInsets.only(left: 10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: CachedNetworkImage(
                    imageUrl: '${items[i]['image']}', width: 120, fit: BoxFit.cover),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}

/// Défilement vertical plein écran.
class ShortsScreen extends StatelessWidget {
  const ShortsScreen(this.items, this.start, {super.key});
  final List items;
  final int start;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        body: PageView.builder(
          controller: PageController(initialPage: start),
          scrollDirection: Axis.vertical,
          itemCount: items.length,
          itemBuilder: (_, i) => _Short(items[i] as Map, key: ValueKey(items[i]['id'])),
        ),
      );
}

class _Short extends ConsumerStatefulWidget {
  const _Short(this.item, {super.key});
  final Map item;

  @override
  ConsumerState<_Short> createState() => _ShortState();
}

class _ShortState extends ConsumerState<_Short> {
  late final VideoPlayerController _v =
      VideoPlayerController.networkUrl(Uri.parse('${widget.item['url']}'));

  @override
  void initState() {
    super.initState();
    _v.initialize().then((_) {
      if (!mounted) return;
      _v.setLooping(true);
      _v.play();
      setState(() {});
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _v.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        GestureDetector(
          onTap: () => _v.value.isPlaying ? _v.pause() : _v.play(),
          child: Center(
            child: _v.value.isInitialized
                ? AspectRatio(aspectRatio: _v.value.aspectRatio, child: VideoPlayer(_v))
                : const CircularProgressIndicator(color: kRed),
          ),
        ),
        Positioned(
            left: 16,
            bottom: 32,
            child: Text('${widget.item['author']} · Pixabay\n${widget.item['title']}')),
        Positioned(
          right: 12,
          bottom: 90,
          child: IconButton.filled(
            style: IconButton.styleFrom(backgroundColor: Colors.black54),
            icon: const Icon(Icons.download_rounded, color: kRed),
            onPressed: () {
              final id = widget.item['id'];
              ref.read(downloadsProvider.notifier).start(DownloadItem(
                  id: 'short_$id', title: 'Short $id.mp4', url: '${widget.item['url']}', fileName: 'short_$id.mp4'));
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('Ajouté aux téléchargements')));
            },
          ),
        ),
        const Positioned(left: 4, top: 40, child: BackButton()),
      ]);
}

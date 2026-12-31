import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import '../core/theme.dart';

/// Lecteur d'aperçu façon VLC, avec la flèche de téléchargement en dessous.
/// Renvoie true si l'utilisateur veut télécharger.
class PreviewPage extends StatefulWidget {
  const PreviewPage(this.url, this.title, this.headers, {super.key});
  final String url;
  final String title;
  final Map<String, String> headers;

  @override
  State<PreviewPage> createState() => _PreviewPageState();
}

class _PreviewPageState extends State<PreviewPage> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 800))
    ..repeat(reverse: true);

  late final VideoPlayerController _v =
      VideoPlayerController.networkUrl(Uri.parse(widget.url), httpHeaders: widget.headers);
  bool _failed = false;
  bool _full = false;
  bool _right = true;
  double _dim = 0;
  String? _level;

  @override
  void initState() {
    super.initState();
    _v.addListener(() {
      if (mounted) setState(() {});
    });
    _v.initialize().then((_) => _v.play()).catchError((_) {
      if (mounted) setState(() => _failed = true);
    });
  }

  void _setFull(bool full) {
    setState(() => _full = full);
    SystemChrome.setEnabledSystemUIMode(full ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(full
        ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
        : DeviceOrientation.values);
  }

  @override
  void dispose() {
    if (_full) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
    _pulse.dispose();
    _v.dispose();
    super.dispose();
  }

  static String _time(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.inHours;
    return '${h > 0 ? '$h:' : ''}${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  void _drag(DragUpdateDetails d) {
    final step = -d.delta.dy / 200;
    setState(() {
      if (_right) {
        final v = (_v.value.volume + step).clamp(0.0, 1.0);
        _v.setVolume(v);
        _level = 'Volume ${(v * 100).round()} %';
      } else {
        _dim = (_dim - step).clamp(0.0, 0.85);
        _level = 'Luminosité ${((1 - _dim) * 100).round()} %';
      }
    });
  }

  void _toggle() => _v.value.isPlaying ? _v.pause() : _v.play();

  Widget _screen() {
    if (_failed) {
      return const Center(child: Text('Lecture impossible. Vous pouvez quand même télécharger.'));
    }
    if (!_v.value.isInitialized) {
      return const Center(child: CircularProgressIndicator(color: kRed));
    }
    return LayoutBuilder(
      builder: (_, box) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggle,
        onVerticalDragStart: (d) => _right = d.localPosition.dx > box.maxWidth / 2,
        onVerticalDragUpdate: _drag,
        onVerticalDragEnd: (_) => setState(() => _level = null),
        child: Stack(alignment: Alignment.center, children: [
          AspectRatio(aspectRatio: _v.value.aspectRatio, child: VideoPlayer(_v)),
          Positioned.fill(
              child: IgnorePointer(child: ColoredBox(color: Color.fromRGBO(0, 0, 0, _dim)))),
          if (!_v.value.isPlaying)
            const Icon(Icons.play_circle_outline, size: 64, color: Colors.white70),
          if (_level != null)
            ColoredBox(
              color: Colors.black87,
              child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(_level!, style: const TextStyle(fontSize: 18))),
            ),
        ]),
      ),
    );
  }

  Widget _skip(IconData icon, int seconds) => IconButton(
        icon: Icon(icon, color: Colors.white),
        onPressed: () => _v.seekTo(_v.value.position + Duration(seconds: seconds)),
      );

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_full,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _full) _setFull(false);
        },
        child: Scaffold(
          backgroundColor: Colors.black,
          appBar: _full
              ? null
              : AppBar(
                  backgroundColor: Colors.black,
                  leading: IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context, false)),
                  title: Text(widget.title, style: const TextStyle(fontSize: 15)),
                ),
          body: SafeArea(
            child: Column(children: [
              if (_full || !_v.value.isInitialized)
                Expanded(child: _screen())
              else ...[
                const Spacer(),
                // Flexible : pas de débordement quand le téléphone est à l'horizontale
                Flexible(
                  flex: 8,
                  child: AspectRatio(
                      aspectRatio: _v.value.aspectRatio < .9 ? .9 : _v.value.aspectRatio,
                      child: _screen()),
                ),
              ],
              // Flèche sous l'écran, boutons, puis barre de lecture tout en bas
              if (!_full)
                ScaleTransition(
                  scale: Tween(begin: .85, end: 1.2).animate(_pulse),
                  child: IconButton(
                    tooltip: 'Télécharger',
                    iconSize: 40,
                    icon: const Icon(Icons.download_rounded, color: kRed),
                    onPressed: () => Navigator.pop(context, true),
                  ),
                ),
              if (!_full && _v.value.isInitialized) const Spacer(),
              if (_v.value.isInitialized) ...[
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  _skip(Icons.replay_10, -10),
                  IconButton(
                    iconSize: 40,
                    icon: Icon(_v.value.isPlaying ? Icons.pause : Icons.play_arrow,
                        color: Colors.white),
                    onPressed: _toggle,
                  ),
                  _skip(Icons.forward_10, 10),
                ]),
                Row(children: [
                  const SizedBox(width: 12),
                  Text(_time(_v.value.position), style: const TextStyle(fontSize: 12)),
                  Expanded(
                    child: VideoProgressIndicator(_v,
                        allowScrubbing: true,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12)),
                  ),
                  Text(_time(_v.value.duration), style: const TextStyle(fontSize: 12)),
                  IconButton(
                    icon: Icon(_full ? Icons.fullscreen_exit : Icons.fullscreen,
                        color: Colors.white),
                    onPressed: () => _setFull(!_full),
                  ),
                ]),
              ],
            ]),
          ),
        ),
      );
}

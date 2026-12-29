import 'dart:io';
import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import '../core/theme.dart';

/// Lecteur vidéo : fichier téléchargé (hors ligne) ou lecture en ligne.
///
/// Reprend l'esprit de l'écran "Watch" d'origine (page.tsx) adapté au
/// projet Flixbay réel :
///  - pas de sélecteur de qualité ni d'authentification OTP : l'API Flixbay
///    n'a ni comptes premium ni flux à plusieurs résolutions (chaque titre
///    propose au plus quelques fichiers de tailles différentes, déjà gérés
///    par detail_screen.dart) ;
///  - pas de proxy de sous-titres : aucune dépendance de sous-titres n'est
///    installée dans pubspec.yaml. Si tu veux des sous-titres, ajoute le
///    paquet `subtitle` (ou la prise en charge native de `chewie`) et
///    dis-le-moi, je câblerai l'écran dessus ;
///  - VLC/MPV (lecteurs desktop) sont remplacés par un bouton "Lecteur
///    externe" qui ouvre VLC sur Android si disponible, sinon le
///    sélecteur d'applications du système. Disponible seulement pour les
///    flux en ligne (un fichier local nécessiterait un FileProvider dédié).
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    required this.title,
    required this.source,
    required this.local,
    this.poster,
  });

  final String title, source;
  final bool local;
  final String? poster; // facultatif : affiché en fond avant le lancement

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  VideoPlayerController? _video;
  ChewieController? _chewie;
  final _zoom = TransformationController();
  final _dim = ValueNotifier<double>(0);
  String? _error;
  String? _detail; // cause technique affichée sous l'erreur (diagnostic)
  bool _started = false; // tap-to-play pour les flux en ligne (économie de data)

  @override
  void initState() {
    super.initState();
    // Hors ligne : la data est déjà consommée, on lance tout de suite.
    if (widget.local) _start();
  }

  void _start() {
    setState(() => _started = true);
    _init();
  }

  Future<void> _init() async {
    // Réessayer : efface l'erreur précédente (sinon elle restait affichée même si la lecture réussissait).
    if (_error != null) setState(() { _error = null; _detail = null; });
    try {
      final v = widget.local ? VideoPlayerController.file(File(widget.source)) : _network();
      await v.initialize();
      if (!mounted) {
        await v.dispose();
        return;
      }
      setState(() {
        _video = v;
        _chewie = ChewieController(
          videoPlayerController: v,
          autoPlay: true,
          looping: false,
          allowFullScreen: true,
          transformationController: _zoom,
          maxScale: 4,
          customControls: _GestureControls(video: v, zoom: _zoom, dim: _dim),
        );
      });
    } catch (e) {
      if (mounted) {
        final host = Uri.tryParse(widget.source)?.host ?? '';
        var why = e.toString().replaceAll(RegExp(r'\s+'), ' ');
        if (why.length > 160) why = why.substring(0, 160);
        setState(() {
          _error = 'Lecture impossible.';
          _detail = host.isEmpty ? why : '$host — $why';
        });
      }
    }
  }

  static const _browserUa =
      'Mozilla/5.0 (Linux; Android 13; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36';

  /// Adresse sans le « # » où le serveur place le Referer / User-Agent exigés par certaines chaînes.
  String get _cleanSource => Uri.tryParse(widget.source)?.removeFragment().toString() ?? widget.source;

  VideoPlayerController _network() {
    final raw = Uri.parse(widget.source);
    final q = raw.fragment.isEmpty ? <String, String>{} : Uri.splitQueryString(raw.fragment);
    final uri = raw.removeFragment();
    final hls = uri.path.toLowerCase().endsWith('.m3u8');
    final headers = <String, String>{
      if ((q['ref'] ?? '').isNotEmpty) 'Referer': q['ref']!,
      if ((q['ua'] ?? '').isNotEmpty) 'User-Agent': q['ua']! else if (hls) 'User-Agent': _browserUa,
    };
    return VideoPlayerController.networkUrl(
      uri,
      httpHeaders: headers,
      formatHint: hls ? VideoFormat.hls : null,
    );
  }

  Future<void> _openExternal() async {
    final uri = Uri.tryParse(_cleanSource);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Lecteur externe indisponible pour ce fichier.')));
      return;
    }
    try {
      if (Platform.isAndroid) {
        final intentUri = Uri.parse(
            'intent:$_cleanSource#Intent;type=video/*;action=android.intent.action.VIEW;package=org.videolan.vlc;end');
        if (await canLaunchUrl(intentUri)) {
          await launchUrl(intentUri);
          return;
        }
      }
      // VLC absent ou iOS : on laisse le système proposer une application installée.
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Impossible d’ouvrir un lecteur externe. Vérifiez qu’une application vidéo est installée.')));
      }
    }
  }

  @override
  void dispose() {
    _chewie?.dispose();
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final err = _error;
    final ch = _chewie;

    return Scaffold(
      backgroundColor: Colors.black,
      // Téléphone à l'horizontale : toute la place va à la vidéo
      appBar: MediaQuery.orientationOf(context) == Orientation.landscape && ch != null
          ? null
          : AppBar(
        backgroundColor: Colors.black,
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (!widget.local)
            IconButton(
              tooltip: 'Ouvrir dans un lecteur externe',
              icon: const Icon(Icons.open_in_new),
              onPressed: _openExternal,
            ),
        ],
      ),
      body: Center(
        child: err != null
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.error_outline, color: kRed, size: 40),
                  const SizedBox(height: 12),
                  Text(err, textAlign: TextAlign.center),
                  if (_detail != null) ...[
                    const SizedBox(height: 8),
                    Text(_detail!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 11, color: Colors.white54)),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(onPressed: _start, child: const Text('Réessayer')),
                ]),
              )
            : !_started
                ? _TapToPlay(poster: widget.poster, onTap: _start)
                : ch == null
                    ? const CircularProgressIndicator(color: kRed)
                    : Chewie(controller: ch),
      ),
    );
  }
}

/// Écran d'attente avant le lancement d'un flux en ligne : affiche l'affiche
/// du titre en fond flouté et un bouton lecture, pour ne charger la vidéo
/// qu'une fois l'utilisateur prêt (cohérent avec le mode éco-data de l'appli).
class _TapToPlay extends StatelessWidget {
  const _TapToPlay({required this.onTap, this.poster});
  final VoidCallback onTap;
  final String? poster;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(fit: StackFit.expand, children: [
        if (poster != null)
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: CachedNetworkImage(
              imageUrl: poster!,
              fit: BoxFit.cover,
              errorWidget: (_, __, ___) => const SizedBox.shrink(),
            ),
          ),
        Container(color: Colors.black54),
        Center(
          child: Container(
            width: 84,
            height: 84,
            decoration: const BoxDecoration(color: kRed, shape: BoxShape.circle),
            child: const Icon(Icons.play_arrow, color: Colors.white, size: 44),
          ),
        ),
      ]),
    );
  }
}

/// Commandes habituelles, plus gestes à la VLC : glisser à droite pour le volume,
/// à gauche pour la luminosité, et un bouton pour remplir l'écran.
class _GestureControls extends StatefulWidget {
  const _GestureControls({required this.video, required this.zoom, required this.dim});
  final VideoPlayerController video;
  final TransformationController zoom;
  final ValueNotifier<double> dim;

  @override
  State<_GestureControls> createState() => _GestureControlsState();
}

class _GestureControlsState extends State<_GestureControls> {
  String? _level;
  bool _right = true;

  void _drag(DragUpdateDetails d) {
    final step = -d.delta.dy / 200;
    setState(() {
      if (_right) {
        final v = (widget.video.value.volume + step).clamp(0.0, 1.0);
        widget.video.setVolume(v);
        _level = 'Volume ${(v * 100).round()} %';
      } else {
        widget.dim.value = (widget.dim.value - step).clamp(0.0, 0.85);
        _level = 'Luminosité ${((1 - widget.dim.value) * 100).round()} %';
      }
    });
  }

  void _fill() {
    final size = context.size;
    final ratio = widget.video.value.aspectRatio;
    if (size == null || size.height == 0 || ratio <= 0) return;
    if (widget.zoom.value.getMaxScaleOnAxis() > 1.01) {
      widget.zoom.value = Matrix4.identity();
      return;
    }
    final screen = size.width / size.height;
    final k = screen > ratio ? screen / ratio : ratio / screen;
    widget.zoom.value = Matrix4(k, 0, 0, 0, 0, k, 0, 0, 0, 0, 1, 0,
        size.width * (1 - k) / 2, size.height * (1 - k) / 2, 0, 1);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onVerticalDragStart: (d) =>
            _right = d.localPosition.dx > (context.size?.width ?? 0) / 2,
        onVerticalDragUpdate: _drag,
        onVerticalDragEnd: (_) => setState(() => _level = null),
        child: Stack(children: [
          Positioned.fill(
            child: IgnorePointer(
              child: ValueListenableBuilder<double>(
                valueListenable: widget.dim,
                builder: (_, a, __) => ColoredBox(color: Color.fromRGBO(0, 0, 0, a)),
              ),
            ),
          ),
          const MaterialControls(),
          Positioned(
            left: 8,
            top: 8,
            child: IconButton(
              tooltip: 'Remplir l’écran',
              icon: const Icon(Icons.zoom_out_map, color: Colors.white),
              onPressed: _fill,
            ),
          ),
          if (_level != null)
            Center(
              child: IgnorePointer(
                child: ColoredBox(
                  color: Colors.black87,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(_level!, style: const TextStyle(color: Colors.white, fontSize: 18)),
                  ),
                ),
              ),
            ),
        ]),
      );
}

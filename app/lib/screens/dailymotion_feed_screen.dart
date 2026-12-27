import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../core/config.dart';
import '../core/theme.dart';

class _Dm {
  _Dm(this.id, this.title, this.channel, this.poster);
  final String id, title, channel;
  final String? poster;
}

/// Fil de vidéos Dailymotion façon TikTok : on fait glisser vers le haut pour passer à la suivante.
/// La vidéo en cours se lit dans l'appli (lecteur officiel Dailymotion, avec ses publicités).
class DailymotionFeedScreen extends StatefulWidget {
  const DailymotionFeedScreen({super.key});
  @override
  State<DailymotionFeedScreen> createState() => _DailymotionFeedScreenState();
}

class _DailymotionFeedScreenState extends State<DailymotionFeedScreen> {
  final _dio = Dio(BaseOptions(
    baseUrl: apiBaseUrl,
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 45),
  ));
  final _pc = PageController();
  final List<_Dm> _items = [];
  int _page = 0;
  int _cur = 0;
  bool _loading = false;
  bool _more = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading || !_more) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await _dio.get('/api/dm/feed', queryParameters: {'page': _page + 1, 'lang': 'fr'});
      final j = Map<String, dynamic>.from(res.data as Map);
      final list = (j['items'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .map((e) => _Dm(e['id'] as String, (e['title'] ?? '') as String, (e['channel'] ?? '') as String, e['poster'] as String?))
          .toList();
      if (!mounted) return;
      setState(() {
        _items.addAll(list);
        _page += 1;
        _more = j['hasMore'] == true && list.isNotEmpty;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Connexion indisponible. Touchez pour réessayer.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, title: const Text('Dailymotion')),
      body: _items.isEmpty
          ? Center(
              child: _loading
                  ? const CircularProgressIndicator(color: kRed)
                  : TextButton(onPressed: _load, child: Text(_error ?? 'Aucune vidéo pour le moment.')),
            )
          : PageView.builder(
              scrollDirection: Axis.vertical,
              controller: _pc,
              itemCount: _items.length,
              onPageChanged: (i) {
                setState(() => _cur = i);
                if (i >= _items.length - 3) _load();
              },
              itemBuilder: (_, i) => _DmPage(video: _items[i], active: i == _cur),
            ),
    );
  }
}

class _DmPage extends StatelessWidget {
  const _DmPage({required this.video, required this.active});
  final _Dm video;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      Center(
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: active
              ? _DmPlayer(key: ValueKey(video.id), id: video.id)
              : (video.poster == null
                  ? Container(color: Colors.white10)
                  : CachedNetworkImage(imageUrl: video.poster!, fit: BoxFit.cover)),
        ),
      ),
      Positioned(
        left: 16,
        right: 16,
        bottom: 24,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(video.title, maxLines: 3, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(video.channel, style: const TextStyle(color: Colors.white60)),
            ]),
          ),
          IconButton(
            tooltip: 'Ouvrir dans Dailymotion',
            icon: const Icon(Icons.open_in_new),
            onPressed: () => launchUrl(Uri.parse('https://www.dailymotion.com/video/${video.id}'),
                mode: LaunchMode.externalApplication),
          ),
        ]),
      ),
      const Positioned(
        top: 8,
        left: 0,
        right: 0,
        child: Center(child: Icon(Icons.keyboard_arrow_up, color: Colors.white30)),
      ),
    ]);
  }
}

/// Lecteur officiel Dailymotion dans une WebView : lecture automatique.
/// La page « embed » refuse (« Forbidden ») d'être ouverte seule : on l'affiche donc dans un cadre (iframe)
/// d'une petite page qui a l'adresse de l'API de Flixbay comme origine, comme sur un vrai site.
class _DmPlayer extends StatefulWidget {
  const _DmPlayer({super.key, required this.id});
  final String id;
  @override
  State<_DmPlayer> createState() => _DmPlayerState();
}

class _DmPlayerState extends State<_DmPlayer> {
  late final WebViewController _c;

  @override
  void initState() {
    super.initState();
    _c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (r) {
          final u = Uri.tryParse(r.url);
          final dm = u != null && (u.host == 'dailymotion.com' || u.host.endsWith('.dailymotion.com'));
          final own = r.url.startsWith(apiBaseUrl) || r.url.startsWith('about:');
          // Les cadres internes (publicités) sont libres ; la page principale reste chez nous ou chez Dailymotion.
          return (!r.isMainFrame || dm || own) ? NavigationDecision.navigate : NavigationDecision.prevent;
        },
      ));
    final platform = _c.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(false);
    }
    final html = '<!DOCTYPE html><html><head><meta name="viewport" content="width=device-width, initial-scale=1">'
        '<meta name="referrer" content="strict-origin-when-cross-origin"><style>html,body{margin:0;height:100%;background:#000}'
        'iframe{border:0;width:100%;height:100%}</style></head><body>'
        '<iframe src="https://www.dailymotion.com/embed/video/${widget.id}?autoplay=1&amp;sharing-enable=false&amp;ui-logo=0" '
        'referrerpolicy="strict-origin-when-cross-origin" '
        'allow="autoplay; fullscreen; picture-in-picture; encrypted-media" allowfullscreen></iframe></body></html>';
    _c.loadHtmlString(html, baseUrl: apiBaseUrl);
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: _c);
}

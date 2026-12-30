import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/config.dart';
import '../core/downloads.dart';
import '../core/search_site.dart';
import '../core/theme.dart';
import '../features/subscription/access.dart';
import '../features/subscription/subscription_models.dart';
import '../models/title.dart';
import '../providers/data.dart';
import '../providers/session.dart';
import '../widgets/poster.dart';
import 'browser_screen.dart';
import 'comic_reader_screen.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});
  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

const _scopes = {
  'radio': ('Radio', Icons.radio),
  'tv': ('Television', Icons.live_tv),
  'peertube': ('PeerTube', Icons.movie_outlined),
  'youtube': ('YouTube', Icons.play_circle_outline),
  'music': ('Music', Icons.music_note),
};

const _tabs = {
  'youtube': 'Hot Videos',
  'peertube': 'Hot Movies',
  'music': 'Hot Music',
  'tv': 'Hot TV',
  'radio': 'Hot Radio',
};

final _dio = Dio(BaseOptions(baseUrl: apiBaseUrl));

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _field = TextEditingController();
  String? _scope; // null = recherche principale (site configuré)
  String _query = '';
  String _tab = 'youtube';
  Map? _site;
  Map _hot = {};
  Future<List<SearchHit>>? _results;
  InAppWebViewController? _web;
  late final Future<void> _ready;
  final _speech = SpeechToText();
  bool _listening = false;

  // Pilotage du site de recherche : résultats / épisodes réorganisés côté Flutter
  List<Map> _siteResults = [];
  List<Map> _siteEpisodes = [];
  String? _sitePageTitle;
  String? _mediaUrl;
  String? _mediaName;
  bool _siteBusy = false;
  int? _selectedResult;

  Options get _auth {
    final token = ref.read(sessionProvider)?.token;
    return Options(headers: {if (token != null) 'Authorization': 'Bearer $token'});
  }

  @override
  void initState() {
    super.initState();
    _ready = _loadSite();
    _loadHot();
  }

  @override
  void dispose() {
    _speech.cancel();
    _field.dispose();
    super.dispose();
  }

  Future<void> _loadSite() async {
    try {
      final r = await _dio.get('/api/search-site');
      _site = r.data['site'] as Map?;
    } catch (_) {}
  }

  Future<void> _loadHot() async {
    try {
      final r = await _dio.get('/api/home/mix', options: _auth);
      if (mounted) setState(() => _hot = r.data as Map);
    } catch (_) {}
  }

  Future<List<SearchHit>> _fetch(String q, String? scope) async {
    if (scope == null) return ref.read(apiProvider).searchAll(q.toLowerCase());
    if (scope == 'music') {
      final r = await _dio.get('/api/music/feed', queryParameters: {'q': q});
      return (r.data['items'] as List)
          .map((t) => SearchHit(
                id: 'm:${t['id']}',
                kind: 'audio',
                title: '${t['title']} — ${t['artist']}',
                poster: t['image'] as String?,
                note: '${t['license']}',
                free: true,
                downloadable: true,
                streamUrl: t['audio'] as String?,
                files: [
                  MediaFile.fromJson({'name': '${t['title']}.mp3', 'size': 0, 'url': t['download']})
                ],
              ))
          .toList();
    }
    final r = await _dio.get('/api/search/in',
        queryParameters: {'scope': scope, 'q': q}, options: _auth);
    return (r.data['hits'] as List).map((e) => SearchHit.fromJson(e)).toList();
  }

  Future<void> _submit() async {
    final q = _field.text.trim();
    if (q.length < 2) return;
    FocusScope.of(context).unfocus();
    await _ready;
    if (!mounted) return;
    setState(() {
      _query = q;
      _web = null;
      _siteResults = [];
      _siteEpisodes = [];
      _sitePageTitle = null;
      _mediaUrl = null;
      _mediaName = null;
      _selectedResult = null;
      _siteBusy = _scope == null && _site != null;
      _results = _scope == null && _site != null ? null : _fetch(q, _scope);
    });
  }

  void _stopped() {
    if (mounted) setState(() => _listening = false);
  }

  /// Recherche vocale : les mots s'écrivent dans la barre, puis la recherche se lance.
  Future<void> _mic() async {
    if (_listening) {
      await _speech.stop();
      _stopped();
      return;
    }
    final ok = await _speech.initialize(
      onStatus: (s) {
        if (s == 'done' || s == 'notListening') _stopped();
      },
      onError: (_) => _stopped(),
    );
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Micro indisponible. Autorisez-le dans les réglages du téléphone.')));
      return;
    }
    setState(() => _listening = true);
    await _speech.listen(onResult: (r) {
      if (!mounted) return;
      _field.text = r.recognizedWords;
      if (r.finalResult) {
        _stopped();
        _submit();
      }
    });
  }

  Future<void> _back() async {
    if (_web != null && await _web!.canGoBack()) {
      await _web!.goBack();
    } else if (_query.isNotEmpty && mounted) {
      setState(() {
        _query = '';
        _web = null;
        _field.clear();
      });
    } else if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final showSite = _query.isNotEmpty && _scope == null && _site != null;
    return PopScope(
      canPop: _query.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(children: [
            _bar(),
            if (_query.isNotEmpty) _chips(compact: true),
            Expanded(
              child: _query.isEmpty
                  ? _home()
                  : showSite
                      ? _siteSearch()
                      : _list(),
            ),
          ]),
        ),
      ),
    );
  }

  void _onSiteReport(Map report) {
    if (!mounted) return;
    final results = (report['results'] as List?)?.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() ?? [];
    final episodes = (report['episodes'] as List?)?.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() ?? [];
    setState(() {
      if (results.isNotEmpty) _siteResults = results;
      if (episodes.isNotEmpty) _siteEpisodes = episodes;
      final t = report['title'];
      if (t is String && t.isNotEmpty) _sitePageTitle = t;
      _siteBusy = false;
    });
  }

  void _onSiteMedia(String url, String? name) {
    if (!mounted) return;
    if (url == _mediaUrl) return;
    setState(() {
      _mediaUrl = url;
      _mediaName = name ?? _mediaName;
      _siteBusy = false;
    });
  }

  Future<void> _clickResult(int i) async {
    setState(() {
      _selectedResult = i;
      _siteEpisodes = [];
      _mediaUrl = null;
      _siteBusy = true;
    });
    await _web?.evaluateJavascript(source: 'window.fbClickResult && window.fbClickResult($i)');
  }

  Future<void> _clickEpisode(int n) async {
    setState(() {
      _mediaUrl = null;
      _siteBusy = true;
    });
    await _web?.evaluateJavascript(source: 'window.fbClickEpisode && window.fbClickEpisode($n)');
  }

  void _openMedia() {
    final url = _mediaUrl;
    if (url == null) return;
    final title = _mediaName ?? _sitePageTitle ?? _query;
    context.push('/player', extra: {
      'title': title,
      'source': url,
      'local': false,
      'poster': null,
    });
  }

  Widget _siteSearch() {
    final site = _site!;
    return Stack(children: [
      // Site caché : extraction + clics JS
      SitePage(
        'Recherche',
        searchUrlFor(site, _query),
        key: ValueKey('ctrl_$_query'),
        bare: true,
        hidden: true,
        control: true,
        scripts: siteScripts(site, _query),
        onCreated: (c) => _web = c,
        onReport: _onSiteReport,
        onMedia: _onSiteMedia,
      ),
      Column(children: [
        if (_siteBusy)
          const LinearProgressIndicator(minHeight: 2, color: kRed),
        if (_mediaUrl != null)
          Material(
            color: kSurface,
            child: ListTile(
              leading: const Icon(Icons.play_circle_fill, color: kRed, size: 36),
              title: Text(_mediaName ?? _sitePageTitle ?? 'Lire', maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: const Text('Ouvrir dans le lecteur Flixbay'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _openMedia,
            ),
          ),
        if (_siteEpisodes.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _sitePageTitle == null ? 'Épisodes' : 'Épisodes — $_sitePageTitle',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: _siteEpisodes.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final e = _siteEpisodes[i];
                final n = e['n'] is int ? e['n'] as int : int.tryParse('${e['n']}') ?? (i + 1);
                final label = '${e['label'] ?? n}';
                return ActionChip(
                  label: Text('$n', style: const TextStyle(fontWeight: FontWeight.bold)),
                  avatar: const Icon(Icons.play_arrow, size: 18),
                  onPressed: () => _clickEpisode(n),
                  tooltip: label,
                );
              },
            ),
          ),
          const Divider(height: 1),
        ],
        Expanded(
          child: _siteResults.isEmpty
              ? Center(
                  child: _siteBusy
                      ? const CircularProgressIndicator(color: kRed)
                      : const Text(
                          'Aucun résultat extrait.\nLe site peut encore charger.',
                          textAlign: TextAlign.center,
                        ),
                )
              : ListView.builder(
                  itemCount: _siteResults.length,
                  itemBuilder: (_, i) {
                    final r = _siteResults[i];
                    final title = '${r['title'] ?? ''}';
                    final poster = r['poster'] as String?;
                    final selected = _selectedResult == i;
                    return ListTile(
                      selected: selected,
                      selectedTileColor: kRed.withValues(alpha: 0.15),
                      leading: poster == null || poster.isEmpty
                          ? const SizedBox(width: 48, height: 64, child: ColoredBox(color: kSurface, child: Icon(Icons.movie)))
                          : ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: CachedNetworkImage(
                                imageUrl: poster,
                                width: 48,
                                height: 64,
                                fit: BoxFit.cover,
                                errorWidget: (_, __, ___) => const SizedBox(width: 48, height: 64, child: ColoredBox(color: kSurface)),
                              ),
                            ),
                      title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _clickResult(i),
                    );
                  },
                ),
        ),
      ]),
    ]);
  }

  Widget _bar() => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
        child: Row(children: [
          IconButton(icon: const Icon(Icons.arrow_back_ios_new), onPressed: _back),
          Expanded(
            child: TextField(
              controller: _field,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                hintText: 'Movies, TV shows, people',
                filled: true,
                fillColor: kSurface,
                isDense: true,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: TextButton(
                    onPressed: _submit,
                    child: const Text('Search', style: TextStyle(color: Colors.greenAccent))),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Recherche vocale',
            icon: Icon(_listening ? Icons.stop_circle : Icons.mic,
                color: _listening ? kRed : null),
            onPressed: _mic,
          ),
        ]),
      );

  Widget _chips({bool compact = false}) {
    final chips = [
      for (final s in _scopes.entries)
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
            avatar: Icon(s.value.$2, size: 18),
            label: Text(s.value.$1),
            selected: _scope == s.key,
            showCheckmark: false,
            selectedColor: kRed,
            // Toucher de nouveau la puce revient à la recherche principale
            onSelected: (on) {
              setState(() => _scope = on ? s.key : null);
              if (_query.isNotEmpty) _submit();
            },
          ),
        ),
    ];
    return compact
        ? SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: chips))
        : Wrap(runSpacing: 4, children: chips);
  }

  Widget _home() {
    final items = (_hot[_tab] as List?) ?? const [];
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Text('🔥 Where do you want to search?',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      const SizedBox(height: 12),
      _chips(),
      const SizedBox(height: 16),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final t in _tabs.entries)
            TextButton(
              onPressed: () => setState(() => _tab = t.key),
              child: Text(t.value,
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: _tab == t.key ? Colors.white : Colors.white38,
                      decoration: _tab == t.key ? TextDecoration.underline : null)),
            ),
        ]),
      ),
      if (items.isEmpty)
        const Padding(
            padding: EdgeInsets.all(24), child: Center(child: Text('Rien pour le moment'))),
      for (var i = 0; i < items.length; i++) _hotRow(i, items[i] as Map),
    ]);
  }

  Widget _hotRow(int i, Map m) => ListTile(
        contentPadding: EdgeInsets.zero,
        onTap: () => _openHot(m),
        leading: Stack(children: [
          SizedBox(
            width: 60,
            height: 56,
            child: m['image'] == null
                ? const ColoredBox(color: kSurface, child: Icon(Icons.play_arrow))
                : CachedNetworkImage(
                    imageUrl: '${m['image']}',
                    cacheManager: flixbayImageCache,
                    memCacheWidth: 200,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => const ColoredBox(color: kSurface)),
          ),
          Container(
              color: kRed,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text('${i + 1}', style: const TextStyle(fontSize: 11))),
        ]),
        title: Text('${m['title']}', maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('${m['subtitle'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis),
      );

  Future<void> _openHot(Map m) async {
    final kind = m['kind'];
    if (kind == 'youtube') {
      context.push('/yt/${m['ref']}');
      return;
    }
    final need = kind == 'tv'
        ? ContentType.tv
        : kind == 'radio'
            ? ContentType.radio
            : kind == 'pt'
                ? ContentType.video
                : null;
    if (need != null && !await ensureAccess(context, ref, need)) return;
    if (!mounted) return;
    if (m['ref'] == null) {
      _loadHot();
      return;
    }
    if (kind == 'radio' || kind == 'music') {
      context.push('/audio', extra: {
        'title': m['title'],
        'url': m['ref'],
        'isLive': kind == 'radio',
        'subtitle': m['subtitle'],
      });
    } else {
      context.push('/player',
          extra: {'title': m['title'], 'source': m['ref'], 'local': false, 'poster': m['image']});
    }
  }

  Widget _list() => FutureBuilder<List<SearchHit>>(
        future: _results,
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator(color: kRed));
          }
          if (s.hasError) return const Center(child: Text('Recherche impossible'));
          final hits = s.data ?? const <SearchHit>[];
          if (hits.isEmpty) return const Center(child: Text('Aucun résultat'));
          return ListView.builder(
            itemCount: hits.length,
            itemBuilder: (_, i) => _HitRow(hits[i]),
          );
        },
      );
}

class _HitRow extends ConsumerWidget {
  const _HitRow(this.hit);
  final SearchHit hit;

  IconData get _icon {
    switch (hit.kind) {
      case 'audio':
      case 'podcast':
        return Icons.headphones;
      case 'radio':
        return Icons.radio;
      case 'tv':
        return Icons.live_tv;
      case 'catalog':
        return Icons.movie_outlined;
      case 'comic':
      case 'webtoon':
        return Icons.menu_book;
      default:
        return Icons.play_circle_outline;
    }
  }

  /// Droit nécessaire pour ouvrir ce résultat (null = libre).
  ContentType? get _required {
    switch (hit.kind) {
      case 'catalog':
      case 'audio':
      case 'podcast':
        return null;
      case 'radio':
        return ContentType.radio;
      case 'tv':
        return ContentType.tv;
      case 'webtoon':
        return ContentType.webtoon;
      case 'comic':
        return ContentType.comic;
      default:
        return hit.free ? null : ContentType.video;
    }
  }

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    if (hit.isCatalog) {
      context.push('/title/${hit.id}');
      return;
    }
    final need = _required;
    if (need != null && !await ensureAccess(context, ref, need)) return;
    if (!context.mounted) return;
    if (hit.kind == 'comic' || hit.kind == 'webtoon') {
      openComicHit(context, hit);
      return;
    }
    if (hit.youtubeId != null) {
      context.push('/yt/${hit.youtubeId}');
      return;
    }
    if (hit.externalUrl != null) {
      await launchUrl(Uri.parse(hit.externalUrl!), mode: LaunchMode.externalApplication);
      return;
    }
    final url = hit.streamUrl ?? (hit.files.isNotEmpty ? hit.files.first.url : null);
    if (url != null) {
      if (hit.kind == 'radio' || hit.kind == 'podcast' || hit.kind == 'audio') {
        context.push('/audio', extra: {
          'title': hit.title,
          'url': url,
          'isLive': hit.kind == 'radio',
          'subtitle': hit.note,
        });
        return;
      }
      context.push('/player', extra: {
        'title': hit.title,
        'source': url,
        'local': false,
        'poster': hit.poster,
      });
    } else if (hit.detailId != null) {
      context.push('/title/${hit.detailId}');
    }
  }

  void _snack(BuildContext context, String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _download(BuildContext context, WidgetRef ref) async {
    // Webtoon / BD : réservés Premium ; autres contenus : téléchargement Standard ou Premium.
    final need = hit.kind == 'webtoon'
        ? ContentType.webtoon
        : hit.kind == 'comic'
            ? ContentType.comic
            : ContentType.download;
    if (!hit.free && !await ensureAccess(context, ref, need)) return;
    if (!context.mounted) return;
    // Webtoon sans fichier : on télécharge directement les pages
    if (hit.pages.isNotEmpty && hit.files.isEmpty) {
      ref.read(downloadsProvider.notifier).start(DownloadItem(
            id: '${hit.id}::pages',
            title: hit.title,
            url: hit.pages.first,
            fileName: '${hit.id}_pages'.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_'),
            poster: hit.poster,
            pages: hit.pages,
          ));
      _snack(context, 'Téléchargement lancé. Suivez-le dans « Ma liste ».');
      return;
    }
    var files = hit.files;
    if (files.isEmpty && hit.detailId != null) {
      try {
        files = (await ref.read(apiProvider).detail(hit.detailId!)).files;
      } catch (_) {}
    }
    if (!context.mounted) return;
    if (files.isEmpty) {
      _snack(context, 'Téléchargement indisponible pour ce contenu.');
      return;
    }
    final file = await showDialog<MediaFile>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Télécharger'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(hit.title, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 8),
          const Text('Choisissez la taille. Cela consommera de la data mobile hors Wi-Fi.',
              style: TextStyle(fontSize: 12, color: Colors.white70)),
          const SizedBox(height: 8),
          for (final f in files)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.download, color: kRed),
              title: Text(f.size > 0 ? f.sizeLabel : 'Taille inconnue'),
              onTap: () => Navigator.pop(ctx, f),
            ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
        ],
      ),
    );
    if (file == null) return;
    final safe = '${hit.id}_${file.name}'.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    ref.read(downloadsProvider.notifier).start(DownloadItem(
          id: '${hit.id}::${file.name}',
          title: hit.title,
          url: file.url,
          fileName: safe,
          totalBytes: file.size,
          poster: hit.poster,
        ));
    if (context.mounted) {
      _snack(context, 'Téléchargement lancé. Suivez-le dans « Ma liste ».');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subtitle = [if (hit.year.isNotEmpty) hit.year, if (hit.note.isNotEmpty) hit.note].join(' • ');
    return InkWell(
      onTap: () => _open(context, ref),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: 56,
              height: 80,
              child: hit.poster == null
                  ? Container(color: kSurface, child: Icon(_icon))
                  : CachedNetworkImage(
                      imageUrl: hit.poster!,
                      cacheManager: flixbayImageCache,
                      memCacheWidth: 200,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => Container(color: kSurface, child: Icon(_icon)),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(hit.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Colors.white60)),
              ],
            ]),
          ),
          const SizedBox(width: 8),
          if (hit.downloadable)
            IconButton.filled(
              tooltip: 'Télécharger',
              style: IconButton.styleFrom(backgroundColor: kRed),
              onPressed: () => _download(context, ref),
              icon: const Icon(Icons.download, color: Colors.white),
            )
          else if (hit.externalUrl != null)
            IconButton.filled(
              tooltip: 'Ouvrir dans Telegram',
              style: IconButton.styleFrom(backgroundColor: kRed),
              onPressed: () => launchUrl(Uri.parse(hit.externalUrl!), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.download, color: Colors.white),
            )
          else
            Icon(hit.isCatalog ? Icons.chevron_right : _icon, color: Colors.white54),
        ]),
      ),
    );
  }
}

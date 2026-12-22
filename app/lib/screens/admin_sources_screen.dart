import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/admin_api.dart';
import '../core/theme.dart';

/// Types dont la valeur est une adresse saisie à la main : le protocole doit être autorisé ci-dessous.
const Set<String> _urlTypes = {'direct_link', 'live_tv', 'live_radio'};

/// Types dont le flux est lu par le serveur : adresse https uniquement.
const Set<String> _httpsOnlyTypes = {'rss', 'partner_feed', 'web_page', 'catalog_api', 'custom_api', 'moviebox'};

const Map<String, String> _authLabels = {
  'auto': 'Détecter automatiquement',
  'none': 'Aucune (accès libre)',
  'bearer': 'Jeton Bearer',
  'basic': 'Basic (utilisateur:mot de passe)',
  'header': 'En-tête personnalisé',
  'prefix': 'En-tête avec préfixe (ex. Token xxx)',
  'query': 'Paramètre dans le lien',
  'cookie': 'Cookie',
};
const Map<String, String> _bodyLabels = {
  'json': 'JSON',
  'graphql': 'GraphQL',
  'form': 'Formulaire',
  'text': 'Texte',
  'xml': 'XML',
};
const Map<String, String> _formatLabels = {
  'auto': 'Automatique',
  'json': 'JSON',
  'ndjson': 'JSON ligne par ligne',
  'xml': 'XML / RSS / Atom',
  'csv': 'CSV / TSV',
  'm3u': 'Playlist M3U',
};
const Map<String, String> _kindLabels = {
  '': 'Détecter',
  'video': 'Vidéo',
  'audio': 'Audio',
  'podcast': 'Podcast',
  'comic': 'BD',
  'webtoon': 'Webtoon',
  'radio': 'Radio',
  'tv': 'TV',
  'series': 'Série',
};
/// Champs du schéma de la réponse : clé envoyée au serveur → libellé.
const Map<String, String> _mapFields = {
  'title': 'Titre',
  'id': 'Identifiant',
  'stream': 'Lien de lecture',
  'file': 'Lien de téléchargement',
  'files': 'Liste de fichiers',
  'pages': 'Pages (BD)',
  'poster': 'Image',
  'year': 'Année ou date',
  'description': 'Description',
  'kind': 'Type de contenu',
  'license': 'Licence',
};

enum _Filter { all, active, off, error, untested }

const Map<_Filter, String> _filterLabels = {
  _Filter.all: 'Toutes',
  _Filter.active: 'Actives',
  _Filter.off: 'Désactivées',
  _Filter.error: 'En erreur',
  _Filter.untested: 'Jamais testées',
};

/// Icône selon le type de source.
IconData _iconFor(String type) {
  switch (type) {
    case 'live_tv':
      return Icons.tv;
    case 'live_radio':
    case 'radio':
      return Icons.radio;
    case 'rss':
    case 'series_feed':
      return Icons.podcasts;
    case 'youtube':
    case 'youtube_search':
    case 'youtube_scraper':
      return Icons.smart_display;
    case 'telegram':
      return Icons.send;
    case 'direct_link':
      return Icons.link;
    case 'web_page':
      return Icons.language;
    case 'catalog_api':
    case 'custom_api':
    case 'partner_feed':
      return Icons.api;
    case 'internet_archive':
    case 'internet_archive_comics':
    case 'wikimedia_commons':
      return Icons.account_balance;
    case 'jamendo':
      return Icons.music_note;
    case 'adult_tv':
      return Icons.eighteen_up_rating;
    case 'moviebox':
      return Icons.movie;
    default:
      return Icons.source;
  }
}

/// Couleur stable par type (même type = même couleur à chaque ouverture).
Color _colorFor(String type) {
  const palette = [
    Color(0xFFE5484D), Color(0xFFF76B15), Color(0xFFF5A524), Color(0xFF30A46C),
    Color(0xFF12A594), Color(0xFF3E9BFF), Color(0xFF6E56CF), Color(0xFFD6409F),
  ];
  var h = 0;
  for (final c in type.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return palette[h % palette.length];
}

String _two(int n) => n.toString().padLeft(2, '0');

/// Liste et gestion des sources officielles interrogées par la recherche.
class AdminSourcesScreen extends ConsumerStatefulWidget {
  const AdminSourcesScreen({super.key});
  @override
  ConsumerState<AdminSourcesScreen> createState() => _AdminSourcesScreenState();
}

class _AdminSourcesScreenState extends ConsumerState<AdminSourcesScreen> {
  List<Map<String, dynamic>> _sources = [];
  List<Map<String, dynamic>> _types = [];
  bool _loading = true;
  String? _error;

  _Filter _filter = _Filter.all;
  String? _typeFilter;
  String _query = '';
  final _search = TextEditingController();
  final _scroll = ScrollController();
  double _lastOffset = 0;
  bool _extended = true;

  final Set<String> _testing = {};
  final Set<String> _open = {};
  bool _bulk = false;
  int _bulkDone = 0;
  int _bulkTotal = 0;

  AdminApi? get _api => ref.read(adminApiProvider);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _onScroll() {
    final o = _scroll.offset;
    final ext = o < 80 || o < _lastOffset;
    _lastOffset = o;
    if (ext != _extended) setState(() => _extended = ext);
  }

  Future<void> _load({bool silent = false}) async {
    final api = _api;
    if (api == null) {
      setState(() {
        _loading = false;
        _error = 'Vous n’êtes pas connecté.';
      });
      return;
    }
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final r = await Future.wait([api.sources(), api.types()]);
      if (!mounted) return;
      setState(() {
        _sources = r[0];
        _types = r[1];
        _loading = false;
        _error = null;
      });
    } on AdminError catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Chargement impossible.';
        });
      }
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m), behavior: SnackBarBehavior.floating));
  }

  String _typeLabel(String key) {
    for (final t in _types) {
      if (t['key'] == key) return t['label'] as String;
    }
    return key;
  }

  /// 0 = jamais testée, 1 = OK, 2 = en erreur
  int _status(Map<String, dynamic> s) {
    final t = s['lastTest'];
    if (t is! Map) return 0;
    return t['ok'] == true ? 1 : 2;
  }

  String _protocols(Map<String, dynamic> s) {
    final p = <String>['HTTPS'];
    if (s['allowHttp'] == true) p.add('HTTP');
    if (s['allowFtp'] == true) p.add('FTP');
    if (s['allowRtmp'] == true) p.add('RTMP');
    if (s['allowRtsp'] == true) p.add('RTSP');
    return p.join(' · ');
  }

  List<Map<String, dynamic>> get _visible {
    final q = _query.trim().toLowerCase();
    return _sources.where((s) {
      final on = s['enabled'] == true;
      final st = _status(s);
      switch (_filter) {
        case _Filter.active:
          if (!on) return false;
          break;
        case _Filter.off:
          if (on) return false;
          break;
        case _Filter.error:
          if (st != 2) return false;
          break;
        case _Filter.untested:
          if (st != 0) return false;
          break;
        case _Filter.all:
          break;
      }
      if (_typeFilter != null && s['type'] != _typeFilter) return false;
      if (q.isEmpty) return true;
      return '${s['name']} ${_typeLabel(s['type'] as String)} ${s['value']}'.toLowerCase().contains(q);
    }).toList();
  }

  int _count(_Filter f) => _sources.where((s) {
        final on = s['enabled'] == true;
        final st = _status(s);
        switch (f) {
          case _Filter.all:
            return true;
          case _Filter.active:
            return on;
          case _Filter.off:
            return !on;
          case _Filter.error:
            return st == 2;
          case _Filter.untested:
            return st == 0;
        }
      }).length;

  Future<void> _toggle(Map<String, dynamic> s, bool v) async {
    HapticFeedback.selectionClick();
    final prev = s['enabled'];
    setState(() => s['enabled'] = v);
    try {
      await _api!.update(s['id'] as String, {'enabled': v});
    } on AdminError catch (e) {
      if (mounted) setState(() => s['enabled'] = prev);
      _snack(e.message);
    } catch (_) {
      if (mounted) setState(() => s['enabled'] = prev);
      _snack('Connexion impossible. Réessayez.');
    }
  }

  Future<void> _test(Map<String, dynamic> s, {bool quiet = false}) async {
    final id = s['id'] as String;
    if (_testing.contains(id)) return;
    setState(() => _testing.add(id));
    try {
      final r = await _api!.test(id);
      if (!mounted) return;
      setState(() => s['lastTest'] = r);
      if (!quiet) {
        HapticFeedback.lightImpact();
        _snack(r['ok'] == true
            ? '${s['name']} : ${r['count']} résultat(s)'
            : '${s['name']} : ${r['message']}');
      }
    } on AdminError catch (e) {
      if (!quiet) _snack(e.message);
    } catch (_) {
      if (!quiet) _snack('Connexion impossible. Réessayez.');
    } finally {
      if (mounted) setState(() => _testing.remove(id));
    }
  }

  /// Teste les sources actives de la liste affichée, 3 à la fois.
  Future<void> _testAll() async {
    final list = _visible.where((s) => s['enabled'] == true).toList();
    if (list.isEmpty || _bulk) {
      if (list.isEmpty) _snack('Aucune source active à tester dans cette liste.');
      return;
    }
    setState(() {
      _bulk = true;
      _bulkDone = 0;
      _bulkTotal = list.length;
    });
    for (var i = 0; i < list.length; i += 3) {
      await Future.wait(list.skip(i).take(3).map((s) async {
        await _test(s, quiet: true);
        if (mounted) setState(() => _bulkDone++);
      }));
      if (!mounted) return;
    }
    setState(() => _bulk = false);
    HapticFeedback.mediumImpact();
    final bad = list.where((s) => _status(s) == 2).length;
    _snack(bad == 0
        ? 'Tout fonctionne : ${list.length} source(s) testée(s).'
        : '$bad source(s) en erreur sur ${list.length}.');
  }

  /// Confirme puis supprime côté serveur (utilisé par le bouton et par le glissement).
  Future<bool> _confirmDelete(Map<String, dynamic> s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer cette source ?'),
        content: Text('« ${s['name']} » ne sera plus interrogée par la recherche.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Supprimer')),
        ],
      ),
    );
    if (ok != true) return false;
    try {
      await _api!.remove(s['id'] as String);
      HapticFeedback.mediumImpact();
      return true;
    } on AdminError catch (e) {
      _snack(e.message);
      return false;
    } catch (_) {
      _snack('Connexion impossible. Réessayez.');
      return false;
    }
  }

  Future<void> _openForm({Map<String, dynamic>? initial}) async {
    final api = _api;
    if (api == null) return;
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _SourceForm(api: api, types: _types, initial: initial),
    );
    if (done == true) {
      HapticFeedback.lightImpact();
      _load(silent: true);
    }
  }

  // ---------- Éléments d'interface ----------

  Widget _banner() {
    Widget stat(int n, String label, IconData icon) => Expanded(
          child: Column(children: [
            Icon(icon, size: 18, color: Colors.white70),
            const SizedBox(height: 4),
            TweenAnimationBuilder<int>(
              tween: IntTween(begin: 0, end: n),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) =>
                  Text('$v', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            ),
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.white70)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      decoration: BoxDecoration(gradient: kBrandGradient, borderRadius: BorderRadius.circular(18)),
      child: Row(children: [
        stat(_sources.length, 'Sources', Icons.hub),
        stat(_count(_Filter.active), 'Actives', Icons.bolt),
        stat(_count(_Filter.error), 'En erreur', Icons.error_outline),
      ]),
    );
  }

  Widget _header() {
    final present = <String>{for (final s in _sources) s['type'] as String}.toList()..sort();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _banner(),
      const SizedBox(height: 12),
      TextField(
        controller: _search,
        onChanged: (v) => setState(() => _query = v),
        decoration: InputDecoration(
          hintText: 'Rechercher une source, un type, un lien…',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    _search.clear();
                    setState(() => _query = '');
                  },
                ),
          filled: true,
          fillColor: kSurface,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        ),
      ),
      const SizedBox(height: 8),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final f in _Filter.values)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                selected: _filter == f,
                selectedColor: kDeepRed,
                label: Text('${_filterLabels[f]} · ${_count(f)}'),
                onSelected: (_) {
                  HapticFeedback.selectionClick();
                  setState(() => _filter = f);
                },
              ),
            ),
        ]),
      ),
      if (present.length > 1)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final t in present)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: FilterChip(
                  avatar: Icon(_iconFor(t), size: 16, color: _colorFor(t)),
                  selected: _typeFilter == t,
                  label: Text(_typeLabel(t)),
                  onSelected: (v) {
                    HapticFeedback.selectionClick();
                    setState(() => _typeFilter = v ? t : null);
                  },
                ),
              ),
          ]),
        ),
      const SizedBox(height: 6),
    ]);
  }

  Widget _details(Map<String, dynamic> s, Color color) {
    final t = s['lastTest'];
    final testOk = t is Map && t['ok'] == true;
    final cfg = s['config'];
    final exts = s['allowedExtensions'];
    final value = (s['value'] ?? '') as String;
    String when = '';
    if (t is Map) {
      final d = DateTime.tryParse('${t['at']}')?.toLocal();
      if (d != null) when = ' à ${_two(d.hour)}:${_two(d.minute)}';
    }
    Widget line(String text, {Color c = Colors.white60}) =>
        Padding(padding: const EdgeInsets.only(top: 3), child: Text(text, style: TextStyle(fontSize: 12, color: c)));
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Divider(height: 14),
        if (value.isNotEmpty)
          Row(children: [
            Expanded(child: SelectableText(value, style: const TextStyle(fontSize: 12, color: Colors.white70))),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.copy, size: 16),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: value));
                HapticFeedback.selectionClick();
                _snack('Lien copié');
              },
            ),
          ]),
        if (((s['license'] ?? '') as String).isNotEmpty) line('Licence : ${s['license']}'),
        line('Protocoles : ${_protocols(s)}'),
        if (exts is List && exts.isNotEmpty) line('Extensions : ${exts.join(', ')}'),
        if (s['downloadable'] == true) line('Téléchargement autorisé', c: Colors.greenAccent),
        if (cfg is Map) ...[
          line('Authentification : ${_authLabels['${cfg['auth']}'] ?? cfg['auth']}'),
          if (cfg['hasSecret'] == true) line('Clé : ${cfg['secretHint']}'),
          if (cfg['envMissing'] == true)
            line('La variable ${cfg['secretEnv']} n’existe pas encore sur Render', c: Colors.orangeAccent),
        ],
        if (t is Map)
          line(
            testOk ? 'Dernier test$when : OK (${t['count']} résultats)' : 'Dernier test$when : ${t['message']}',
            c: testOk ? Colors.greenAccent : Colors.redAccent,
          ),
        const SizedBox(height: 4),
        Wrap(spacing: 4, children: [
          TextButton.icon(
            onPressed: () => _test(s),
            icon: const Icon(Icons.network_check, size: 18),
            label: const Text('Tester'),
          ),
          if (s['type'] == 'custom_api')
            TextButton.icon(
              onPressed: () => _openForm(initial: s),
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Modifier'),
            ),
          TextButton.icon(
            onPressed: () async {
              if (await _confirmDelete(s) && mounted) {
                setState(() => _sources.removeWhere((x) => x['id'] == s['id']));
              }
            },
            icon: const Icon(Icons.delete_outline, size: 18),
            label: const Text('Supprimer'),
          ),
        ]),
      ]),
    );
  }

  Widget _card(Map<String, dynamic> s, int i) {
    final id = s['id'] as String;
    final on = s['enabled'] == true;
    final st = _status(s);
    final type = s['type'] as String;
    final color = _colorFor(type);
    final open = _open.contains(id);
    final testing = _testing.contains(id);
    final dot = !on ? Colors.white24 : st == 1 ? Colors.greenAccent : st == 2 ? Colors.redAccent : Colors.amberAccent;

    final body = AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      margin: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: open ? color.withOpacity(.7) : Colors.white10),
      ),
      child: Column(children: [
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => open ? _open.remove(id) : _open.add(id));
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
            child: Row(children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withOpacity(on ? .2 : .08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(_iconFor(type), color: on ? color : Colors.white30),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s['name'] as String,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: on ? Colors.white : Colors.white54)),
                  const SizedBox(height: 2),
                  Text(_typeLabel(type),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: Colors.white60)),
                ]),
              ),
              SizedBox(
                width: 22,
                height: 22,
                child: Center(
                  child: testing
                      ? const SizedBox(
                          width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: kRed))
                      : AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                        ),
                ),
              ),
              Switch(value: on, onChanged: (v) => _toggle(s, v)),
            ]),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: open ? _details(s, color) : const SizedBox(width: double.infinity),
        ),
      ]),
    );

    return TweenAnimationBuilder<double>(
      key: ValueKey('anim-$id'),
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 260 + (i < 10 ? i * 40 : 0)),
      curve: Curves.easeOutCubic,
      builder: (_, v, child) =>
          Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * 16), child: child)),
      child: Dismissible(
        key: ValueKey('dis-$id'),
        direction: DismissDirection.endToStart,
        confirmDismiss: (_) => _confirmDelete(s),
        onDismissed: (_) => setState(() => _sources.removeWhere((x) => x['id'] == id)),
        background: Container(
          margin: const EdgeInsets.symmetric(vertical: 5),
          padding: const EdgeInsets.only(right: 20),
          alignment: Alignment.centerRight,
          decoration: BoxDecoration(color: kDeepRed, borderRadius: BorderRadius.circular(16)),
          child: const Icon(Icons.delete_outline, color: Colors.white),
        ),
        child: body,
      ),
    );
  }

  Widget _empty(bool none) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
        child: Column(children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: .6, end: 1),
            duration: const Duration(milliseconds: 500),
            curve: Curves.elasticOut,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: Icon(none ? Icons.add_link : Icons.search_off, size: 56, color: Colors.white30),
          ),
          const SizedBox(height: 12),
          Text(
            none
                ? 'Aucune source pour le moment.\nAppuyez sur « Ajouter » : lien direct, chaîne TV, radio, podcast RSS, API avec clé…'
                : 'Aucune source ne correspond à ce filtre.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70),
          ),
          if (!none)
            TextButton(
              onPressed: () {
                _search.clear();
                setState(() {
                  _query = '';
                  _filter = _Filter.all;
                  _typeFilter = null;
                });
              },
              child: const Text('Effacer les filtres'),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final list = _visible;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sources de contenu'),
        actions: [
          IconButton(
            tooltip: 'Tester les sources actives affichées',
            onPressed: _bulk ? null : _testAll,
            icon: _bulk
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: kRed))
                : const Icon(Icons.speed),
          ),
          IconButton(tooltip: 'Actualiser', onPressed: () => _load(), icon: const Icon(Icons.refresh)),
        ],
        bottom: _bulk
            ? PreferredSize(
                preferredSize: const Size.fromHeight(3),
                child: LinearProgressIndicator(
                  value: _bulkTotal == 0 ? null : _bulkDone / _bulkTotal,
                  color: kRed,
                  backgroundColor: Colors.white10,
                ),
              )
            : null,
      ),
      floatingActionButton: _loading || _error != null
          ? null
          : FloatingActionButton.extended(
              backgroundColor: kRed,
              isExtended: _extended,
              onPressed: () => _openForm(),
              icon: const Icon(Icons.add),
              label: const Text('Ajouter'),
            ),
      body: () {
        if (_loading) return const Center(child: CircularProgressIndicator(color: kRed));
        if (_error != null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(_error!, textAlign: TextAlign.center),
                TextButton(onPressed: () => _load(), child: const Text('Réessayer')),
              ]),
            ),
          );
        }
        return RefreshIndicator(
          color: kRed,
          onRefresh: () => _load(silent: true),
          child: ListView.builder(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
            itemCount: list.length + 1 + (list.isEmpty ? 1 : 0),
            itemBuilder: (_, i) {
              if (i == 0) return _header();
              if (list.isEmpty) return _empty(_sources.isEmpty);
              return _card(list[i - 1], i - 1);
            },
          ),
        );
      }(),
    );
  }
}

class _SourceForm extends StatefulWidget {
  const _SourceForm({required this.api, required this.types, this.initial});
  final AdminApi api;
  final List<Map<String, dynamic>> types;
  final Map<String, dynamic>? initial;

  @override
  State<_SourceForm> createState() => _SourceFormState();
}

class _SourceFormState extends State<_SourceForm> {
  final _name = TextEditingController();
  final _value = TextEditingController();
  final _license = TextEditingController();
  final _proof = TextEditingController();
  final _extensions = TextEditingController();
  String? _type;
  bool _download = true; // autorisé par défaut
  bool _allowHttp = false;
  bool _allowFtp = false;
  bool _allowRtmp = false;
  bool _allowRtsp = false;
  bool _busy = false;
  String? _error;

  // API personnalisée : authentification, requête et schéma de la réponse
  final _secret = TextEditingController();
  final _secretEnv = TextEditingController();
  final _authName = TextEditingController();
  final _authPrefix = TextEditingController();
  final _headers = TextEditingController();
  final _body = TextEditingController();
  final _listPath = TextEditingController();
  final _pageParam = TextEditingController();
  final Map<String, TextEditingController> _map = {
    for (final k in _mapFields.keys) k: TextEditingController(),
  };
  String _auth = 'auto';
  String _method = 'GET';
  String _bodyType = 'json';
  String _format = 'auto';
  String _defaultKind = '';
  int _pages = 1;
  bool _probing = false;
  String? _probeInfo;
  String _secretHint = '';

  bool get _isCustom => _type == 'custom_api';

  @override
  void initState() {
    super.initState();
    final s = widget.initial;
    if (s == null) return;
    String g(dynamic v) => v == null ? '' : '$v';
    _type = g(s['type']);
    _name.text = g(s['name']);
    _value.text = g(s['value']);
    _license.text = g(s['license']);
    _proof.text = g(s['proofUrl']);
    _download = s['downloadable'] == true;
    _allowHttp = s['allowHttp'] == true;
    _allowFtp = s['allowFtp'] == true;
    _allowRtmp = s['allowRtmp'] == true;
    _allowRtsp = s['allowRtsp'] == true;
    final ex = s['allowedExtensions'];
    if (ex is List) _extensions.text = ex.join(', ');
    final c = s['config'];
    if (c is Map) {
      _auth = _authLabels.containsKey(g(c['auth'])) ? g(c['auth']) : 'none';
      _authName.text = g(c['authName']);
      _authPrefix.text = g(c['authPrefix']);
      _secretEnv.text = g(c['secretEnv']);
      _method = ['GET', 'POST', 'PUT', 'PATCH'].contains(g(c['method'])) ? g(c['method']) : 'GET';
      _headers.text = g(c['headers']);
      _bodyType = _bodyLabels.containsKey(g(c['bodyType'])) ? g(c['bodyType']) : 'json';
      _body.text = g(c['body']);
      _format = _formatLabels.containsKey(g(c['format'])) ? g(c['format']) : 'auto';
      _listPath.text = g(c['listPath']);
      _defaultKind = _kindLabels.containsKey(g(c['defaultKind'])) ? g(c['defaultKind']) : '';
      _pageParam.text = g(c['pageParam']);
      _pages = (c['pages'] is int ? c['pages'] as int : 1).clamp(1, 5).toInt();
      _secretHint = c['hasSecret'] == true && g(c['secretEnv']).isEmpty ? g(c['secretHint']) : '';
      final m = c['map'];
      if (m is Map) {
        m.forEach((k, v) => _map[g(k)]?.text = g(v));
      }
    }
  }

  Map<String, dynamic> _config() => {
        'method': _method,
        'auth': _auth,
        'authName': _authName.text.trim(),
        'authPrefix': _authPrefix.text.trim(),
        'secret': _secret.text.trim(),
        'secretEnv': _secretEnv.text.trim(),
        'headers': _headers.text,
        'bodyType': _bodyType,
        'body': _body.text,
        'format': _format,
        'listPath': _listPath.text.trim(),
        'map': {
          for (final e in _map.entries)
            if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
        },
        'defaultKind': _defaultKind,
        'pageParam': _pageParam.text.trim(),
        'pages': _pages,
      };

  /// Essaie l'accès avec la clé saisie, lit la réponse et remplit le schéma automatiquement.
  Future<void> _detect() async {
    final problem = _checkScheme(_value.text.trim(), httpsOnly: true);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _probing = true;
      _error = null;
      _probeInfo = null;
    });
    try {
      final r = await widget.api.probe({
        'value': _value.text.trim(),
        'config': _config(),
        if (widget.initial != null) 'id': widget.initial!['id'],
      });
      if (!mounted) return;
      if (r['ok'] == true) {
        setState(() {
          final a = '${r['auth'] ?? 'none'}';
          if (_authLabels.containsKey(a)) _auth = a;
          _authName.text = '${r['authName'] ?? ''}';
          _listPath.text = '${r['listPath'] ?? ''}';
          final m = r['map'];
          if (m is Map) {
            m.forEach((k, v) {
              final c = _map['$k'];
              if (c != null && c.text.trim().isEmpty) c.text = '$v';
            });
          }
          _probeInfo =
              'Accès valide : ${_authLabels[_auth]}. ${r['count']} élément(s) lus, format ${'${r['format']}'.toUpperCase()}. Schéma rempli ci-dessous, vous pouvez le corriger.';
        });
      } else {
        final att = (r['attempts'] is List)
            ? (r['attempts'] as List).take(4).map((e) => '${e['label']} : ${e['status']}').join(' · ')
            : '';
        setState(() => _error = 'Aucune méthode d’accès n’a fonctionné. $att');
      }
    } on AdminError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Connexion impossible. Réessayez.');
    } finally {
      if (mounted) setState(() => _probing = false);
    }
  }

  Widget _tf(TextEditingController c, String label,
          {String? hint, String? helper, bool obscure = false, int lines = 1}) =>
      TextField(
        controller: c,
        obscureText: obscure,
        autocorrect: false,
        enableSuggestions: false,
        minLines: lines,
        maxLines: obscure ? 1 : (lines > 1 ? lines + 3 : 1),
        decoration: InputDecoration(labelText: label, hintText: hint, helperText: helper, helperMaxLines: 3),
      );

  Widget _drop(String label, String value, Map<String, String> items, ValueChanged<String> onChanged) =>
      DropdownButtonFormField<String>(
        value: items.containsKey(value) ? value : items.keys.first,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [for (final e in items.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
        onChanged: (v) {
          if (v != null) setState(() => onChanged(v));
        },
      );

  List<Widget> _customFields() => [
        const SizedBox(height: 12),
        const Text('Accès et clé', style: TextStyle(fontWeight: FontWeight.w600)),
        _drop('Authentification', _auth, _authLabels, (v) => _auth = v),
        if (['header', 'prefix', 'query', 'cookie'].contains(_auth))
          _tf(_authName, 'Nom ${_auth == 'query' ? 'du paramètre' : _auth == 'cookie' ? 'du cookie' : 'de l’en-tête'}',
              hint: _auth == 'query' ? 'api_key' : _auth == 'cookie' ? 'session' : 'X-API-Key'),
        if (_auth == 'prefix') _tf(_authPrefix, 'Préfixe', hint: 'Token'),
        if (_auth != 'none')
          _tf(_secretEnv, 'Variable Render qui contient la clé (recommandé)',
              hint: 'SRC_MON_API_KEY',
              helper: 'La clé reste dans Render (Environment), pas dans la base. Le nom doit commencer par SRC_.'),
        if (_auth != 'none')
          _tf(_secret, 'Ou saisir la clé, le jeton ou le mot de passe',
              obscure: true,
              helper: widget.initial != null && _secretHint.isNotEmpty
                  ? 'Clé enregistrée $_secretHint. Laissez vide pour la conserver.'
                  : 'Stockée sur le serveur, jamais réaffichée. {key} dans le lien ou le corps est remplacé par la clé.'),
        const SizedBox(height: 12),
        const Text('Requête', style: TextStyle(fontWeight: FontWeight.w600)),
        _drop('Méthode', _method, const {'GET': 'GET', 'POST': 'POST', 'PUT': 'PUT', 'PATCH': 'PATCH'}, (v) => _method = v),
        _tf(_headers, 'En-têtes supplémentaires (un par ligne)',
            hint: 'Accept-Language: fr\nX-Client: flixbay', lines: 2),
        if (_method != 'GET') ...[
          _drop('Type du corps', _bodyType, _bodyLabels, (v) => _bodyType = v),
          _tf(_body, 'Corps de la requête',
              hint: _bodyType == 'graphql'
                  ? '{"query":"{ search(term:\"{q}\") { title url } }"}'
                  : '{"search":"{q}"}',
              helper: '{q} = texte recherché, {key} = clé',
              lines: 3),
        ],
        Row(children: [
          Expanded(child: _tf(_pageParam, 'Paramètre de page (facultatif)', hint: 'page')),
          const SizedBox(width: 12),
          SizedBox(
            width: 120,
            child: _drop('Pages lues', '$_pages', {for (var i = 1; i <= 5; i++) '$i': '$i'}, (v) => _pages = int.parse(v)),
          ),
        ]),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _probing ? null : _detect,
            icon: _probing
                ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.auto_fix_high, size: 18),
            label: const Text('Tester et détecter le schéma'),
          ),
        ),
        if (_probeInfo != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(_probeInfo!, style: const TextStyle(fontSize: 12, color: Colors.greenAccent)),
          ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Schéma de la réponse (facultatif)'),
          subtitle: const Text('Vide = reconnu automatiquement', style: TextStyle(fontSize: 12)),
          children: [
            _drop('Format', _format, _formatLabels, (v) => _format = v),
            _tf(_listPath, 'Chemin de la liste', hint: 'data.results',
                helper: 'Chemins libres : a.b[0].c · a.*.c · plusieurs choix séparés par |'),
            for (final e in _mapFields.entries)
              _tf(_map[e.key]!, e.value,
                  hint: e.key == 'stream' ? 'ex. url ou https://cdn.exemple.com/{id}.m3u8' : null),
            _drop('Type par défaut', _defaultKind, _kindLabels, (v) => _defaultKind = v),
          ],
        ),
      ];

  Map<String, dynamic>? get _t {
    for (final t in widget.types) {
      if (t['key'] == _type) return t;
    }
    return null;
  }

  @override
  void dispose() {
    _name.dispose();
    _value.dispose();
    _license.dispose();
    _proof.dispose();
    _extensions.dispose();
    _secret.dispose();
    _secretEnv.dispose();
    _authName.dispose();
    _authPrefix.dispose();
    _headers.dispose();
    _body.dispose();
    _listPath.dispose();
    _pageParam.dispose();
    for (final c in _map.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Extensions saisies « mp4, .MP3  webm » → ['mp4', 'mp3', 'webm'].
  List<String> _parseExtensions() => _extensions.text
      .split(RegExp(r'[,\s;]+'))
      .map((e) => e.trim().toLowerCase().replaceFirst(RegExp(r'^\.'), ''))
      .where((e) => e.isNotEmpty)
      .toSet()
      .toList();

  /// Vérifie que le schéma de l'URL est autorisé par les protocoles cochés.
  String? _checkScheme(String raw, {bool httpsOnly = false}) {
    if (raw.isEmpty) return 'Renseignez une URL.';
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.host.isEmpty) return 'URL invalide.';
    final allowed = <String>{
      'https',
      if (!httpsOnly && _allowHttp) 'http',
      if (!httpsOnly && _allowFtp) 'ftp',
      if (!httpsOnly && _allowRtmp) 'rtmp',
      if (!httpsOnly && _allowRtsp) 'rtsp',
    };
    if (!allowed.contains(uri.scheme.toLowerCase())) {
      return 'Protocole « ${uri.scheme} » non autorisé : cochez-le ci-dessous ou utilisez https.';
    }
    return null;
  }

  Future<void> _submit() async {
    final t = _t;
    if (t == null) {
      setState(() => _error = 'Choisissez un type de source.');
      return;
    }
    final value = _value.text.trim();
    if (_urlTypes.contains(_type) || _httpsOnlyTypes.contains(_type)) {
      final problem = _checkScheme(value, httpsOnly: _httpsOnlyTypes.contains(_type));
      if (problem != null) {
        setState(() => _error = problem);
        return;
      }
    }
    // Flux en direct (TV, radio) et sources en lecture seule : jamais téléchargeables.
    final noDownload = t['streamOnly'] == true || _type == 'youtube';
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final body = <String, dynamic>{
        'name': _name.text.trim(),
        'value': value,
        'license': _license.text.trim(),
        'proofUrl': _proof.text.trim(),
        'downloadable': _download && !noDownload,
        'allowHttp': _allowHttp,
        'allowFtp': _allowFtp,
        'allowRtmp': _allowRtmp,
        'allowRtsp': _allowRtsp,
        'allowedExtensions': _parseExtensions(),
        if (_isCustom) 'config': _config(),
      };
      if (widget.initial != null) {
        await widget.api.update(widget.initial!['id'] as String, body);
      } else {
        await widget.api.create({'type': _type, ...body});
      }
      if (mounted) Navigator.pop(context, true);
    } on AdminError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Connexion impossible. Réessayez.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _protocolSwitch(String label, bool value, ValueChanged<bool> onChanged) =>
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        value: value,
        onChanged: onChanged,
        title: Text(label),
      );

  @override
  Widget build(BuildContext context) {
    final t = _t;
    final streamOnly = t != null && (t['streamOnly'] == true || _type == 'youtube');
    final auto = t != null && t['auto'] == true;
    final needsKey = t != null && t['ready'] == false;
    final valueLabel = (t?['valueLabel'] as String?) ?? '';

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.initial == null ? 'Ajouter une source' : 'Modifier la source',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          DropdownButton<String>(
            isExpanded: true,
            hint: const Text('Type de source'),
            value: _type,
            items: [
              for (final x in widget.types)
                DropdownMenuItem(value: x['key'] as String, child: Text(x['label'] as String)),
            ],
            onChanged: widget.initial != null
                ? null
                : (v) => setState(() {
                      _type = v;
                      _download = true;
                    }),
          ),
          if (needsKey)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Clé manquante : ajoutez ${(t!['env'] as List).join(', ')} dans Render avant de tester cette source.',
                style: const TextStyle(color: Colors.orangeAccent, fontSize: 12),
              ),
            ),
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Nom (visible par vous seul)'),
          ),
          if (t != null && valueLabel.isNotEmpty)
            TextField(
              controller: _value,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(labelText: valueLabel, hintText: t['valueHint'] as String?),
            ),
          if (t != null && _isCustom) ..._customFields(),
          if (t != null && auto)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                streamOnly
                    ? 'Source en lecture seule : aucun téléchargement. Rien d’autre à renseigner.'
                    : 'Licences vérifiées automatiquement : seuls les contenus libres sont proposés, avec téléchargement. Rien d’autre à renseigner.',
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
            ),
          if (t != null && !auto) ...[
            const SizedBox(height: 8),
            const Text('Protocoles autorisés', style: TextStyle(fontWeight: FontWeight.w600)),
            const Text('HTTPS est toujours accepté.',
                style: TextStyle(fontSize: 12, color: Colors.white70)),
            _protocolSwitch('HTTP (non chiffré)', _allowHttp, (v) => setState(() => _allowHttp = v)),
            _protocolSwitch('FTP', _allowFtp, (v) => setState(() => _allowFtp = v)),
            _protocolSwitch('RTMP', _allowRtmp, (v) => setState(() => _allowRtmp = v)),
            _protocolSwitch('RTSP', _allowRtsp, (v) => setState(() => _allowRtsp = v)),
            if (!streamOnly)
              TextField(
                controller: _extensions,
                decoration: const InputDecoration(
                  labelText: 'Extensions autorisées (facultatif)',
                  hintText: 'ex. mp4, mp3, pdf, epub',
                  helperText: 'Séparées par des virgules. Vide = toutes',
                ),
              ),
            TextField(
              controller: _license,
              decoration: const InputDecoration(
                labelText: 'Licence ou accord (facultatif)',
                hintText: 'ex. CC BY 4.0',
                helperText: 'Affiché aux utilisateurs sur les résultats',
              ),
            ),
            TextField(
              controller: _proof,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Lien de preuve (https, facultatif)',
                hintText: 'Page des conditions ou contrat',
              ),
            ),
            if (streamOnly)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Flux en direct ou source en lecture seule : lecture uniquement, pas de téléchargement.',
                  style: TextStyle(fontSize: 12, color: Colors.white70),
                ),
              )
            else
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _download,
                onChanged: (v) => setState(() => _download = v ?? true),
                title: const Text('Autoriser le téléchargement'),
                subtitle: const Text('Activé par défaut',
                    style: TextStyle(fontSize: 12)),
              ),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: const TextStyle(color: Colors.redAccent)),
            ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(widget.initial == null ? 'Enregistrer la source' : 'Enregistrer les modifications'),
            ),
          ),
        ]),
      ),
    );
  }
}

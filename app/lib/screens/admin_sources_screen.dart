import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/admin_api.dart';
import '../core/theme.dart';

/// Types dont la valeur est une adresse saisie à la main : le protocole doit être autorisé ci-dessous.
const Set<String> _urlTypes = {'direct_link', 'live_tv', 'live_radio'};

/// Types dont le flux est lu par le serveur : adresse https uniquement.
const Set<String> _httpsOnlyTypes = {'rss', 'partner_feed', 'web_page', 'catalog_api', 'moviebox'};

/// Liste et gestion des sources officielles interrogées par la recherche.
class AdminSourcesScreen extends ConsumerStatefulWidget {
  const AdminSourcesScreen({super.key});
  @override
  ConsumerState<AdminSourcesScreen> createState() => _AdminSourcesScreenState();
}

class _AdminSourcesScreenState extends ConsumerState<AdminSourcesScreen> {
  late Future<List<List<Map<String, dynamic>>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<List<Map<String, dynamic>>>> _load() async {
    final api = ref.read(adminApiProvider);
    if (api == null) throw AdminError('Vous n’êtes pas connecté.');
    return [await api.sources(), await api.types()];
  }

  void _reload() => setState(() => _future = _load());

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      if (mounted) _reload();
    } on AdminError catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Connexion impossible. Réessayez.');
    }
  }

  String _typeLabel(List<Map<String, dynamic>> types, String key) {
    for (final t in types) {
      if (t['key'] == key) return t['label'] as String;
    }
    return key;
  }

  /// Protocoles autorisés pour une source (HTTPS est toujours autorisé).
  String _protocols(Map<String, dynamic> s) {
    final p = <String>['HTTPS'];
    if (s['allowHttp'] == true) p.add('HTTP');
    if (s['allowFtp'] == true) p.add('FTP');
    if (s['allowRtmp'] == true) p.add('RTMP');
    if (s['allowRtsp'] == true) p.add('RTSP');
    return p.join(' · ');
  }

  Future<void> _add(List<Map<String, dynamic>> types) async {
    final api = ref.read(adminApiProvider);
    if (api == null) return;
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _SourceForm(api: api, types: types),
    );
    if (created == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<List<Map<String, dynamic>>>>(
      future: _future,
      builder: (context, snap) {
        final data = snap.data;
        return Scaffold(
          appBar: AppBar(title: const Text('Sources de contenu')),
          floatingActionButton: data == null
              ? null
              : FloatingActionButton.extended(
                  backgroundColor: kRed,
                  onPressed: () => _add(data[1]),
                  icon: const Icon(Icons.add),
                  label: const Text('Ajouter'),
                ),
          body: () {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator(color: kRed));
            }
            if (snap.hasError || data == null) {
              final e = snap.error;
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(e is AdminError ? e.message : 'Chargement impossible.',
                        textAlign: TextAlign.center),
                    TextButton(onPressed: _reload, child: const Text('Réessayer')),
                  ]),
                ),
              );
            }
            final sources = data[0];
            final types = data[1];
            if (sources.isEmpty) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Aucune source pour le moment.\nAppuyez sur « Ajouter » pour connecter une source : lien direct, chaîne TV, radio, podcast RSS ou source officielle.',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }
            final api = ref.read(adminApiProvider)!;
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
              itemCount: sources.length,
              itemBuilder: (_, i) {
                final s = sources[i];
                final id = s['id'] as String;
                final t = s['lastTest'];
                final testOk = t is Map && t['ok'] == true;
                final exts = s['allowedExtensions'];
                return Card(
                  color: kSurface,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 8, 4),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(
                          child: Text(s['name'] as String,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                        ),
                        Switch(
                          value: s['enabled'] == true,
                          onChanged: (v) => _run(() => api.update(id, {'enabled': v})),
                        ),
                      ]),
                      Text(
                          [
                            _typeLabel(types, s['type'] as String),
                            if (((s['license'] ?? '') as String).isNotEmpty) s['license'] as String,
                          ].join(' • '),
                          style: const TextStyle(fontSize: 12, color: Colors.white70)),
                      Text('Protocoles : ${_protocols(s)}',
                          style: const TextStyle(fontSize: 12, color: Colors.white60)),
                      if (exts is List && exts.isNotEmpty)
                        Text('Extensions : ${exts.join(', ')}',
                            style: const TextStyle(fontSize: 12, color: Colors.white60)),
                      if (s['downloadable'] == true)
                        const Text('Téléchargement autorisé',
                            style: TextStyle(fontSize: 12, color: Colors.greenAccent)),
                      if (t is Map)
                        Text(
                          testOk
                              ? 'Dernier test : OK (${t['count']} résultats)'
                              : 'Dernier test : ${t['message']}',
                          style: TextStyle(
                              fontSize: 12, color: testOk ? Colors.white60 : Colors.redAccent),
                        ),
                      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                        TextButton.icon(
                          onPressed: () => _run(() async {
                            await api.test(id);
                          }),
                          icon: const Icon(Icons.network_check, size: 18),
                          label: const Text('Tester'),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('Supprimer cette source ?'),
                                content: Text('« ${s['name']} » ne sera plus interrogée par la recherche.'),
                                actions: [
                                  TextButton(
                                      onPressed: () => Navigator.pop(ctx, false),
                                      child: const Text('Annuler')),
                                  FilledButton(
                                      onPressed: () => Navigator.pop(ctx, true),
                                      child: const Text('Supprimer')),
                                ],
                              ),
                            );
                            if (ok == true) _run(() => api.remove(id));
                          },
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text('Supprimer'),
                        ),
                      ]),
                    ]),
                  ),
                );
              },
            );
          }(),
        );
      },
    );
  }
}

class _SourceForm extends StatefulWidget {
  const _SourceForm({required this.api, required this.types});
  final AdminApi api;
  final List<Map<String, dynamic>> types;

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
      await widget.api.create({
        'type': _type,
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
      });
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
          Text('Ajouter une source', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          DropdownButton<String>(
            isExpanded: true,
            hint: const Text('Type de source'),
            value: _type,
            items: [
              for (final x in widget.types)
                DropdownMenuItem(value: x['key'] as String, child: Text(x['label'] as String)),
            ],
            onChanged: (v) => setState(() {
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
                  : const Text('Enregistrer la source'),
            ),
          ),
        ]),
      ),
    );
  }
}

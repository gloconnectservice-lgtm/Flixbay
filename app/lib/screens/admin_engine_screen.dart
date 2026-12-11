import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/admin_api.dart';
import '../core/moviebox_service.dart';
import '../core/theme.dart';

/// Réglages du moteur MovieBox (MovieBoxEngine) et tests, réservés à l'administrateur.
class AdminEngineScreen extends ConsumerStatefulWidget {
  const AdminEngineScreen({super.key});
  @override
  ConsumerState<AdminEngineScreen> createState() => _AdminEngineScreenState();
}

class _AdminEngineScreenState extends ConsumerState<AdminEngineScreen> {
  final _base = TextEditingController();
  final _path = TextEditingController();
  final _secret = TextEditingController();
  final _contentId = TextEditingController();
  bool _enabled = false, _viaGet = true, _viaPost = false, _viaFlows = true;
  bool _loading = true, _busy = false, _hideSecret = true;
  String? _error;
  String _result = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _base.dispose();
    _path.dispose();
    _secret.dispose();
    _contentId.dispose();
    super.dispose();
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  void _fill(Map<String, dynamic> c) {
    _enabled = c['enabled'] == true;
    _viaGet = c['viaGet'] != false;
    _viaPost = c['viaPost'] == true;
    _viaFlows = c['viaFlows'] != false;
    _base.text = (c['baseUrl'] ?? '') as String;
    _path.text = (c['searchPath'] ?? '/search?q={q}') as String;
    _secret.text = (c['secretKey'] ?? '') as String;
  }

  Future<void> _load() async {
    final api = ref.read(adminApiProvider);
    if (api == null) {
      setState(() {
        _error = 'Vous n’êtes pas connecté.';
        _loading = false;
      });
      return;
    }
    try {
      final c = await api.engineConfig();
      if (!mounted) return;
      setState(() {
        _fill(c);
        _loading = false;
      });
    } on AdminError catch (e) {
      if (mounted) setState(() { _error = e.message; _loading = false; });
    } catch (_) {
      if (mounted) setState(() { _error = 'Connexion impossible. Réessayez.'; _loading = false; });
    }
  }

  Future<void> _save() async {
    final api = ref.read(adminApiProvider);
    if (api == null) return;
    setState(() => _busy = true);
    try {
      final c = await api.saveEngineConfig({
        'enabled': _enabled,
        'baseUrl': _base.text.trim(),
        'searchPath': _path.text.trim(),
        'secretKey': _secret.text.trim(),
        'viaGet': _viaGet,
        'viaPost': _viaPost,
        'viaFlows': _viaFlows,
      });
      if (!mounted) return;
      setState(() => _fill(c));
      _snack('Réglages enregistrés.');
    } on AdminError catch (e) {
      if (mounted) _snack(e.message);
    } catch (_) {
      if (mounted) _snack('Connexion impossible. Réessayez.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Test GET : la requête part du téléphone, via MovieBoxEngine.instance.get.
  Future<void> _testGet() async {
    final base = _base.text.trim();
    if (base.isEmpty) {
      _snack('Renseignez d’abord l’adresse.');
      return;
    }
    setState(() {
      _busy = true;
      _result = 'Test en cours…';
    });
    try {
      final path = _path.text.trim().replaceAll('{q}', 'test');
      final r = await MovieBoxService.get(Uri.parse('$base$path'));
      final body = r.body.length > 300 ? '${r.body.substring(0, 300)}…' : r.body;
      if (mounted) setState(() => _result = 'GET → code ${r.status}\n$body');
    } catch (e) {
      if (mounted) setState(() => _result = 'GET : échec ($e)');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Test getFlows : MovieBoxEngine.instance.getFlows(contentId, secretKey).
  Future<void> _testFlows() async {
    final id = _contentId.text.trim();
    final key = _secret.text.trim();
    if (id.isEmpty || key.isEmpty) {
      _snack('Renseignez l’identifiant du contenu et la clé secrète.');
      return;
    }
    setState(() {
      _busy = true;
      _result = 'Test en cours…';
    });
    try {
      final n = await MovieBoxService.flowCount(contentId: id, secretKey: key);
      if (mounted) setState(() => _result = 'getFlows → $n flux trouvé(s)');
    } catch (e) {
      if (mounted) setState(() => _result = 'getFlows : échec ($e)');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Moteur MovieBox')),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kRed))
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!)))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Moteur activé'),
                    subtitle: const Text('Les appels cochés ci-dessous passent par MovieBoxEngine.'),
                    value: _enabled,
                    onChanged: (v) => setState(() => _enabled = v),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _base,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'Adresse (https)',
                      hintText: 'https://exemple.com',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _path,
                    decoration: const InputDecoration(
                      labelText: 'Chemin de recherche',
                      helperText: '{q} est remplacé par le mot cherché',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _secret,
                    obscureText: _hideSecret,
                    decoration: InputDecoration(
                      labelText: 'Clé secrète (getFlows)',
                      suffixIcon: IconButton(
                        icon: Icon(_hideSecret ? Icons.visibility : Icons.visibility_off),
                        onPressed: () => setState(() => _hideSecret = !_hideSecret),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('Appels à faire passer par le moteur',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Requêtes GET'),
                    subtitle: const Text('Recherche et fiches : MovieBoxEngine.instance.get'),
                    value: _viaGet,
                    onChanged: (v) => setState(() => _viaGet = v ?? false),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Requêtes POST'),
                    subtitle: const Text('MovieBoxEngine.instance.post'),
                    value: _viaPost,
                    onChanged: (v) => setState(() => _viaPost = v ?? false),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Flux de lecture'),
                    subtitle: const Text('MovieBoxEngine.instance.getFlows'),
                    value: _viaFlows,
                    onChanged: (v) => setState(() => _viaFlows = v ?? false),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: _busy ? null : _save,
                    child: const Text('Enregistrer'),
                  ),
                  const Divider(height: 32),
                  const Text('Tester depuis ce téléphone',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _busy ? null : _testGet,
                    child: const Text('Tester une requête GET'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _contentId,
                    decoration: const InputDecoration(labelText: 'Identifiant du contenu (getFlows)'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _busy ? null : _testFlows,
                    child: const Text('Tester getFlows'),
                  ),
                  if (_result.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    SelectableText(_result, style: const TextStyle(color: Colors.white70)),
                  ],
                ]),
    );
  }
}

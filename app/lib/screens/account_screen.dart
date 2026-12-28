import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../core/config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/theme.dart';
import '../providers/data.dart';
import '../providers/session.dart';
import '../features/subscription/access.dart';
import '../features/subscription/subscription_riverpod.dart';

class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});
  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _register = false;
  bool _busy = false;
  bool _hide = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final n = ref.read(sessionProvider.notifier);
    final email = _email.text.trim();
    final pass = _pass.text;
    final err = _register ? await n.register(email, pass) : await n.login(email, pass);
    if (err == null) {
      await ref.read(favoritesProvider.notifier).syncAfterLogin();
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
    });
    if (err == null) _pass.clear();
  }

  Future<void> _security({required bool delete}) async {
    final current = TextEditingController();
    final next = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(delete ? 'Supprimer définitivement ?' : 'Nouveau mot de passe'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: current, obscureText: true,
              decoration: const InputDecoration(labelText: 'Mot de passe actuel')),
          if (!delete)
            TextField(controller: next, obscureText: true,
                decoration: const InputDecoration(labelText: 'Nouveau (8 caractères minimum)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Valider')),
        ],
      ),
    );
    if (ok != true) return;
    var message = delete ? 'Compte supprimé' : 'Mot de passe modifié';
    try {
      await Dio(BaseOptions(baseUrl: apiBaseUrl)).post(
          delete ? '/api/me/delete' : '/api/me/password',
          data: {'current': current.text, 'password': next.text},
          options: Options(headers: {
            'Authorization': 'Bearer ${ref.read(sessionProvider)?.token}'
          }));
      if (delete) {
        ref.read(sessionProvider.notifier).logout();
        ref.read(favoritesProvider.notifier).clearLocal();
      }
    } on DioException catch (e) {
      final data = e.response?.data;
      message = data is Map && data['error'] != null ? '${data['error']}' : 'Action impossible';
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);

    return Scaffold(
      appBar: AppBar(title: Text(session == null ? 'Connexion' : 'Mon compte')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: session == null ? _form() : _profile(session),
      ),
    );
  }

  Future<void> _forgot() async {
    final email = TextEditingController();
    final code = TextEditingController();
    final pass = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);
    final dio = Dio(BaseOptions(baseUrl: apiBaseUrl));

    Future<bool> ask(String title, List<Widget> fields) async =>
        await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(title),
            content: Column(mainAxisSize: MainAxisSize.min, children: fields),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
              TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Valider')),
            ],
          ),
        ) ??
        false;

    if (!await ask('Mot de passe oublié', [
      TextField(controller: email, keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Votre e-mail')),
    ])) {
      return;
    }
    try {
      await dio.post('/api/auth/forgot', data: {'email': email.text.trim()});
      if (!mounted) return;
      if (!await ask('Code reçu par e-mail', [
        const Text('Vérifiez aussi les courriers indésirables.'),
        TextField(controller: code, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Code à 6 chiffres')),
        TextField(controller: pass, obscureText: true,
            decoration: const InputDecoration(labelText: 'Nouveau mot de passe (8 minimum)')),
      ])) {
        return;
      }
      await dio.post('/api/auth/reset', data: {
        'email': email.text.trim(),
        'code': code.text.trim(),
        'password': pass.text,
      });
      messenger.showSnackBar(
          const SnackBar(content: Text('Mot de passe changé. Connectez-vous.')));
    } on DioException catch (e) {
      final data = e.response?.data;
      messenger.showSnackBar(SnackBar(
          content: Text(data is Map && data['error'] != null ? '${data['error']}' : 'Action impossible')));
    }
  }

  List<Widget> _form() => [
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(onPressed: _forgot, child: const Text('Mot de passe oublié ?')),
        ),
        const SizedBox(height: 8),
        Text(
          _register ? 'Créer un compte' : 'Se connecter',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 6),
        const Text(
          'Un compte sauvegarde vos favoris et les retrouve sur tous vos appareils.',
          style: TextStyle(color: Colors.white70),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'Adresse e-mail',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _pass,
          obscureText: _hide,
          decoration: InputDecoration(
            labelText: _register ? 'Mot de passe (8 caractères minimum)' : 'Mot de passe',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
              onPressed: () => setState(() => _hide = !_hide),
            ),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: Colors.redAccent)),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text(_register ? 'Créer mon compte' : 'Me connecter'),
        ),
        TextButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                    _register = !_register;
                    _error = null;
                  }),
          child: Text(_register
              ? 'J’ai déjà un compte'
              : 'Pas de compte ? En créer un'),
        ),
      ];

  List<Widget> _profile(Session s) => [
        const SizedBox(height: 8),
        const CircleAvatar(
          radius: 34,
          backgroundColor: kDeepRed,
          child: Icon(Icons.person, size: 38),
        ),
        const SizedBox(height: 12),
        Center(child: Text(s.email, style: Theme.of(context).textTheme.titleMedium)),
        const SizedBox(height: 4),
        const Center(
          child: Text('Vos favoris sont sauvegardés sur votre compte.',
              style: TextStyle(color: Colors.white70, fontSize: 12)),
        ),
        const SizedBox(height: 24),
        const _PlanCard(),
        const _DeviceLimitCard(),
        const SizedBox(height: 8),
        // Visible uniquement pour l'administrateur (le serveur contrôle l'accès réel)
        if (s.isAdmin)
          ListTile(
            leading: const Icon(Icons.tune),
            title: const Text('Gestion du catalogue'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/admin'),
          ),
        const SizedBox(height: 8),
        ListTile(
          leading: const Icon(Icons.lock_reset),
          title: const Text('Changer mon mot de passe'),
          onTap: () => _security(delete: false),
        ),
        if (!s.isAdmin)
          ListTile(
            leading: const Icon(Icons.delete_forever, color: kRed),
            title: const Text('Supprimer mon compte'),
            onTap: () => _security(delete: true),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () {
            ref.read(sessionProvider.notifier).logout();
            ref.read(favoritesProvider.notifier).clearLocal();
          },
          icon: const Icon(Icons.logout),
          label: const Text('Me déconnecter'),
        ),
      ];
}


/// Affiché quand l'abonnement du compte est déjà utilisé sur le nombre maximal d'appareils.
class _DeviceLimitCard extends ConsumerStatefulWidget {
  const _DeviceLimitCard();
  @override
  ConsumerState<_DeviceLimitCard> createState() => _DeviceLimitCardState();
}

class _DeviceLimitCardState extends ConsumerState<_DeviceLimitCard> {
  bool _busy = false;

  Future<void> _reset() async {
    setState(() => _busy = true);
    final err = await ref.read(apiProvider).resetDevices();
    if (!mounted) return;
    setState(() => _busy = false);
    if (err == null) ref.invalidate(subscriptionSyncProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(err ?? 'Cet appareil est maintenant l’appareil de votre abonnement.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final msg = ref.watch(deviceLimitProvider);
    if (msg == null) return const SizedBox.shrink();
    return Card(
      color: const Color(0x33E5484D),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [
            Icon(Icons.devices_other, color: Colors.orangeAccent, size: 20),
            SizedBox(width: 8),
            Text('Limite d’appareils atteinte', style: TextStyle(fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 6),
          Text(msg, style: const TextStyle(fontSize: 12, color: Colors.white70)),
          const SizedBox(height: 4),
          const Text(
            'Changement de téléphone ? Utilisez cet appareil : les autres seront retirés de l’abonnement (une fois par jour).',
            style: TextStyle(fontSize: 12, color: Colors.white60),
          ),
          const SizedBox(height: 8),
          FilledButton.tonal(
            onPressed: _busy ? null : _reset,
            child: _busy
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Utiliser cet appareil'),
          ),
        ]),
      ),
    );
  }
}

/// Plan d'abonnement actuel et date d'expiration.
class _PlanCard extends ConsumerWidget {
  const _PlanCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sub = ref.watch(subscriptionProvider);
    final end = sub.info.endDate;
    final isFree = sub.plan.name == 'free';
    final subtitle = isFree || end == null
        ? 'Vidéos libres de droits uniquement.'
        : 'Expire le ${end.day.toString().padLeft(2, '0')}/${end.month.toString().padLeft(2, '0')}/${end.year} (${sub.info.daysRemaining} j)';
    return Card(
      child: ListTile(
        leading: const Icon(Icons.workspace_premium, color: kRed),
        title: Text('Abonnement : ${planLabel(sub.plan)}'),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push('/paywall'),
      ),
    );
  }
}

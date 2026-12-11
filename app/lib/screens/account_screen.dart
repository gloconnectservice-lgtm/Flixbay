import 'package:flutter/material.dart';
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

  List<Widget> _form() => [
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

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/theme.dart';
import '../providers/session.dart';

/// Espace administrateur. L'accès est vérifié par le SERVEUR à chaque ouverture.
class AdminScreen extends ConsumerStatefulWidget {
  const AdminScreen({super.key});
  @override
  ConsumerState<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends ConsumerState<AdminScreen> {
  late final Future<bool> _check;

  @override
  void initState() {
    super.initState();
    _check = ref.read(sessionProvider.notifier).adminPing();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Gestion du catalogue')),
      body: FutureBuilder<bool>(
        future: _check,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator(color: kRed));
          }
          if (snap.data != true) {
            return const Center(child: Text('Accès refusé.'));
          }
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const ListTile(
                leading: Icon(Icons.verified_user, color: kRed),
                title: Text('Accès administrateur confirmé'),
                subtitle: Text('Le serveur a validé votre identité.'),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.link),
                title: const Text('Sources de contenu'),
                subtitle: const Text('Ajouter et gérer les sources officielles de la recherche'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/admin/sources'),
              ),
              ListTile(
                leading: const Icon(Icons.settings_ethernet),
                title: const Text('Moteur MovieBox'),
                subtitle: const Text('Régler et tester les appels MovieBoxEngine'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/admin/engine'),
              ),
              const SizedBox(height: 12),
              const Text(
                'La publication de vos propres vidéos et mangas arrivera avec le stockage R2.',
                style: TextStyle(color: Colors.white70),
              ),
            ],
          );
        },
      ),
    );
  }
}

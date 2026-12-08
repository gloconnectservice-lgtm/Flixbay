import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/config.dart';
import '../providers/session.dart';
import '../providers/settings.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final usage = ref.watch(usageProvider);
    final mb = usage / 1048576;

    return Scaffold(
      appBar: AppBar(title: const Text('Réglages')),
      body: ListView(children: [
        ListTile(
          leading: const Icon(Icons.account_circle_outlined),
          title: Text(ref.watch(sessionProvider)?.email ?? 'Se connecter'),
          subtitle: Text(ref.watch(sessionProvider) == null
              ? 'Sauvegardez vos favoris sur tous vos appareils'
              : 'Mon compte'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/account'),
        ),
        const Divider(),
        SwitchListTile(
          title: const Text('Mode éco-data'),
          subtitle: const Text('Images légères pour économiser votre forfait'),
          value: s.eco,
          onChanged: ref.read(settingsProvider.notifier).setEco,
        ),
        ListTile(
          title: const Text('Plafond hebdomadaire'),
          subtitle: Text('${s.limitMb} Mo — alerte à 80 %'),
        ),
        Slider(
          min: 50,
          max: 1000,
          divisions: 19,
          value: s.limitMb.toDouble().clamp(50.0, 1000.0),
          label: '${s.limitMb} Mo',
          onChanged: (v) => ref.read(settingsProvider.notifier).setLimit(v.round()),
        ),
        ListTile(
          title: const Text('Actualisation automatique'),
          subtitle: const Text('Recharge le fil d’accueil de temps en temps'),
          trailing: DropdownButton<int>(
            value: const [0, 15, 30, 60].contains(s.autoRefreshMin) ? s.autoRefreshMin : 30,
            underline: const SizedBox.shrink(),
            items: const [
              DropdownMenuItem(value: 0, child: Text('Jamais')),
              DropdownMenuItem(value: 15, child: Text('15 min')),
              DropdownMenuItem(value: 30, child: Text('30 min')),
              DropdownMenuItem(value: 60, child: Text('1 h')),
            ],
            onChanged: (v) {
              if (v != null) ref.read(settingsProvider.notifier).setAutoRefresh(v);
            },
          ),
        ),
        ListTile(
          title: const Text('Data utilisée cette semaine'),
          subtitle: Text('${mb.toStringAsFixed(1)} Mo (catalogue uniquement)'),
          trailing: TextButton(
            onPressed: ref.read(usageProvider.notifier).reset,
            child: const Text('Remettre à 0'),
          ),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.privacy_tip_outlined),
          title: const Text('Politique de confidentialité'),
          onTap: () => launchUrl(Uri.parse('$apiBaseUrl/privacy'),
              mode: LaunchMode.externalApplication),
        ),
        ListTile(
          leading: const Icon(Icons.description_outlined),
          title: const Text('Conditions d’utilisation'),
          onTap: () => launchUrl(Uri.parse('$apiBaseUrl/terms'),
              mode: LaunchMode.externalApplication),
        ),
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            "Ce produit utilise l'API TMDB mais n'est ni approuvé ni certifié par TMDB.",
            style: TextStyle(fontSize: 12, color: Colors.white54),
          ),
        ),
      ]),
    );
  }
}

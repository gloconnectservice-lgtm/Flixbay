import 'ads.dart';
import 'admin_browser.dart';
import 'dead_tv.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/config.dart';
import '../core/theme.dart';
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
      body: _Punchy(children: [
        if (ref.watch(sessionProvider)?.isAdmin ?? false)
          ListTile(
            leading: const Icon(Icons.public),
            title: const Text('Sites du Navigateur'),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const AdminBrowserScreen())),
          ),
        if (ref.watch(sessionProvider)?.isAdmin ?? false)
          ListTile(
            leading: const Icon(Icons.tv_off_outlined),
            title: const Text('Chaînes désactivées'),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const DeadTvScreen())),
          ),
        if (ref.watch(sessionProvider)?.isAdmin ?? false)
          ListTile(
            leading: const Icon(Icons.campaign_outlined),
            title: const Text('Publicités'),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const AdminAdsScreen())),
          ),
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
      ]),
    );
  }
}

/// Présentation en cartes avec bannière.
class _Punchy extends StatelessWidget {
  const _Punchy({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListTileTheme(
        data: const ListTileThemeData(iconColor: kRed),
        child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
          Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(colors: [kRed, Color(0xFF3A0050)]),
            ),
            child: const Row(children: [
              Icon(Icons.tune, size: 42, color: Colors.white),
              SizedBox(width: 16),
              Expanded(
                child: Text('Votre application,\nà votre façon',
                    style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
              ),
            ]),
          ),
          for (final w in children)
            if (w is! Divider)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                child: Material(
                  color: kSurface,
                  clipBehavior: Clip.antiAlias,
                  borderRadius: BorderRadius.circular(18),
                  child: w,
                ),
              ),
        ]),
      );
}

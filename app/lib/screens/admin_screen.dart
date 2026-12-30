import '../features/subscription/access.dart' show previewFreeProvider;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/admin_api.dart';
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
  late Future<List<Map<String, dynamic>>?> _stats;
  late Future<Map<String, dynamic>?> _traffic;

  @override
  void initState() {
    super.initState();
    _check = ref.read(sessionProvider.notifier).adminPing();
    _stats = _loadStats();
    _traffic = _loadTraffic();
  }

  Future<Map<String, dynamic>?> _loadTraffic() async {
    try {
      return await ref.read(adminApiProvider)?.traffic();
    } catch (_) {
      return null;
    }
  }

  Future<List<Map<String, dynamic>>?> _loadStats() async {
    try {
      return await ref.read(adminApiProvider)?.sources();
    } catch (_) {
      return null;
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  /// Comptes qui semblent partagés : liste avec remise à zéro des appareils.
  Future<void> _showSuspects() async {
    final api = ref.read(adminApiProvider);
    if (api == null) return;
    List<Map<String, dynamic>> list;
    try {
      list = List.of(await api.suspects());
    } on AdminError catch (e) {
      _snack(e.message);
      return;
    } catch (_) {
      _snack('Connexion impossible.');
      return;
    }
    if (!mounted) return;
    String when(dynamic iso) {
      final d = DateTime.tryParse('$iso')?.toLocal();
      if (d == null) return '';
      String two(int n) => n.toString().padLeft(2, '0');
      return '${two(d.day)}/${two(d.month)} à ${two(d.hour)}:${two(d.minute)}';
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Partage de comptes', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 4),
            const Text(
              'Comptes vus sous trop d’adresses IP en 24 h, ou dont un appareil en trop a été refusé. '
              'Un client qui change de téléphone peut apparaître ici : réinitialisez-le.',
              style: TextStyle(fontSize: 12, color: Colors.white60),
            ),
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: Text('Aucun compte suspect pour le moment.')),
              ),
            for (final u in list)
              Card(
                child: ListTile(
                  isThreeLine: true,
                  title: Text('${u['email']}'),
                  subtitle: Text(
                    'Plan ${u['plan']} · ${u['devices']} appareil(s) · ${u['ips24h']} IP en 24 h'
                    '${u['reason'] != null ? '\n${u['reason']}' : ''}'
                    '${u['blockedAt'] != null ? '\nAppareil refusé le ${when(u['blockedAt'])}' : ''}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: TextButton(
                    onPressed: () async {
                      try {
                        await api.resetDevices('${u['email']}');
                        setS(() => list.remove(u));
                      } on AdminError catch (e) {
                        _snack(e.message);
                      } catch (_) {
                        _snack('Connexion impossible.');
                      }
                    },
                    child: const Text('Réinitialiser'),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Accorde un abonnement à un compte (paiement confirmé à la main, test, geste commercial).
  Future<void> _grantPlan() async {
    final api = ref.read(adminApiProvider);
    if (api == null) return;
    final email = TextEditingController();
    final days = TextEditingController(text: '30');
    var plan = 'premium';
    String? error;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Accorder un abonnement'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'E-mail du compte'),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: plan,
              decoration: const InputDecoration(labelText: 'Abonnement'),
              items: const [
                DropdownMenuItem(value: 'standard', child: Text('Standard')),
                DropdownMenuItem(value: 'premium', child: Text('Premium (VIP)')),
                DropdownMenuItem(value: 'free', child: Text('Gratuit (retirer)')),
              ],
              onChanged: (v) => setD(() => plan = v ?? plan),
            ),
            TextField(
              controller: days,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Durée en jours'),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(error ?? '', style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
              ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(
              onPressed: () async {
                try {
                  await api.grantPlan(email.text.trim(), plan, int.tryParse(days.text) ?? 30);
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } on AdminError catch (e) {
                  setD(() => error = e.message);
                } catch (_) {
                  setD(() => error = 'Connexion impossible.');
                }
              },
              child: const Text('Valider'),
            ),
          ],
        ),
      ),
    );
    email.dispose();
    days.dispose();
    if (ok == true && mounted) {
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Abonnement mis à jour')));
    }
  }

  Future<void> _go(String path) async {
    HapticFeedback.selectionClick();
    await context.push(path);
    if (mounted) {
      setState(() {
        _stats = _loadStats();
        _traffic = _loadTraffic();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Espace administrateur')),
      body: FutureBuilder<bool>(
        future: _check,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator(color: kRed));
          }
          if (snap.data != true) {
            return const Center(child: Text('Accès refusé.'));
          }
          return FutureBuilder<List<Map<String, dynamic>>?>(
            future: _stats,
            builder: (context, st) {
              final list = st.data;
              final total = list?.length ?? 0;
              final active = list?.where((s) => s['enabled'] == true).length ?? 0;
              final bad = list?.where((s) => s['lastTest'] is Map && (s['lastTest'] as Map)['ok'] != true).length ?? 0;
              return RefreshIndicator(
                color: kRed,
                onRefresh: () async {
                  setState(() {
                    _stats = _loadStats();
                    _traffic = _loadTraffic();
                  });
                  await _stats;
                },
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    _Banner(total: total, active: active, bad: bad, loading: st.connectionState != ConnectionState.done),
                    const SizedBox(height: 12),
                    FutureBuilder<Map<String, dynamic>?>(
                      future: _traffic,
                      builder: (_, t) => t.data == null ? const SizedBox.shrink() : _TrafficCard(t.data!),
                    ),
                    const SizedBox(height: 16),
                    _ActionTile(
                      index: 0,
                      icon: Icons.hub,
                      color: const Color(0xFFE5484D),
                      title: 'Sources de contenu',
                      subtitle: 'Liens, API avec clé, flux, chaînes : ajouter, tester, activer',
                      badge: list == null ? null : bad > 0 ? '$bad en erreur' : '$total sources',
                      badgeColor: bad > 0 ? Colors.redAccent : Colors.greenAccent,
                      onTap: () => _go('/admin/sources'),
                    ),
                    _ActionTile(
                      index: 1,
                      icon: Icons.travel_explore,
                      color: const Color(0xFF30A46C),
                      title: 'Site de la recherche',
                      subtitle: 'Le site utilisé par la barre de recherche',
                      onTap: () => _go('/admin/search-site'),
                    ),
                    _ActionTile(
                      index: 1,
                      icon: Icons.settings_ethernet,
                      color: const Color(0xFF3E9BFF),
                      title: 'Moteur MovieBox',
                      subtitle: 'Régler et tester les appels MovieBoxEngine',
                      onTap: () => _go('/admin/engine'),
                    ),
                    _ActionTile(
                      index: 2,
                      icon: Icons.workspace_premium,
                      color: const Color(0xFFF5A524),
                      title: 'Accorder un abonnement',
                      subtitle: 'Donner, prolonger ou retirer un plan à un compte',
                      onTap: _grantPlan,
                    ),
                    _ActionTile(
                      index: 3,
                      icon: Icons.devices_other,
                      color: const Color(0xFF12A594),
                      title: 'Partage de comptes',
                      subtitle: 'Comptes vus sous trop d’adresses IP ou d’appareils',
                      onTap: _showSuspects,
                    ),
                    const _PreviewSwitch(),
                    const SizedBox(height: 8),
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 700),
                      builder: (_, v, child) => Opacity(opacity: v, child: child),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: kSurface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white10),
                        ),
                        child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Icon(Icons.lightbulb_outline, color: Colors.amberAccent, size: 20),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Astuce : vous pouvez aussi déclarer des sources dans le code (api/src/seed-sources.js, liste CUSTOM_APIS) '
                              'et garder vos clés dans les variables d’environnement Render (noms en SRC_…).',
                              style: TextStyle(fontSize: 12, color: Colors.white70),
                            ),
                          ),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'La publication de vos propres vidéos et mangas arrivera avec le stockage R2.',
                      style: TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Aperçu administrateur : voir l'appli, et être vu du serveur, comme un compte gratuit.
class _PreviewSwitch extends ConsumerWidget {
  const _PreviewSwitch();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(previewFreeProvider);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        decoration: BoxDecoration(
          color: kSurface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: on ? Colors.amberAccent : Colors.white10),
        ),
        child: SwitchListTile(
          value: on,
          onChanged: (v) {
            HapticFeedback.selectionClick();
            ref.read(previewFreeProvider.notifier).state = v;
          },
          secondary: Icon(Icons.visibility, color: on ? Colors.amberAccent : Colors.white54),
          title: const Text('Voir comme un utilisateur gratuit', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(
            on
                ? 'Actif : l’appli et le serveur vous traitent comme un compte gratuit. Rouvrez l’écran voulu pour voir l’effet.'
                : 'Teste les blocages sans changer de compte. Se désactive à chaque redémarrage de l’appli.',
            style: const TextStyle(fontSize: 12),
          ),
        ),
      ),
    );
  }
}

/// Trafic réseau consommé ce mois-ci par l'analyse des chaînes, avec son plafond.
class _TrafficCard extends StatelessWidget {
  const _TrafficCard(this.t);
  final Map<String, dynamic> t;

  @override
  Widget build(BuildContext context) {
    final used = (t['usedMB'] as num?)?.toDouble() ?? 0;
    final limit = (t['limitMB'] as num?)?.toDouble() ?? 1;
    final paused = t['paused'] == true;
    final ratio = (used / (limit <= 0 ? 1 : limit)).clamp(0.0, 1.0).toDouble();
    final color = paused ? Colors.redAccent : ratio > .8 ? Colors.orangeAccent : Colors.greenAccent;
    final by = t['byMB'];
    final detail = by is Map && by.isNotEmpty
        ? by.entries.map((e) => '${_label('${e.key}')} ${e.value} Mo').join(' · ')
        : 'Aucune analyse ce mois-ci';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: paused ? Colors.redAccent : Colors.white10),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.data_usage, size: 18, color: color),
          const SizedBox(width: 8),
          const Expanded(child: Text('Trafic d’analyse des chaînes', style: TextStyle(fontWeight: FontWeight.w700))),
          Text('${used.toStringAsFixed(0)} / ${limit.toStringAsFixed(0)} Mo',
              style: TextStyle(fontWeight: FontWeight.w700, color: color)),
        ]),
        const SizedBox(height: 8),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: ratio),
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutCubic,
          builder: (_, v, __) => ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: v, minHeight: 8, color: color, backgroundColor: Colors.white10),
          ),
        ),
        const SizedBox(height: 6),
        Text(paused ? 'Plafond atteint : analyses suspendues jusqu’au mois prochain.' : detail,
            style: TextStyle(fontSize: 12, color: paused ? Colors.redAccent : Colors.white60)),
      ]),
    );
  }

  static String _label(String k) => k == 'youtube' ? 'YouTube' : k == 'tv' ? 'TV' : k == 'radio' ? 'Radios' : k;
}

class _Banner extends StatelessWidget {
  const _Banner({required this.total, required this.active, required this.bad, required this.loading});
  final int total;
  final int active;
  final int bad;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    Widget stat(int n, String label) => Expanded(
          child: Column(children: [
            TweenAnimationBuilder<int>(
              tween: IntTween(begin: 0, end: n),
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) =>
                  Text('$v', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
            ),
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.white70)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(gradient: kBrandGradient, borderRadius: BorderRadius.circular(20)),
      child: Column(children: [
        Row(children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 900),
            curve: Curves.elasticOut,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: const Icon(Icons.verified_user, size: 34, color: Colors.white),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Accès administrateur confirmé', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              Text('Le serveur a validé votre identité.', style: TextStyle(fontSize: 12, color: Colors.white70)),
            ]),
          ),
          if (loading) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
        ]),
        const SizedBox(height: 16),
        Row(children: [stat(total, 'Sources'), stat(active, 'Actives'), stat(bad, 'En erreur')]),
      ]),
    );
  }
}

/// Carte d'action : apparition progressive, léger effet d'appui.
class _ActionTile extends StatefulWidget {
  const _ActionTile({
    required this.index,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badge,
    this.badgeColor = Colors.white70,
  });
  final int index;
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? badge;
  final Color badgeColor;

  @override
  State<_ActionTile> createState() => _ActionTileState();
}

class _ActionTileState extends State<_ActionTile> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 350 + widget.index * 120),
      curve: Curves.easeOutCubic,
      builder: (_, v, child) =>
          Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * 20), child: child)),
      child: AnimatedScale(
        scale: _down ? .97 : 1,
        duration: const Duration(milliseconds: 120),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Material(
            color: kSurface,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: widget.onTap,
              onHighlightChanged: (h) => setState(() => _down = h),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: widget.color.withOpacity(.18),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(widget.icon, color: widget.color),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      const SizedBox(height: 2),
                      Text(widget.subtitle, style: const TextStyle(fontSize: 12, color: Colors.white60)),
                      if (widget.badge != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(widget.badge!,
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: widget.badgeColor)),
                        ),
                    ]),
                  ),
                  const Icon(Icons.chevron_right, color: Colors.white38),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

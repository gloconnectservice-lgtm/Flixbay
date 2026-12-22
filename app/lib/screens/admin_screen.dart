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

  @override
  void initState() {
    super.initState();
    _check = ref.read(sessionProvider.notifier).adminPing();
    _stats = _loadStats();
  }

  Future<List<Map<String, dynamic>>?> _loadStats() async {
    try {
      return await ref.read(adminApiProvider)?.sources();
    } catch (_) {
      return null;
    }
  }

  Future<void> _go(String path) async {
    HapticFeedback.selectionClick();
    await context.push(path);
    if (mounted) setState(() => _stats = _loadStats());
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
                  setState(() => _stats = _loadStats());
                  await _stats;
                },
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    _Banner(total: total, active: active, bad: bad, loading: st.connectionState != ConnectionState.done),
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
                      icon: Icons.settings_ethernet,
                      color: const Color(0xFF3E9BFF),
                      title: 'Moteur MovieBox',
                      subtitle: 'Régler et tester les appels MovieBoxEngine',
                      onTap: () => _go('/admin/engine'),
                    ),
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

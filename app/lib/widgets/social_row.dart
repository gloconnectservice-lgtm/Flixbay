import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

class _Net {
  const _Net(this.label, this.logo, {this.route, this.url});
  final String label;
  final String logo; // image dans assets/logos/
  final String? route; // écran interne
  final String? url; // site ou application externe
}

const _networks = <_Net>[
  _Net('YouTube', 'assets/logos/youtube.png', route: '/youtube'),
  _Net('Facebook', 'assets/logos/facebook.png', url: 'https://m.facebook.com'),
  _Net('Instagram', 'assets/logos/instagram.png', url: 'https://www.instagram.com'),
  _Net('TikTok', 'assets/logos/tiktok.png', url: 'https://www.tiktok.com'),
  _Net('Dailymotion', 'assets/logos/dailymotion.png', url: 'https://www.dailymotion.com'),
];

/// Ligne de raccourcis « réseaux » sur l'accueil, à la manière de Vidmate.
/// YouTube s'ouvre dans l'application ; les autres ouvrent le site ou l'application
/// du réseau (le visiteur s'y connecte avec son propre compte).
class SocialRow extends StatelessWidget {
  const SocialRow({super.key});

  Future<void> _open(BuildContext context, _Net n) async {
    if (n.route != null) {
      context.push(n.route!);
      return;
    }
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(n.url!), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Impossible d’ouvrir ${n.label}.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 96,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        itemCount: _networks.length,
        separatorBuilder: (_, __) => const SizedBox(width: 18),
        itemBuilder: (_, i) {
          final n = _networks[i];
          return InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _open(context, n),
            child: SizedBox(
              width: 66,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Image.asset(
                  n.logo,
                  width: 52,
                  height: 52,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, __, ___) => const SizedBox(
                    width: 52,
                    height: 52,
                    child: Icon(Icons.public),
                  ),
                ),
                const SizedBox(height: 6),
                Text(n.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11)),
              ]),
            ),
          );
        },
      ),
    );
  }
}

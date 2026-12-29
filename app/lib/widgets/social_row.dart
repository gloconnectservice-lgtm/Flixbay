import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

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
  _Net('Dailymotion', 'assets/logos/dailymotion.png', route: '/social?n=Dailymotion&u=https%3A%2F%2Fwww.dailymotion.com%2Ffr'),
];

/// Ligne de raccourcis « réseaux » sur l'accueil, à la manière de Vidmate.
/// YouTube et Dailymotion s'ouvrent dans leurs écrans de l'appli (défilement de vidéos) ;
/// Facebook, Instagram et TikTok s'ouvrent dans une page intégrée à l'appli (route /social),
/// où le visiteur se connecte avec son propre compte. Un bouton permet d'ouvrir l'application d'origine.
class SocialRow extends StatelessWidget {
  const SocialRow({super.key});

  void _open(BuildContext context, _Net n) {
    if (n.route != null) {
      context.push(n.route!);
      return;
    }
    context.push('/social?n=${Uri.encodeQueryComponent(n.label)}&u=${Uri.encodeQueryComponent(n.url!)}');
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

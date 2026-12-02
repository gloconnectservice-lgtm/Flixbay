import 'package:flutter/material.dart';
import '../core/theme.dart';

/// Pictogramme : carré arrondi dégradé rouge/noir, bouton lecture et vague (la "baie").
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 32});
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _MarkPainter());
}

class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final w = s.width;
    final u = w / 512; // unité de référence du logo SVG
    final box = Rect.fromLTWH(0, 0, w, w);
    final tile = RRect.fromRectAndRadius(box, Radius.circular(123 * u));

    c.save();
    c.clipRRect(tile);

    // Fond dégradé rouge vif -> rouge sombre -> noir
    c.drawRect(
        box,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF0283F), Color(0xFF8A0F1B), Color(0xFF1C0509)],
            stops: [0, 0.5, 1],
          ).createShader(box));

    // Reflet en haut à gauche
    c.drawRect(
        box,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.56, -0.7),
            radius: 0.9,
            colors: [Colors.white.withOpacity(0.35), Colors.white.withOpacity(0)],
          ).createShader(box));

    // Halo derrière le bouton lecture
    final glowC = Offset(270 * u, 228 * u);
    c.drawCircle(
        glowC,
        170 * u,
        Paint()
          ..shader = RadialGradient(colors: [
            Colors.white.withOpacity(0.28),
            Colors.white.withOpacity(0)
          ]).createShader(Rect.fromCircle(center: glowC, radius: 170 * u)));

    // Bouton lecture : coins arrondis, dégradé blanc -> rose, ombre portée
    final play = Path()
      ..moveTo(212 * u, 148 * u)
      ..lineTo(356 * u, 232 * u)
      ..lineTo(212 * u, 316 * u)
      ..close();
    c.drawPath(
        play.shift(Offset(0, 12 * u)),
        Paint()
          ..color = Colors.black.withOpacity(0.5)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 12 * u));
    final playShader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Colors.white, Color(0xFFFFC9CF)],
    ).createShader(Rect.fromLTWH(190 * u, 126 * u, 190 * u, 212 * u));
    c.drawPath(play, Paint()..shader = playShader);
    c.drawPath(
        play,
        Paint()
          ..shader = playShader
          ..style = PaintingStyle.stroke
          ..strokeWidth = 44 * u
          ..strokeJoin = StrokeJoin.round);

    // Deux vagues : la baie
    Path wave(double y) {
      final p = Path()..moveTo(92 * u, y * u);
      for (var i = 0; i < 4; i++) {
        p.relativeQuadraticBezierTo(
            41 * u, (i.isEven ? -34 : 34) * u, 82 * u, 0);
      }
      return p;
    }

    Paint stroke(double width, double opacity) => Paint()
      ..color = Colors.white.withOpacity(opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = width * u
      ..strokeCap = StrokeCap.round;
    c.drawPath(wave(398), stroke(24, 1));
    c.drawPath(wave(442), stroke(22, 0.45));

    c.restore();
  }

  @override
  bool shouldRepaint(_) => false;
}

/// Logo complet : pictogramme + mot-symbole FLIXBAY.
class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 28});
  final double size;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        LogoMark(size: size),
        SizedBox(width: size * 0.3),
        Text.rich(TextSpan(
          style: TextStyle(
              fontSize: size * 0.75,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.5),
          children: const [
            TextSpan(text: 'FLIX', style: TextStyle(color: Colors.white)),
            TextSpan(text: 'BAY', style: TextStyle(color: kRed)),
          ],
        )),
      ]);
}

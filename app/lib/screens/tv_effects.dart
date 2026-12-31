import 'dart:math';
import 'package:flutter/material.dart';
import '../core/theme.dart';

/// Ondes animées : lecture au repos, anneaux tournants pendant le chargement.
class TvTuner extends StatefulWidget {
  const TvTuner({super.key, this.onTap});
  final VoidCallback? onTap;

  @override
  State<TvTuner> createState() => _TvTunerState();
}

class _TvTunerState extends State<TvTuner> with SingleTickerProviderStateMixin {
  late final AnimationController _a =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  Widget _bars(double t) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < 3; i++)
          Container(
            width: 4,
            height: 12 + 24 * sin((t + i / 3) * 2 * pi).abs(),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(color: kRed, borderRadius: BorderRadius.circular(2)),
          ),
      ]);

  @override
  Widget build(BuildContext context) => Center(
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedBuilder(
            animation: _a,
            builder: (_, __) => widget.onTap != null
                ? Row(mainAxisSize: MainAxisSize.min, children: [
                    _bars(_a.value),
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Icon(Icons.play_arrow_rounded, size: 52, color: Colors.white),
                    ),
                    _bars(_a.value + .5),
                  ])
                : SizedBox(
                    width: 76,
                    height: 76,
                    child: Stack(alignment: Alignment.center, children: [
                      for (var i = 0; i < 3; i++)
                        Transform.rotate(
                          angle: _a.value * 2 * pi * (i.isEven ? 1 : -1) + i * 2,
                          child: SizedBox(
                            width: 76 - i * 20,
                            height: 76 - i * 20,
                            child: const CircularProgressIndicator(
                                value: .6, strokeWidth: 4, color: kRed),
                          ),
                        ),
                    ]),
                  ),
          ),
        ),
      );
}

/// L'écran noir s'ouvre depuis le milieu, comme un téléviseur qui s'allume.
class TvOpen extends StatelessWidget {
  const TvOpen({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        child,
        IgnorePointer(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 1, end: 0),
            duration: const Duration(milliseconds: 800),
            curve: Curves.easeInCubic,
            builder: (_, v, __) => Column(children: [
              Expanded(
                child: FractionallySizedBox(
                  heightFactor: v,
                  widthFactor: 1,
                  alignment: Alignment.topCenter,
                  child: const ColoredBox(color: Colors.black),
                ),
              ),
              Expanded(
                child: FractionallySizedBox(
                  heightFactor: v,
                  widthFactor: 1,
                  alignment: Alignment.bottomCenter,
                  child: const ColoredBox(color: Colors.black),
                ),
              ),
            ]),
          ),
        ),
      ]);
}

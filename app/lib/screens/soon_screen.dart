import 'package:flutter/material.dart';
import '../core/theme.dart';

/// Section pas encore active.
class SoonScreen extends StatelessWidget {
  const SoonScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('BD et mangas')),
        body: Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF3A0050), Colors.black, Color(0xFF5A0008)]),
          ),
          child: const Padding(
            padding: EdgeInsets.all(32),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.auto_stories, size: 90, color: kRed),
              SizedBox(height: 28),
              Text('BIENTÔT SUR VOS ÉCRANS',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 2)),
              SizedBox(height: 16),
              Text('Vos héros préparent leur entrée.\nLes BD et mangas arrivent très prochainement.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, color: Colors.white70)),
            ]),
          ),
        ),
      );
}

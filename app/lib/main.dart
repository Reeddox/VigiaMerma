import 'package:flutter/material.dart';

import 'config.dart';

void main() {
  runApp(const VigiaMermaApp());
}

/// Raíz de la app. Por ahora solo define el tema; las pantallas se agregan
/// en los pasos siguientes (ver ESPECIFICACION.md).
class VigiaMermaApp extends StatelessWidget {
  const VigiaMermaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VigiaMerma',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(colorBase)),
      ),
      home: const Scaffold(body: Center(child: Text('VigiaMerma'))),
    );
  }
}

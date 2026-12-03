import 'package:flutter/material.dart';

import '../estado/sesion.dart';

/// Aviso para un operativo sin áreas asignadas (RF-38). Va dentro de una
/// lista que se puede deslizar hacia abajo para recargar.
class AvisoSinAreas extends StatelessWidget {
  const AvisoSinAreas({super.key});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return ListView(
      key: const ValueKey('aviso_sin_areas'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(32),
      children: [
        const SizedBox(height: 60),
        Icon(
          Icons.badge_outlined,
          size: 48,
          color: tema.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(height: 16),
        Text(
          Sesion.mensajeSinAreas,
          textAlign: TextAlign.center,
          style: tema.textTheme.bodyLarge,
        ),
        const SizedBox(height: 8),
        Text(
          'Cuando te las asignen, desliza hacia abajo para actualizar.',
          textAlign: TextAlign.center,
          style: tema.textTheme.bodySmall,
        ),
      ],
    );
  }
}

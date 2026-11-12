import 'package:flutter/material.dart';

import '../estado/sesion.dart';

/// Pantalla provisoria que se muestra tras iniciar sesión, hasta que esté el
/// listado priorizado. Muestra el usuario y permite cerrar sesión.
class PantallaTemporal extends StatelessWidget {
  const PantallaTemporal({super.key, required this.sesion});

  final Sesion sesion;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final usuario = sesion.usuario;

    return Scaffold(
      appBar: AppBar(title: const Text('VigiaMerma')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.account_circle_outlined,
                size: 72,
                color: tema.colorScheme.primary,
              ),
              const SizedBox(height: 12),
              Text(usuario?.nombre ?? '', style: tema.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                usuario?.rolLegible ?? '',
                style: tema.textTheme.titleMedium?.copyWith(
                  color: tema.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 32),
              FilledButton.tonalIcon(
                key: const ValueKey('boton_cerrar_sesion'),
                onPressed: sesion.cerrarSesion,
                icon: const Icon(Icons.logout),
                label: const Text('Cerrar sesión'),
              ),
              const SizedBox(height: 32),
              Text(
                'Pantalla provisoria: el listado de riesgo se agrega en el '
                'siguiente paso.',
                textAlign: TextAlign.center,
                style: tema.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

/// Mensaje de error a pantalla completa, con botón para reintentar.
class VistaError extends StatelessWidget {
  const VistaError({
    super.key,
    required this.mensaje,
    this.icono = Icons.cloud_off_outlined,
    this.alReintentar,
  });

  final String mensaje;
  final IconData icono;

  /// Si es `null`, no se muestra el botón *Reintentar* (por ejemplo, en un
  /// 404, donde reintentar no cambia nada).
  final VoidCallback? alReintentar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icono, size: 48, color: tema.colorScheme.onSurfaceVariant),
            const SizedBox(height: 16),
            Text(
              mensaje,
              key: const ValueKey('mensaje_error'),
              textAlign: TextAlign.center,
              style: tema.textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            if (alReintentar != null)
              FilledButton.tonal(
                onPressed: alReintentar,
                child: const Text('Reintentar'),
              )
            else if (Navigator.of(context).canPop())
              FilledButton.tonal(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Volver'),
              ),
          ],
        ),
      ),
    );
  }
}

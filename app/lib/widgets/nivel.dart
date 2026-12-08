import 'package:flutter/material.dart';

import '../modelos/nivel_riesgo.dart';
import '../utilidades/lenguaje.dart';

/// Color de fondo de cada nivel: alto rojo, medio ámbar, bajo verde.
Color colorNivel(NivelRiesgo nivel) => switch (nivel) {
  NivelRiesgo.alto => const Color(0xFFC62828),
  NivelRiesgo.medio => const Color(0xFFFFB300),
  NivelRiesgo.bajo => const Color(0xFF2E7D32),
};

/// Color de texto que se lee bien sobre [colorNivel].
Color colorSobreNivel(NivelRiesgo nivel) =>
    nivel == NivelRiesgo.medio ? Colors.black87 : Colors.white;

/// Color para escribir con el color del nivel sobre fondo claro (el ámbar
/// puro se lee mal sobre blanco).
Color colorTextoNivel(NivelRiesgo nivel) => switch (nivel) {
  NivelRiesgo.alto => const Color(0xFFC62828),
  NivelRiesgo.medio => const Color(0xFF9A6700),
  NivelRiesgo.bajo => const Color(0xFF2E7D32),
};

String etiquetaNivel(NivelRiesgo nivel) => switch (nivel) {
  NivelRiesgo.alto => 'Alto',
  NivelRiesgo.medio => 'Medio',
  NivelRiesgo.bajo => 'Bajo',
};

/// Punto del color del nivel y la palabra: `● Riesgo alto`. El color nunca va
/// solo, para quien no distingue bien los colores.
class MarcaNivel extends StatelessWidget {
  const MarcaNivel(this.nivel, {super.key, this.estilo});

  final NivelRiesgo nivel;
  final TextStyle? estilo;

  @override
  Widget build(BuildContext context) {
    final base = estilo ?? Theme.of(context).textTheme.bodyMedium;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: colorNivel(nivel),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          textoNivel(nivel),
          style: base?.copyWith(
            color: colorTextoNivel(nivel),
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// Pastilla con el nombre del nivel sobre su color.
class EtiquetaNivel extends StatelessWidget {
  const EtiquetaNivel(this.nivel, {super.key});

  final NivelRiesgo nivel;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: colorNivel(nivel),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        etiquetaNivel(nivel),
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: colorSobreNivel(nivel),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Etiqueta gris «Sin historial»: el producto no tiene días con inventario en
/// la ventana de la VPD, así que no tiene índice ni nivel.
class EtiquetaSinHistorial extends StatelessWidget {
  const EtiquetaSinHistorial({super.key});

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: esquema.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        'Sin historial',
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: esquema.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

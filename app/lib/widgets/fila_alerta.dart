import 'package:flutter/material.dart';

import '../modelos/alerta.dart';
import '../modelos/nivel_riesgo.dart';
import '../utilidades/formato.dart';
import 'nivel.dart';

String etiquetaEstado(EstadoAlerta estado) => switch (estado) {
  EstadoAlerta.pendiente => 'Pendiente',
  EstadoAlerta.revisada => 'Revisada',
  EstadoAlerta.atendida => 'Atendida',
};

/// Colores de cada estado, los mismos de los niveles: pendiente rojo,
/// revisada ámbar y atendida verde.
NivelRiesgo _colorEstado(EstadoAlerta estado) => switch (estado) {
  EstadoAlerta.pendiente => NivelRiesgo.alto,
  EstadoAlerta.revisada => NivelRiesgo.medio,
  EstadoAlerta.atendida => NivelRiesgo.bajo,
};

/// Una alerta de riesgo alto (RF-36): producto, IR, unidades en riesgo,
/// estado y los botones *Revisada* y *Atendida*.
class FilaAlerta extends StatelessWidget {
  const FilaAlerta({
    super.key,
    required this.alerta,
    required this.enProceso,
    required this.alCambiarEstado,
    this.alTocar,
  });

  final Alerta alerta;

  /// `true` mientras se envía un cambio de estado: los botones se
  /// desactivan para no mandarlo dos veces.
  final bool enProceso;
  final void Function(EstadoAlerta estado) alCambiarEstado;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final a = alerta;
    final colorEstado = _colorEstado(a.estado);
    final secundario = tema.textTheme.bodySmall?.copyWith(
      color: tema.colorScheme.onSurfaceVariant,
    );
    // La alerta no trae la unidad de medida: se muestra el número solo, con
    // un decimal si no es entero (productos en kg).
    final ur = formatearNumero(
      a.unidadesRiesgo,
      decimales: a.unidadesRiesgo == a.unidadesRiesgo.roundToDouble() ? 0 : 1,
    );

    return Card(
      key: ValueKey('alerta_${a.alertaId}'),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alTocar,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: colorNivel(colorEstado), width: 6),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          a.descripcion,
                          style: tema.textTheme.titleMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'SKU ${a.sku} · ${a.categoria}',
                          style: secundario,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _EtiquetaEstado(
                    key: ValueKey('estado_alerta_${a.alertaId}'),
                    estado: a.estado,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${formatearPorcentaje(a.indiceRiesgo)} en riesgo · '
                '$ur unidades en riesgo · ${formatearFecha(a.fecha)}',
                style: tema.textTheme.bodyMedium,
              ),
              if (a.estado != EstadoAlerta.pendiente)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    '${etiquetaEstado(a.estado)}'
                    '${a.atendidaPor == null ? '' : ' por ${a.atendidaPor}'}'
                    ' el ${formatearFechaHora(a.actualizadaEn.toLocal())}',
                    key: ValueKey('detalle_estado_${a.alertaId}'),
                    style: secundario,
                  ),
                ),
              // Wrap: con letra grande, los botones bajan a otra línea en vez
              // de desbordarse.
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                children: [
                  if (enProceso)
                    const Padding(
                      padding: EdgeInsets.only(right: 4),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  TextButton.icon(
                    key: ValueKey('revisada_${a.alertaId}'),
                    onPressed: enProceso || a.estado != EstadoAlerta.pendiente
                        ? null
                        : () => alCambiarEstado(EstadoAlerta.revisada),
                    icon: const Icon(Icons.visibility_outlined, size: 18),
                    label: const Text('Revisada'),
                  ),
                  FilledButton.tonalIcon(
                    key: ValueKey('atendida_${a.alertaId}'),
                    onPressed: enProceso || a.estado == EstadoAlerta.atendida
                        ? null
                        : () => alCambiarEstado(EstadoAlerta.atendida),
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('Atendida'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EtiquetaEstado extends StatelessWidget {
  const _EtiquetaEstado({super.key, required this.estado});

  final EstadoAlerta estado;

  @override
  Widget build(BuildContext context) {
    final color = _colorEstado(estado);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: colorNivel(color),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        etiquetaEstado(estado),
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: colorSobreNivel(color),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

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

/// Qué se hizo con la alerta, por ejemplo
/// `Atendida por Ana: retiro de 10 u. · 12-11-2026 10:15`.
///
/// Las alertas atendidas antes de que se registrara la acción no la traen:
/// para ellas se muestra solo quién y cuándo.
String textoEstado(Alerta a) {
  final quien = a.atendidaPor == null ? '' : ' por ${a.atendidaPor}';
  final cuando = formatearFechaHora(a.actualizadaEn.toLocal());
  final accion = a.accion;
  if (a.estado != EstadoAlerta.atendida || accion == null) {
    return '${etiquetaEstado(a.estado)}$quien el $cuando';
  }
  final unidades = a.unidadesAccion;
  final hecho = accion == AccionAlerta.sinAccion || unidades == null
      ? accion.etiqueta.toLowerCase()
      : '${accion.etiqueta.toLowerCase()} de '
            '${formatearCantidad(unidades, a.unidadMedida)}';
  return 'Atendida$quien: $hecho · $cuando';
}

/// Una alerta (RF-36, RF-39): producto y área, si fue automática o enviada
/// por la jefatura, la instrucción con su comentario y lote, el estado con lo
/// que se hizo, y los botones *Revisada* y *Atendida*.
class FilaAlerta extends StatelessWidget {
  const FilaAlerta({
    super.key,
    required this.alerta,
    required this.enProceso,
    required this.alRevisar,
    required this.alAtender,
    this.alTocar,
  });

  final Alerta alerta;

  /// `true` mientras se envía un cambio de estado: los botones se
  /// desactivan para no mandarlo dos veces.
  final bool enProceso;
  final VoidCallback alRevisar;

  /// Abre el formulario de atención.
  final VoidCallback alAtender;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final a = alerta;
    final colorEstado = _colorEstado(a.estado);
    final secundario = tema.textTheme.bodySmall?.copyWith(
      color: tema.colorScheme.onSurfaceVariant,
    );
    final ur = formatearCantidad(a.unidadesRiesgo, a.unidadMedida);
    final deJefatura = a.origen == OrigenAlerta.jefatura;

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
                          'SKU ${a.sku} · Área ${a.categoria}',
                          key: ValueKey('area_alerta_${a.alertaId}'),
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
              const SizedBox(height: 4),
              Row(
                key: ValueKey('origen_alerta_${a.alertaId}'),
                children: [
                  Icon(
                    deJefatura ? Icons.campaign_outlined : Icons.auto_graph,
                    size: 16,
                    color: tema.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      deJefatura
                          ? 'Enviada por la jefatura'
                          : 'Automática por riesgo alto',
                      style: secundario,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${formatearPorcentaje(a.indiceRiesgo)} en riesgo · '
                '$ur en riesgo · ${formatearFecha(a.fecha)}',
                style: tema.textTheme.bodyMedium,
              ),
              if (a.instruccion != null) _Instruccion(alerta: a),
              if (a.estado != EstadoAlerta.pendiente)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    textoEstado(a),
                    key: ValueKey('detalle_estado_${a.alertaId}'),
                    style: secundario,
                  ),
                ),
              if (a.estado == EstadoAlerta.atendida &&
                  a.comentarioAtencion != null)
                Text(
                  '“${a.comentarioAtencion}”',
                  key: ValueKey('comentario_atencion_${a.alertaId}'),
                  style: secundario?.copyWith(fontStyle: FontStyle.italic),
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
                        : alRevisar,
                    icon: const Icon(Icons.visibility_outlined, size: 18),
                    label: const Text('Revisada'),
                  ),
                  FilledButton.tonalIcon(
                    key: ValueKey('atendida_${a.alertaId}'),
                    onPressed: enProceso || a.estado == EstadoAlerta.atendida
                        ? null
                        : alAtender,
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

/// Recuadro con la instrucción de la jefatura: qué hacer, el lote, quién la
/// envió y cuándo, y el comentario.
class _Instruccion extends StatelessWidget {
  const _Instruccion({required this.alerta});

  final Alerta alerta;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final a = alerta;
    final estilo = tema.textTheme.bodySmall?.copyWith(
      color: esquema.onSecondaryContainer,
    );
    final enviada = [
      'Enviada por ${a.enviadaPor ?? 'la jefatura'}',
      if (a.enviadaEn != null)
        'el ${formatearFechaHora(a.enviadaEn!.toLocal())}',
    ].join(' ');

    return Container(
      key: ValueKey('instruccion_${a.alertaId}'),
      width: double.infinity,
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: esquema.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              a.instruccion!.etiqueta,
              if (a.lote != null) 'lote ${a.lote}',
            ].join(' · '),
            style: tema.textTheme.titleSmall?.copyWith(
              color: esquema.onSecondaryContainer,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(enviada, style: estilo),
          if (a.comentario != null)
            Text(
              '“${a.comentario}”',
              style: estilo?.copyWith(fontStyle: FontStyle.italic),
            ),
        ],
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

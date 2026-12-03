import 'package:flutter/material.dart';

import '../modelos/alerta.dart';
import '../modelos/listado_riesgo.dart';
import '../utilidades/formato.dart';
import '../utilidades/lenguaje.dart';
import 'nivel.dart';

String etiquetaEstado(EstadoAlerta estado) => switch (estado) {
  EstadoAlerta.pendiente => 'Pendiente',
  EstadoAlerta.revisada => 'Vista',
  EstadoAlerta.atendida => 'Hecha',
};

/// `12-11 09:10`.
String _cuando(DateTime instante) {
  final local = instante.toLocal();
  return '${formatearDiaMes(local)} ${formatearHora(local)}';
}

/// Qué hay que hacer con la alerta, en una frase (RF-36, RF-39).
///
/// - Con instrucción de la jefatura, la instrucción va primero: `Retirar el
///   lote LC-1`, `Rebajar este producto`.
/// - Automática, con los datos actuales del listado ([producto]): `Retirar
///   22 u. hoy`, `45 u. no se venderían antes del retiro (14-11)`.
/// - Si el producto no está en el listado, con las unidades de la alerta y
///   sin fecha: `22 u. no alcanzarían a venderse`.
String fraseAlerta(Alerta a, ProductoRiesgo? producto, DateTime? fechaRetiro) {
  final instruccion = a.instruccion;
  if (instruccion != null) {
    return a.lote == null
        ? '${instruccion.etiqueta} este producto'
        : '${instruccion.etiqueta} el lote ${a.lote}';
  }
  if (producto != null) {
    return fraseAccion(
      ur: producto.ur,
      unidadMedida: producto.unidadMedida,
      dhr: producto.dhr,
      fechaRetiro: fechaRetiro,
      stock: producto.stock,
    );
  }
  return textoUnidadesEnRiesgo(a.unidadesRiesgo, a.unidadMedida);
}

/// Quién la vio o qué se hizo: `Vista por Ana Carnes, 12-11 09:10` o `Hecha
/// por Ana Carnes: retiro de 10 u. · 12-11 10:15`.
///
/// Las alertas atendidas antes de que se registrara la acción no la traen:
/// para ellas se muestra solo quién y cuándo.
String textoEstado(Alerta a) {
  final quien = a.atendidaPor == null ? '' : ' por ${a.atendidaPor}';
  final cuando = _cuando(a.actualizadaEn);
  final accion = a.accion;
  if (a.estado != EstadoAlerta.atendida || accion == null) {
    return '${etiquetaEstado(a.estado)}$quien, $cuando';
  }
  final unidades = a.unidadesAccion;
  final hecho = accion == AccionAlerta.sinAccion || unidades == null
      ? accion.etiqueta.toLowerCase()
      : '${accion.etiqueta.toLowerCase()} de '
            '${formatearCantidad(unidades, a.unidadMedida)}';
  return 'Hecha$quien: $hecho · $cuando';
}

/// Una alerta como tarea (RF-36, RF-39). Sin atender: qué hacer en una frase,
/// el producto y el área, la instrucción y el comentario de la jefatura, el
/// nivel, las unidades y la fecha de retiro actuales, y el botón *Listo*.
/// Hecha: en gris con ✓ y lo que se hizo.
///
/// El color principal de la app marca lo que falta por hacer; el rojo, el
/// ámbar y el verde quedan solo para el nivel de riesgo.
class FilaAlerta extends StatelessWidget {
  const FilaAlerta({
    super.key,
    required this.alerta,
    required this.enProceso,
    required this.alListo,
    this.producto,
    this.fechaRetiro,
    this.alTocar,
  });

  final Alerta alerta;

  /// El producto en el listado actual; `null` si no está o no cargó.
  final ProductoRiesgo? producto;
  final DateTime? fechaRetiro;

  /// `true` mientras se envía un cambio o se preparan los datos del
  /// formulario: el botón se desactiva para no mandarlo dos veces.
  final bool enProceso;

  /// Abre el formulario de atención.
  final VoidCallback alListo;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    final hecha = alerta.estado == EstadoAlerta.atendida;
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    return Card(
      key: ValueKey('alerta_${alerta.alertaId}'),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      clipBehavior: Clip.antiAlias,
      color: hecha ? esquema.surfaceContainerHighest : null,
      child: InkWell(
        onTap: alTocar,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                color: hecha ? esquema.outline : esquema.primary,
                width: 6,
              ),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: hecha ? _hecha(context) : _porHacer(context),
        ),
      ),
    );
  }

  Widget _porHacer(BuildContext context) {
    final tema = Theme.of(context);
    final a = alerta;
    final p = producto;
    final secundario = tema.textTheme.bodyMedium?.copyWith(
      color: tema.colorScheme.onSurfaceVariant,
    );
    final unidades = p?.ur ?? a.unidadesRiesgo;
    final unidadMedida = p?.unidadMedida ?? a.unidadMedida;
    final deJefatura = a.origen == OrigenAlerta.jefatura;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              deJefatura ? Icons.campaign_outlined : Icons.task_alt,
              key: ValueKey('origen_alerta_${a.alertaId}'),
              color: tema.colorScheme.primary,
              semanticLabel: deJefatura
                  ? 'Enviada por la jefatura'
                  : 'Aviso automático por riesgo',
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                fraseAlerta(a, p, fechaRetiro),
                key: ValueKey('que_hacer_${a.alertaId}'),
                style: tema.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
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
        Text(
          '${a.descripcion} · ${a.categoria}',
          key: ValueKey('area_alerta_${a.alertaId}'),
          style: tema.textTheme.bodyLarge,
        ),
        if (deJefatura) _Instruccion(alerta: a),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (p != null) MarcaNivel(p.nivel),
            Text(
              '${p == null ? '' : '· '}'
              '${formatearCantidad(unidades, unidadMedida)} en riesgo',
              style: secundario,
            ),
            if (fechaRetiro != null)
              Text('· retiro ${formatearDiaMes(fechaRetiro!)}', style: secundario),
          ],
        ),
        if (a.estado == EstadoAlerta.revisada)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Icon(
                  Icons.visibility_outlined,
                  size: 18,
                  color: tema.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    textoEstado(a),
                    key: ValueKey('detalle_estado_${a.alertaId}'),
                    style: secundario,
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            key: ValueKey('listo_${a.alertaId}'),
            onPressed: enProceso ? null : alListo,
            icon: enProceso
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check),
            label: const Text('Listo'),
          ),
        ),
      ],
    );
  }

  Widget _hecha(BuildContext context) {
    final tema = Theme.of(context);
    final a = alerta;
    final gris = tema.colorScheme.onSurfaceVariant;
    final estilo = tema.textTheme.bodyMedium?.copyWith(color: gris);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.check_circle,
          key: ValueKey('estado_alerta_${a.alertaId}'),
          color: gris,
          semanticLabel: 'Hecha',
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${a.descripcion} · ${a.categoria}',
                key: ValueKey('area_alerta_${a.alertaId}'),
                style: tema.textTheme.titleMedium?.copyWith(color: gris),
              ),
              Text(
                textoEstado(a),
                key: ValueKey('detalle_estado_${a.alertaId}'),
                style: estilo,
              ),
              if (a.instruccion != null)
                Text('Instrucción: ${fraseAlerta(a, null, null)}', style: estilo),
              if (a.comentarioAtencion != null)
                Text(
                  '“${a.comentarioAtencion}”',
                  key: ValueKey('comentario_atencion_${a.alertaId}'),
                  style: estilo?.copyWith(fontStyle: FontStyle.italic),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// La instrucción de la jefatura: su comentario y quién la envió y cuándo.
class _Instruccion extends StatelessWidget {
  const _Instruccion({required this.alerta});

  final Alerta alerta;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final a = alerta;
    final estilo = tema.textTheme.bodyMedium?.copyWith(
      color: esquema.onSecondaryContainer,
    );
    final enviada = [
      'Enviada por ${a.enviadaPor ?? 'la jefatura'}',
      if (a.enviadaEn != null) _cuando(a.enviadaEn!),
    ].join(', ');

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
          if (a.comentario != null)
            Text(
              '“${a.comentario}”',
              style: tema.textTheme.bodyLarge?.copyWith(
                color: esquema.onSecondaryContainer,
                fontStyle: FontStyle.italic,
              ),
            ),
          Text(enviada, style: estilo),
        ],
      ),
    );
  }
}

/// Estado de una alerta sin atender, en el color principal (no en los
/// colores del nivel).
class _EtiquetaEstado extends StatelessWidget {
  const _EtiquetaEstado({super.key, required this.estado});

  final EstadoAlerta estado;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: esquema.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        etiquetaEstado(estado),
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: esquema.onPrimaryContainer,
        ),
      ),
    );
  }
}

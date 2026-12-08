import 'dart:async';

import 'package:flutter/material.dart';

import '../modelos/producto.dart';
import '../servicios/cliente_api.dart';
import '../servicios/errores_api.dart';
import '../utilidades/formato.dart';
import '../utilidades/lenguaje.dart';
import '../widgets/formulario_enviar_alerta.dart';
import '../widgets/nivel.dart';
import '../widgets/vista_error.dart';
import 'pantalla_historial.dart';

/// Texto para los datos que vienen en `null`.
const sinDato = '—';

/// Detalle de un producto (RF-03, RF-04, RF-27, RF-34), en el orden en que lo
/// necesita el personal de sala: qué hacer (la frase de riesgo y los lotes a
/// retirar), por qué está en riesgo (los indicadores en lenguaje simple), los
/// últimos 30 días con el historial y, plegado al final, cómo se calcula.
class PantallaDetalle extends StatefulWidget {
  const PantallaDetalle({
    super.key,
    required this.api,
    required this.sku,
    this.descripcion,
    this.puedeEnviarAlertas = false,
    this.alEnviarAlerta,
  });

  final ClienteApi api;
  final String sku;

  /// Muestra el botón "Enviar alerta al área" (jefatura y administrador,
  /// RF-39).
  final bool puedeEnviarAlertas;

  /// Se llama después de enviar una alerta, para que la pestaña de alertas
  /// se recargue al volver a ella.
  final VoidCallback? alEnviarAlerta;

  /// Nombre conocido de antemano (por ejemplo, desde el listado), para
  /// mostrarlo en la barra mientras carga.
  final String? descripcion;

  @override
  State<PantallaDetalle> createState() => _PantallaDetalleState();
}

class _PantallaDetalleState extends State<PantallaDetalle> {
  DetalleProducto? _detalle;
  String? _error;
  bool _noEncontrado = false;
  bool _cargando = false;

  @override
  void initState() {
    super.initState();
    unawaited(_cargar());
  }

  Future<void> _cargar() async {
    if (_cargando) return;
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final detalle = await widget.api.obtenerProducto(widget.sku);
      if (!mounted) return;
      setState(() => _detalle = detalle);
    } on ErrorNoAutorizado {
      // La sesión se cierra sola y esta pantalla se va a cerrar.
    } on ErrorApi catch (e) {
      if (!mounted) return;
      final noEncontrado = e is ErrorServidor && e.noEncontrado;
      setState(() {
        _noEncontrado = noEncontrado;
        _error = noEncontrado
            ? 'No se encontró el producto con SKU ${widget.sku}. '
                  'Puede que ya no esté en el catálogo de la sucursal.'
            : e.mensaje;
      });
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _verHistorial(DetalleProducto d) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PantallaHistorial(
          api: widget.api,
          sku: d.sku,
          descripcion: d.descripcion,
          unidadMedida: d.unidadMedida,
        ),
      ),
    );
  }

  Future<void> _enviarAlerta(DetalleProducto d) async {
    final alerta = await pedirEnvioAlerta(
      context,
      api: widget.api,
      producto: d,
    );
    if (alerta == null || !mounted) return;
    widget.alEnviarAlerta?.call();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('Alerta enviada al área ${alerta.categoria}')),
      );
  }

  @override
  Widget build(BuildContext context) {
    final titulo = _detalle?.descripcion ?? widget.descripcion ?? 'Producto';
    return Scaffold(
      appBar: AppBar(
        title: Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: _cuerpo(context),
    );
  }

  Widget _cuerpo(BuildContext context) {
    final d = _detalle;
    if (d == null) {
      if (_error != null) {
        return VistaError(
          mensaje: _error!,
          icono: _noEncontrado ? Icons.search_off : Icons.cloud_off_outlined,
          alReintentar: _noEncontrado ? null : _cargar,
        );
      }
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: _cargar,
      // SingleChildScrollView (y no ListView) para que todo el contenido se
      // construya de una vez: es corto y así los lotes siempre existen.
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Encabezado(detalle: d),
            const SizedBox(height: 16),
            const _Titulo('Qué hacer'),
            _QueHacer(detalle: d),
            const SizedBox(height: 20),
            const _Titulo('¿Por qué está en riesgo?'),
            _Razones(detalle: d),
            const SizedBox(height: 20),
            const _Titulo('Últimos 30 días'),
            _Merma(detalle: d),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              key: const ValueKey('boton_historial'),
              onPressed: () => _verHistorial(d),
              icon: const Icon(Icons.bar_chart),
              label: const Text('Ver historial'),
            ),
            if (widget.puedeEnviarAlertas) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const ValueKey('boton_enviar_alerta'),
                onPressed: () => _enviarAlerta(d),
                icon: const Icon(Icons.campaign_outlined),
                label: const Text('Enviar alerta al área'),
              ),
            ],
            const SizedBox(height: 12),
            _ComoSeCalcula(detalle: d),
          ],
        ),
      ),
    );
  }
}

/// Qué hacer con el producto, en palabras.
String fraseRiesgo(DetalleProducto d) {
  if (d.sinHistorial) {
    return 'Este producto todavía no tiene días de venta suficientes para '
        'calcular su riesgo.';
  }
  final ur = d.ur;
  final stock = d.stock;
  if (ur == null || stock == null) {
    return 'Este producto todavía no tiene cálculo de riesgo.';
  }
  if (stock <= 0 || d.dhr == null) return 'No hay stock de este producto.';
  final dhr = d.dhr!;
  final fecha = d.fechaRetiro == null
      ? ''
      : ' (${formatearDiaMes(d.fechaRetiro!)})';
  if (ur <= 0) {
    return 'Con la venta actual, todo se vende antes del retiro$fecha.';
  }
  final cantidad = formatearCantidad(ur, d.unidadMedida);
  if (dhr < 0) {
    return 'Hay que retirar $cantidad hoy: el retiro está atrasado '
        '${textoDias(-dhr)}$fecha.';
  }
  if (dhr == 0) return 'Hay que retirar $cantidad hoy.';
  final verbo = !esKilos(d.unidadMedida) && ur.round() == 1
      ? 'no se vendería'
      : 'no se venderían';
  return '$cantidad $verbo antes del retiro$fecha. '
      'Retíralas ese día o rebájalas antes.';
}

/// Nombre, nivel en color y palabra, área y SKU.
class _Encabezado extends StatelessWidget {
  const _Encabezado({required this.detalle});

  final DetalleProducto detalle;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final d = detalle;
    final nivel = d.nivel;
    final secundario = tema.textTheme.bodyMedium?.copyWith(
      color: tema.colorScheme.onSurfaceVariant,
    );

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: nivel == null
                  ? tema.colorScheme.outlineVariant
                  : colorNivel(nivel),
              width: 6,
            ),
          ),
        ),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(d.descripcion, style: tema.textTheme.titleLarge),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (d.sinHistorial)
                  const EtiquetaSinHistorial(
                    key: ValueKey('etiqueta_sin_historial'),
                  )
                else if (nivel == null)
                  Text('Sin cálculo', style: tema.textTheme.bodyMedium)
                else
                  MarcaNivel(nivel, key: const ValueKey('nivel_detalle')),
                if (d.esParcial && d.diasHistorial != null)
                  Text(
                    textoHistorial(d.diasHistorial!),
                    key: const ValueKey('nota_historial'),
                    style: secundario?.copyWith(fontStyle: FontStyle.italic),
                  ),
                Text(
                  ['', d.categoria, 'SKU ${d.sku}', ?d.marca].join(' · '),
                  style: secundario,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        texto,
        style: tema.textTheme.titleMedium?.copyWith(
          color: tema.colorScheme.primary,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

/// La frase de riesgo y los lotes como tarjetas (RF-34): `Lote LC-A`,
/// `Vence 16-11 · retirar el 13-11` y `10 u. a retirar`.
class _QueHacer extends StatelessWidget {
  const _QueHacer({required this.detalle});

  final DetalleProducto detalle;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final d = detalle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          fraseRiesgo(d),
          key: const ValueKey('frase_riesgo'),
          style: tema.textTheme.titleMedium,
        ),
        const SizedBox(height: 10),
        if (d.lotes.isEmpty)
          Text('No hay lotes con stock.', style: tema.textTheme.bodyLarge)
        else
          Column(
            key: const ValueKey('lotes'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final l in d.lotes)
                TarjetaLote(lote: l, unidadMedida: d.unidadMedida),
            ],
          ),
      ],
    );
  }
}

/// Un lote: cuándo vence, cuándo retirarlo y cuánto habría que retirar. Si
/// hay algo que retirar, la tarjeta va resaltada en el color principal.
class TarjetaLote extends StatelessWidget {
  const TarjetaLote({super.key, required this.lote, required this.unidadMedida});

  final Lote lote;
  final String unidadMedida;

  /// `true` si hay unidades que retirar de este lote.
  bool get resaltada => lote.ur > 0;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final l = lote;
    final colorTexto = resaltada ? esquema.onPrimaryContainer : null;
    return Card(
      key: ValueKey('tarjeta_lote_${l.lote}'),
      margin: const EdgeInsets.only(bottom: 8),
      color: resaltada ? esquema.primaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Lote ${l.lote}',
              style: tema.textTheme.titleMedium?.copyWith(color: colorTexto),
            ),
            Text(
              'Vence ${formatearDiaMes(l.fechaVencimiento)} · '
              'retirar el ${formatearDiaMes(l.fechaRetiro)}',
              style: tema.textTheme.bodyLarge?.copyWith(color: colorTexto),
            ),
            const SizedBox(height: 4),
            Text(
              resaltada
                  ? '${formatearCantidad(l.ur, unidadMedida)} a retirar'
                  : 'Se vendería todo '
                        '(${formatearCantidad(l.stock, unidadMedida)})',
              key: ValueKey('a_retirar_${l.lote}'),
              style: tema.textTheme.titleMedium?.copyWith(
                color: colorTexto,
                fontWeight: resaltada ? FontWeight.bold : null,
              ),
            ),
            if (resaltada)
              Text(
                'De ${formatearCantidad(l.stock, unidadMedida)}, se '
                'venderían ${formatearCantidad(l.unidadesVendibles, unidadMedida)}',
                style: tema.textTheme.bodyMedium?.copyWith(color: colorTexto),
              ),
          ],
        ),
      ),
    );
  }
}

/// Los indicadores en lenguaje simple, sin siglas (RF-27).
class _Razones extends StatelessWidget {
  const _Razones({required this.detalle});

  final DetalleProducto detalle;

  @override
  Widget build(BuildContext context) {
    final d = detalle;
    final um = d.unidadMedida;
    final vence = d.fechaVencimiento;
    final parteDelStock = d.ir != null && (d.ur ?? 0) > 0 && d.stock != null
        ? '${textoParteDelStock(d.ir!)} de '
              '${formatearCantidad(d.stock!, um)}'
        : null;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            _Razon(
              clave: 'stock',
              icono: Icons.inventory_2_outlined,
              texto: d.stock == null
                  ? 'Todavía no se conoce el stock'
                  : 'Hay ${formatearCantidad(d.stock!, um)} en sala y bodega',
            ),
            _Razon(
              clave: 'vpd',
              icono: Icons.shopping_cart_outlined,
              texto: textoVenta(
                d.vpd,
                um,
                diasVpd: d.esParcial && d.diasHistorial != null
                    ? d.diasHistorial!
                    : d.diasVpd,
              ),
            ),
            _Razon(
              clave: 'vencimiento',
              icono: Icons.event_outlined,
              texto: vence == null
                  ? 'Sin fecha de vencimiento'
                  : 'El primer lote vence el ${formatearDiaMes(vence)}'
                        '${d.diasHastaVencimiento == null ? '' : ' (en ${textoDias(d.diasHastaVencimiento!)})'}',
            ),
            _Razon(
              clave: 'dhr',
              icono: Icons.schedule,
              texto: textoDiasParaRetiro(d.dhr, d.fechaRetiro),
            ),
            _Razon(
              clave: 'dc',
              icono: Icons.hourglass_bottom,
              texto: textoCobertura(d.dc, d.vpd),
            ),
            _Razon(
              clave: 'ur',
              icono: Icons.warning_amber_outlined,
              texto: textoUnidadesEnRiesgo(d.ur, um),
              detalle: parteDelStock,
              destacada: (d.ur ?? 0) > 0,
            ),
          ],
        ),
      ),
    );
  }
}

class _Razon extends StatelessWidget {
  const _Razon({
    required this.clave,
    required this.icono,
    required this.texto,
    this.detalle,
    this.destacada = false,
  });

  final String clave;
  final IconData icono;
  final String texto;
  final String? detalle;
  final bool destacada;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return ListTile(
      key: ValueKey('indicador_$clave'),
      leading: Icon(icono, color: tema.colorScheme.primary),
      title: Text(
        texto,
        style: tema.textTheme.bodyLarge?.copyWith(
          fontWeight: destacada ? FontWeight.bold : null,
        ),
      ),
      subtitle: detalle == null
          ? null
          : Text(
              detalle!,
              key: const ValueKey('ir_detalle'),
              style: tema.textTheme.bodyMedium,
            ),
    );
  }
}

/// Merma de los últimos 30 días, en unidades y en pesos.
class _Merma extends StatelessWidget {
  const _Merma({required this.detalle});

  final DetalleProducto detalle;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final d = detalle;
    return Card(
      key: const ValueKey('merma_30_dias'),
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: const Icon(Icons.delete_outline),
        title: Text('Merma', style: tema.textTheme.bodyLarge),
        subtitle: Text(
          'Lo que ya se dio de baja por vencimiento o deterioro.',
          style: tema.textTheme.bodyMedium,
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              formatearCantidad(d.merma30Dias, d.unidadMedida),
              style: tema.textTheme.titleMedium,
            ),
            Text(
              formatearPesos(d.merma30DiasCosto),
              style: tema.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

/// Las siglas y fórmulas, plegadas al final, para quien quiera el detalle.
class _ComoSeCalcula extends StatelessWidget {
  const _ComoSeCalcula({required this.detalle});

  final DetalleProducto detalle;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final d = detalle;
    final um = d.unidadMedida;
    String cantidad(double? v) =>
        v == null ? sinDato : formatearCantidad(v, um);
    String dias(int? n) => n == null ? sinDato : textoDias(n);
    final estilo = tema.textTheme.bodyMedium;
    final ventana = d.sinHistorial
        ? 'Sin historial: no hay días con inventario en los últimos '
              '${textoDias(d.diasVpd)}.'
        : d.esParcial && d.diasHistorial != null
        ? 'Promedio de los ${textoDias(d.diasHistorial!)} con historial '
              '(de los ${textoDias(d.diasVpd)} de la ventana).'
        : 'Promedio de los últimos ${textoDias(d.diasVpd)}.';
    final lineas = [
      'VPD (venta promedio diaria): ${d.vpd == null ? sinDato : '${cantidad(d.vpd)} / día'}. '
          '$ventana',
      'Criterio de retiro: ${textoCriterioRetiro(tipoRetiro: d.tipoRetiro, dias: d.diasAnticipacion, origen: d.origenDias, categoria: d.categoria)}.',
      'Fecha de retiro: ${d.fechaRetiro == null ? sinDato : formatearFecha(d.fechaRetiro!)}. '
          'Es ${textoDias(d.diasAnticipacion)} antes del vencimiento '
          '(${d.fechaVencimiento == null ? sinDato : formatearFecha(d.fechaVencimiento!)}).',
      'DHR (días hasta el retiro): ${dias(d.dhr)}.',
      'DC (días de cobertura) = stock / VPD: '
          '${d.dc == null ? sinDato : '${formatearNumero(d.dc!, decimales: 1)} días'}.',
      'UR (unidades en riesgo): ${cantidad(d.ur)}. Se calcula lote por lote, '
          'vendiendo primero lo que vence antes (FEFO): lo que no alcanza a '
          'venderse antes de su retiro.',
      'IR (índice de riesgo) = UR / stock: '
          '${d.ir == null ? sinDato : formatearPorcentaje(d.ir!)}.',
      if (d.umbralMedio != null && d.umbralAlto != null)
        'Nivel: medio desde ${formatearPorcentaje(d.umbralMedio!)} y alto '
            'desde ${formatearPorcentaje(d.umbralAlto!)}.',
      if (d.fechaCalculo != null)
        'Cálculo del ${formatearFecha(d.fechaCalculo!)}.',
    ];
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: const ValueKey('como_se_calcula'),
        leading: const Icon(Icons.calculate_outlined),
        title: const Text('¿Cómo se calcula?'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final l in lineas)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(l, style: estilo),
            ),
        ],
      ),
    );
  }
}

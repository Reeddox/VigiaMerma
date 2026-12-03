import 'dart:async';

import 'package:flutter/material.dart';

import '../modelos/producto.dart';
import '../servicios/cliente_api.dart';
import '../servicios/errores_api.dart';
import '../utilidades/formato.dart';
import '../widgets/formulario_enviar_alerta.dart';
import '../widgets/nivel.dart';
import '../widgets/vista_error.dart';
import 'pantalla_historial.dart';

/// Texto para los datos que vienen en `null`.
const sinDato = '—';

/// Detalle de un producto (RF-03, RF-04, RF-27, RF-34): nivel e IR, la frase
/// que explica el riesgo, los indicadores con su explicación, los lotes con
/// su salida FEFO y la merma de los últimos 30 días.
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
      // construya de una vez: es corto y así la tabla de lotes siempre existe.
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Encabezado(detalle: d),
            const SizedBox(height: 16),
            const _Titulo('Indicadores'),
            _Indicadores(detalle: d),
            const SizedBox(height: 16),
            const _Titulo('Lotes'),
            _TablaLotes(detalle: d),
            const SizedBox(height: 16),
            _Merma(detalle: d),
            const SizedBox(height: 16),
            FilledButton.icon(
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
          ],
        ),
      ),
    );
  }
}

/// Frase que explica el riesgo en palabras.
String fraseRiesgo(DetalleProducto d) {
  final ur = d.ur;
  final stock = d.stock;
  if (ur == null || stock == null) {
    return 'Este producto todavía no tiene cálculo de riesgo.';
  }
  if (stock <= 0) return 'No hay stock de este producto.';
  if (ur > 0) {
    final kilos = esKilos(d.unidadMedida);
    final decimales = kilos ? 1 : 0;
    final unidad = kilos ? 'kg' : 'unidades';
    return 'Si no se actúa, ${formatearNumero(ur, decimales: decimales)} de '
        '${formatearNumero(stock, decimales: decimales)} $unidad llegarán a la '
        'fecha de retiro sin venderse';
  }
  return 'Con la venta actual, el stock alcanza a venderse antes del retiro';
}

/// Nivel e IR destacados, con la frase de riesgo.
class _Encabezado extends StatelessWidget {
  const _Encabezado({required this.detalle});

  final DetalleProducto detalle;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final d = detalle;
    final nivel = d.nivel;
    final colorBorde = nivel == null
        ? tema.colorScheme.outlineVariant
        : colorNivel(nivel);
    final colorTexto = nivel == null
        ? tema.colorScheme.onSurfaceVariant
        : colorTextoNivel(nivel);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: colorBorde, width: 6)),
        ),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(d.descripcion, style: tema.textTheme.titleMedium),
            Text(
              ['SKU ${d.sku}', d.categoria, ?d.marca].join(' · '),
              style: tema.textTheme.bodySmall?.copyWith(
                color: tema.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // Wrap: si no cabe en una línea (letra grande), el texto
                // "en riesgo" baja en vez de desbordarse.
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    children: [
                      Text(
                        d.ir == null ? sinDato : formatearPorcentaje(d.ir!),
                        key: const ValueKey('ir_detalle'),
                        style: tema.textTheme.displaySmall?.copyWith(
                          color: colorTexto,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          'en riesgo (IR)',
                          style: tema.textTheme.bodyMedium?.copyWith(
                            color: colorTexto,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: nivel == null
                      ? Text('Sin cálculo', style: tema.textTheme.labelMedium)
                      : EtiquetaNivel(nivel),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              fraseRiesgo(d),
              key: const ValueKey('frase_riesgo'),
              style: tema.textTheme.bodyLarge,
            ),
            const SizedBox(height: 8),
            Text(
              [
                'El IR es la parte del stock que no alcanzaría a venderse '
                    'antes del retiro (UR / stock).',
                if (d.umbralMedio != null && d.umbralAlto != null)
                  'Medio desde ${formatearPorcentaje(d.umbralMedio!)}, '
                      'alto desde ${formatearPorcentaje(d.umbralAlto!)}.',
                if (d.fechaCalculo != null)
                  'Cálculo del ${formatearFecha(d.fechaCalculo!)}.',
              ].join(' '),
              style: tema.textTheme.bodySmall?.copyWith(
                color: tema.colorScheme.onSurfaceVariant,
              ),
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
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 6),
    child: Text(texto, style: Theme.of(context).textTheme.titleSmall),
  );
}

/// Tarjetas de indicadores, de a dos por fila.
class _Indicadores extends StatelessWidget {
  const _Indicadores({required this.detalle});

  final DetalleProducto detalle;

  @override
  Widget build(BuildContext context) {
    final d = detalle;
    final um = d.unidadMedida;
    String cantidad(double? v) =>
        v == null ? sinDato : formatearCantidad(v, um);
    String fecha(DateTime? f) => f == null ? sinDato : formatearFecha(f);
    String dias(int? n) => n == null ? sinDato : textoDias(n);

    final tarjetas = [
      _Indicador(
        clave: 'stock',
        titulo: 'Stock',
        valor: cantidad(d.stock),
        explicacion: 'Total en sala y bodega al último cierre.',
      ),
      _Indicador(
        clave: 'vencimiento',
        titulo: 'Vencimiento',
        valor: fecha(d.fechaVencimiento),
        explicacion: 'Del lote que vence primero.',
      ),
      _Indicador(
        clave: 'vida_util',
        titulo: 'Vida útil',
        valor: dias(d.diasHastaVencimiento),
        explicacion: 'Días que faltan para el vencimiento.',
      ),
      _Indicador(
        clave: 'retiro',
        titulo: 'Fecha de retiro',
        valor: fecha(d.fechaRetiro),
        explicacion:
            'Se retira ${textoDias(d.diasAnticipacion)} antes de vencer.',
      ),
      _Indicador(
        clave: 'vpd',
        titulo: 'VPD',
        valor: d.vpd == null ? sinDato : '${cantidad(d.vpd)} / día',
        explicacion:
            'Venta promedio diaria de los últimos ${textoDias(d.diasVpd)}.',
      ),
      _Indicador(
        clave: 'dhr',
        titulo: 'DHR',
        valor: dias(d.dhr),
        explicacion: d.dhr == null
            ? 'Días hasta el retiro.'
            : 'Días hasta el retiro: ${textoRetiro(d.dhr).toLowerCase()}.',
      ),
      _Indicador(
        clave: 'dc',
        titulo: 'DC',
        valor: d.dc == null
            ? sinDato
            : '${formatearNumero(d.dc!, decimales: 1)} días',
        explicacion: d.dc == null && d.vpd == 0
            ? 'Sin ventas recientes: no se puede calcular.'
            : 'Días que dura el stock con la venta actual.',
      ),
      _Indicador(
        clave: 'ur',
        titulo: 'UR',
        valor: cantidad(d.ur),
        explicacion:
            'Unidades que llegarían al retiro sin venderse, vendiendo '
            'primero lo que vence antes (FEFO).',
        destacado: (d.ur ?? 0) > 0,
      ),
    ];

    return LayoutBuilder(
      builder: (context, restricciones) {
        const espacio = 8.0;
        final ancho = (restricciones.maxWidth - espacio) / 2;
        return Wrap(
          spacing: espacio,
          runSpacing: espacio,
          children: [
            for (final t in tarjetas) SizedBox(width: ancho, child: t),
          ],
        );
      },
    );
  }
}

class _Indicador extends StatelessWidget {
  const _Indicador({
    required this.clave,
    required this.titulo,
    required this.valor,
    required this.explicacion,
    this.destacado = false,
  });

  final String clave;
  final String titulo;
  final String valor;
  final String explicacion;
  final bool destacado;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    return Card(
      key: ValueKey('indicador_$clave'),
      margin: EdgeInsets.zero,
      color: destacado ? esquema.errorContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titulo,
              style: tema.textTheme.labelMedium?.copyWith(
                color: destacado
                    ? esquema.onErrorContainer
                    : esquema.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              valor,
              style: tema.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: destacado ? esquema.onErrorContainer : null,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              explicacion,
              style: tema.textTheme.bodySmall?.copyWith(
                color: destacado
                    ? esquema.onErrorContainer
                    : esquema.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tabla de lotes: lote, vencimiento, retiro, stock, vendibles y a retirar.
class _TablaLotes extends StatelessWidget {
  const _TablaLotes({required this.detalle});

  final DetalleProducto detalle;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final lotes = detalle.lotes;
    if (lotes.isEmpty) {
      return const Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: EdgeInsets.all(14),
          child: Text('No hay lotes con stock.'),
        ),
      );
    }

    final kilos = esKilos(detalle.unidadMedida);
    String numero(double v) => formatearNumero(v, decimales: kilos ? 1 : 0);
    final unidad = kilos ? 'kg' : 'u.';

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // En pantallas angostas la tabla se desplaza hacia el lado.
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              key: const ValueKey('tabla_lotes'),
              columnSpacing: 14,
              horizontalMargin: 12,
              headingRowHeight: 40,
              columns: [
                const DataColumn(label: Text('Lote')),
                const DataColumn(label: Text('Vence')),
                const DataColumn(label: Text('Retiro')),
                DataColumn(label: Text('Stock ($unidad)'), numeric: true),
                const DataColumn(label: Text('Vendibles'), numeric: true),
                const DataColumn(label: Text('A retirar'), numeric: true),
              ],
              rows: [
                for (final l in lotes)
                  DataRow(
                    cells: [
                      DataCell(Text(l.lote)),
                      DataCell(Text(formatearFecha(l.fechaVencimiento))),
                      DataCell(Text(formatearFecha(l.fechaRetiro))),
                      DataCell(Text(numero(l.stock))),
                      DataCell(Text(numero(l.unidadesVendibles))),
                      DataCell(
                        CeldaARetirar(
                          key: ValueKey('a_retirar_${l.lote}'),
                          texto: numero(l.ur),
                          resaltada: l.ur > 0,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Text(
              'Vendibles: lo que alcanza a venderse antes del retiro. '
              'A retirar: lo que habría que sacar de sala si no se actúa.',
              style: tema.textTheme.bodySmall?.copyWith(
                color: tema.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Cantidad a retirar de un lote; con fondo rojo si es mayor que 0.
class CeldaARetirar extends StatelessWidget {
  const CeldaARetirar({
    super.key,
    required this.texto,
    required this.resaltada,
  });

  final String texto;
  final bool resaltada;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: resaltada
          ? BoxDecoration(
              color: esquema.errorContainer,
              borderRadius: BorderRadius.circular(6),
            )
          : null,
      child: Text(
        texto,
        style: TextStyle(
          color: resaltada ? esquema.onErrorContainer : null,
          fontWeight: resaltada ? FontWeight.bold : null,
        ),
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
        title: const Text('Merma de los últimos 30 días'),
        subtitle: Text(
          'Lo que ya se dio de baja por vencimiento o deterioro.',
          style: tema.textTheme.bodySmall,
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              formatearCantidad(d.merma30Dias, d.unidadMedida),
              style: tema.textTheme.titleSmall,
            ),
            Text(formatearPesos(d.merma30DiasCosto)),
          ],
        ),
      ),
    );
  }
}

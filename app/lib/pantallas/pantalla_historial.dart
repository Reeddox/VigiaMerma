import 'dart:async';

import 'package:flutter/material.dart';

import '../modelos/historial.dart';
import '../servicios/cliente_api.dart';
import '../servicios/errores_api.dart';
import '../utilidades/formato.dart';
import '../widgets/grafico_historial.dart';
import '../widgets/vista_error.dart';

/// Historial de stock, ventas y merma por día de un producto (RF-05): un
/// gráfico de barras y la lista de días. La API entrega los últimos 30 días.
class PantallaHistorial extends StatefulWidget {
  const PantallaHistorial({
    super.key,
    required this.api,
    required this.sku,
    required this.descripcion,
    required this.unidadMedida,
  });

  final ClienteApi api;
  final String sku;
  final String descripcion;
  final String unidadMedida;

  @override
  State<PantallaHistorial> createState() => _PantallaHistorialState();
}

class _PantallaHistorialState extends State<PantallaHistorial> {
  Historial? _historial;
  String? _error;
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
      final historial = await widget.api.obtenerHistorial(widget.sku);
      if (!mounted) return;
      setState(() => _historial = historial);
    } on ErrorNoAutorizado {
      // La sesión se cierra sola y esta pantalla se va a cerrar.
    } on ErrorApi catch (e) {
      if (!mounted) return;
      setState(
        () => _error = e is ErrorServidor && e.noEncontrado
            ? 'No se encontró el producto con SKU ${widget.sku}.'
            : e.mensaje,
      );
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Historial')),
      body: _cuerpo(context),
    );
  }

  Widget _cuerpo(BuildContext context) {
    final historial = _historial;
    if (historial == null) {
      if (_error != null) {
        return VistaError(mensaje: _error!, alReintentar: _cargar);
      }
      return const Center(child: CircularProgressIndicator());
    }

    final tema = Theme.of(context);
    final um = widget.unidadMedida;
    final dias = [...historial.dias]
      ..sort((a, b) => a.fecha.compareTo(b.fecha));
    final totalVentas = dias.fold<double>(0, (s, d) => s + d.ventas);
    final totalMerma = dias.fold<double>(0, (s, d) => s + d.merma);

    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          Text(widget.descripcion, style: tema.textTheme.titleMedium),
          Text(
            'SKU ${widget.sku} · del ${formatearFecha(historial.desde)} '
            'al ${formatearFecha(historial.hasta)}',
            style: tema.textTheme.bodySmall?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: dias.isEmpty
                  ? const Text('No hay movimientos en este período.')
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Ventas ${formatearCantidad(totalVentas, um)} · '
                          'Merma ${formatearCantidad(totalMerma, um)}',
                          key: const ValueKey('totales_historial'),
                          style: tema.textTheme.titleSmall,
                        ),
                        const SizedBox(height: 8),
                        GraficoHistorial(dias: dias, unidadMedida: um),
                      ],
                    ),
            ),
          ),
          if (dias.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Detalle por día', style: tema.textTheme.titleSmall),
            const SizedBox(height: 4),
            const _FilaDia.encabezado(),
            const Divider(height: 1),
            // El más reciente primero.
            for (final dia in dias.reversed) ...[
              _FilaDia(dia: dia, unidadMedida: um),
              const Divider(height: 1),
            ],
          ],
        ],
      ),
    );
  }
}

/// Una fila de la lista de días: fecha, stock, ventas y merma.
class _FilaDia extends StatelessWidget {
  const _FilaDia({
    required DiaHistorial this.dia,
    required String this.unidadMedida,
  });

  const _FilaDia.encabezado() : dia = null, unidadMedida = null;

  final DiaHistorial? dia;
  final String? unidadMedida;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final d = dia;
    final um = unidadMedida;
    final estilo = d == null
        ? tema.textTheme.labelMedium?.copyWith(
            color: tema.colorScheme.onSurfaceVariant,
          )
        : tema.textTheme.bodyMedium;
    final hayMerma = d != null && d.merma > 0;

    Widget celda(String texto, {int flex = 2, TextStyle? estiloCelda}) =>
        Expanded(
          flex: flex,
          child: Text(
            texto,
            textAlign: flex == 3 ? TextAlign.start : TextAlign.end,
            style: estiloCelda ?? estilo,
          ),
        );

    return Padding(
      key: d == null ? null : ValueKey('dia_${formatearFecha(d.fecha)}'),
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      child: Row(
        children: [
          celda(d == null ? 'Fecha' : formatearFecha(d.fecha), flex: 3),
          celda(
            d == null
                ? 'Stock'
                : d.stock == null
                ? '—'
                : formatearCantidad(d.stock!, um!),
          ),
          celda(d == null ? 'Ventas' : formatearCantidad(d.ventas, um!)),
          celda(
            d == null ? 'Merma' : formatearCantidad(d.merma, um!),
            estiloCelda: hayMerma
                ? estilo?.copyWith(
                    color: tema.colorScheme.error,
                    fontWeight: FontWeight.w600,
                  )
                : null,
          ),
        ],
      ),
    );
  }
}

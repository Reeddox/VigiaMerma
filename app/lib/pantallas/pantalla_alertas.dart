import 'dart:async';

import 'package:flutter/material.dart';

import '../estado/estado_alertas.dart';
import '../estado/sesion.dart';
import '../modelos/alerta.dart';
import '../widgets/fila_alerta.dart';
import '../widgets/formulario_atencion.dart';
import '../widgets/menu_usuario.dart';
import '../widgets/sin_areas.dart';
import '../widgets/vista_error.dart';
import 'pantalla_detalle.dart';

/// Alertas del último cálculo y las instrucciones de la jefatura sin atender
/// (RF-36, RF-39), con los botones para marcarlas como revisadas o atendidas.
///
/// El rol operativo recibe de la API solo las alertas de sus áreas (RF-38);
/// la jefatura y el administrador ven todas y tienen un filtro por área.
class PantallaAlertas extends StatefulWidget {
  const PantallaAlertas({
    super.key,
    required this.sesion,
    this.visible = true,
  });

  final Sesion sesion;

  /// `false` mientras otra pestaña está a la vista. Al volver a mostrarse, la
  /// lista se recarga si alguien cambió las alertas mientras tanto (por
  /// ejemplo, al enviar una desde el detalle).
  final bool visible;

  static const mensajeSinAlertas =
      'No hay alertas de riesgo alto en el último cálculo.';

  @override
  State<PantallaAlertas> createState() => _PantallaAlertasState();
}

class _PantallaAlertasState extends State<PantallaAlertas> {
  late final EstadoAlertas _estado;

  /// Versión de [Sesion.versionAlertas] de la última carga.
  late int _versionCargada;

  @override
  void initState() {
    super.initState();
    _estado = EstadoAlertas(api: widget.sesion.api);
    unawaited(_cargar());
  }

  @override
  void didUpdateWidget(PantallaAlertas anterior) {
    super.didUpdateWidget(anterior);
    if (widget.visible && !anterior.visible) _recargarSiCambio();
  }

  @override
  void dispose() {
    _estado.dispose();
    super.dispose();
  }

  Future<void> _cargar() {
    _versionCargada = widget.sesion.versionAlertas;
    return _estado.cargar();
  }

  void _recargarSiCambio() {
    if (widget.sesion.versionAlertas != _versionCargada) unawaited(_cargar());
  }

  void _avisar(String mensaje) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensaje)));
  }

  Future<void> _revisar(Alerta alerta) async {
    final error = await _estado.revisar(alerta);
    if (error != null && mounted) _avisar(error);
  }

  Future<void> _atender(Alerta alerta) async {
    final atencion = await pedirAtencion(context, alerta);
    if (atencion == null || !mounted) return;
    final error = await _estado.atender(
      alerta,
      accion: atencion.accion,
      unidades: atencion.unidades,
      comentario: atencion.comentario,
    );
    if (error != null && mounted) _avisar(error);
  }

  Future<void> _abrirDetalle(Alerta alerta) async {
    final sesion = widget.sesion;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PantallaDetalle(
          api: sesion.api,
          sku: alerta.sku,
          descripcion: alerta.descripcion,
          puedeEnviarAlertas: sesion.usuario?.puedeGestionar ?? false,
          alEnviarAlerta: sesion.avisarCambioAlertas,
        ),
      ),
    );
    // Si desde el detalle se envió una alerta, se ve al volver.
    if (mounted) _recargarSiCambio();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Alertas'),
        actions: [MenuUsuario(sesion: widget.sesion)],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([_estado, widget.sesion]),
        builder: (context, _) => _cuerpo(context),
      ),
    );
  }

  Widget _cuerpo(BuildContext context) {
    final alertas = _estado.visibles;
    if (alertas == null) {
      if (_estado.error != null) {
        return VistaError(
          mensaje: _estado.error!,
          alReintentar: _cargar,
        );
      }
      return const Center(child: CircularProgressIndicator());
    }

    final puedeFiltrar = widget.sesion.usuario?.puedeGestionar ?? false;
    final Widget contenido;
    if (alertas.isEmpty && _estado.area == null && widget.sesion.sinAreas) {
      contenido = const AvisoSinAreas();
    } else if (alertas.isEmpty) {
      contenido = _sinAlertas(context);
    } else {
      contenido = ListView.builder(
        key: const ValueKey('lista_alertas'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 8, bottom: 16),
        itemCount: alertas.length,
        itemBuilder: (context, i) {
          final alerta = alertas[i];
          return FilaAlerta(
            alerta: alerta,
            enProceso: _estado.enProceso(alerta.alertaId),
            alRevisar: () => _revisar(alerta),
            alAtender: () => _atender(alerta),
            alTocar: () => _abrirDetalle(alerta),
          );
        },
      );
    }
    final lista = RefreshIndicator(onRefresh: _cargar, child: contenido);

    final error = _estado.error;
    final esquema = Theme.of(context).colorScheme;
    return Column(
      children: [
        // Si falla una recarga, se mantiene la lista anterior con el aviso.
        if (error != null)
          Container(
            key: const ValueKey('aviso_error_alertas'),
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: esquema.errorContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              error,
              style: TextStyle(color: esquema.onErrorContainer),
            ),
          ),
        if (puedeFiltrar && (_estado.alertas?.isNotEmpty ?? false))
          _FiltroArea(estado: _estado),
        Expanded(child: lista),
      ],
    );
  }

  Widget _sinAlertas(BuildContext context) {
    final tema = Theme.of(context);
    final area = _estado.area;
    final nombreArea = area == null
        ? null
        : _estado.areas
              .where((a) => a.codigo == area)
              .map((a) => a.nombre)
              .firstOrNull;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(32),
      children: [
        const SizedBox(height: 60),
        Icon(
          Icons.notifications_off_outlined,
          size: 48,
          color: tema.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(height: 16),
        Text(
          nombreArea == null
              ? PantallaAlertas.mensajeSinAlertas
              : 'No hay alertas en el área $nombreArea.',
          textAlign: TextAlign.center,
          style: tema.textTheme.bodyLarge,
        ),
        const SizedBox(height: 8),
        Text(
          'Desliza hacia abajo para actualizar.',
          textAlign: TextAlign.center,
          style: tema.textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// Filtro por área para la jefatura y el administrador. Las opciones son las
/// áreas que tienen alertas.
class _FiltroArea extends StatelessWidget {
  const _FiltroArea({required this.estado});

  final EstadoAlertas estado;

  /// Valor del menú para "todas" (PopupMenuButton no avisa si se elige null).
  static const _todas = '';

  @override
  Widget build(BuildContext context) {
    final areas = estado.areas;
    final elegida = areas.where((a) => a.codigo == estado.area).firstOrNull;
    final total = estado.alertas?.length ?? 0;
    final mostradas = estado.visibles?.length ?? 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Flexible: con letra grande, el nombre del área se corta con "…"
          // en vez de desbordar la fila.
          Flexible(
            child: PopupMenuButton<String>(
              key: const ValueKey('filtro_area'),
              tooltip: 'Filtrar por área',
              onSelected: (v) => estado.elegirArea(v == _todas ? null : v),
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: _todas,
                  child: Text('Todas las áreas'),
                ),
                for (final a in areas)
                  PopupMenuItem(value: a.codigo, child: Text(a.nombre)),
              ],
              child: Chip(
                avatar: const Icon(Icons.storefront_outlined, size: 18),
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        elegida?.nombre ?? 'Todas las áreas',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down, size: 18),
                  ],
                ),
                backgroundColor: elegida == null
                    ? null
                    : Theme.of(context).colorScheme.secondaryContainer,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$mostradas de $total',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

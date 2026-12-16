import 'dart:async';

import 'package:flutter/material.dart';

import '../estado/estado_alertas.dart';
import '../estado/estado_listado.dart';
import '../estado/sesion.dart';
import '../modelos/alerta.dart';
import '../servicios/errores_api.dart';
import '../widgets/fila_alerta.dart';
import '../widgets/formulario_atencion.dart';
import '../widgets/menu_usuario.dart';
import '../widgets/sin_areas.dart';
import '../widgets/vista_error.dart';
import 'pantalla_detalle.dart';

/// Alertas como lista de tareas (RF-36, RF-39): primero "Por hacer" y abajo
/// "Hechas", plegada. Cada alerta dice qué hacer en una frase y tiene un
/// botón *Listo* que abre el formulario ya prellenado.
///
/// Los datos del producto (unidades, nivel y fecha de retiro) se toman del
/// listado de riesgo ([listado]), que es el dato actual; de la alerta, solo
/// la instrucción, el lote, quién la envió y el estado.
///
/// El rol operativo recibe de la API solo las alertas de sus áreas (RF-38);
/// la jefatura y el administrador ven todas y tienen un filtro por área.
class PantallaAlertas extends StatefulWidget {
  const PantallaAlertas({
    super.key,
    required this.sesion,
    required this.estado,
    required this.listado,
  });

  final Sesion sesion;
  final EstadoAlertas estado;
  final EstadoListado listado;

  static const mensajeSinAlertas =
      'No hay alertas de riesgo alto en el último cálculo.';
  static const mensajeNadaPorHacer = 'No hay alertas por hacer.';

  @override
  State<PantallaAlertas> createState() => _PantallaAlertasState();
}

class _PantallaAlertasState extends State<PantallaAlertas> {
  /// "Por hacer" empieza abierta y "Hechas", plegada. Solo en memoria: al
  /// reiniciar la app vuelven a estar así.
  bool _porHacerAbiertas = true;
  bool _hechasAbiertas = false;

  /// Alertas cuyo formulario se está preparando (pidiendo el lote).
  final Set<int> _preparando = {};

  EstadoAlertas get _estado => widget.estado;

  void _avisar(String mensaje) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensaje)));
  }

  /// Unidades a retirar del lote de la instrucción, desde el detalle del
  /// producto; `null` si no se pudieron obtener.
  Future<double?> _unidadesDelLote(Alerta alerta) async {
    try {
      final detalle = await widget.sesion.api.obtenerProducto(alerta.sku);
      return detalle.lotes
          .where((l) => l.lote == alerta.lote)
          .map((l) => l.ur)
          .firstOrNull;
    } on ErrorApi {
      return null;
    }
  }

  Future<void> _listo(Alerta alerta) async {
    final producto = _estado.producto(alerta);
    double? urLote;
    if (alerta.lote != null && alerta.instruccion != Instruccion.revisar) {
      setState(() => _preparando.add(alerta.alertaId));
      urLote = await _unidadesDelLote(alerta);
      if (!mounted) return;
      setState(() => _preparando.remove(alerta.alertaId));
    }
    final prellenado = prellenarAtencion(
      alerta,
      dhr: producto?.dhr,
      urProducto: producto?.ur,
      urLote: urLote,
    );
    final queHacer = fraseAlerta(
      alerta,
      producto,
      producto == null ? null : widget.listado.fechaRetiro(producto),
    );
    final atencion = await pedirAtencion(
      context,
      alerta,
      prellenado: prellenado,
      queHacer: queHacer,
    );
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
    // "Vista" significa que alguien del área la vio: solo la marca el rol
    // operativo, no la jefatura ni el administrador.
    if (sesion.usuario?.esOperativo ?? false) {
      unawaited(_estado.marcarVista(alerta));
    }
    final version = sesion.versionAlertas;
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
    if (mounted && sesion.versionAlertas != version) {
      unawaited(_estado.cargar());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Alertas'),
        actions: [MenuUsuario(sesion: widget.sesion)],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([_estado, widget.listado, widget.sesion]),
        builder: (context, _) => _cuerpo(context),
      ),
    );
  }

  Widget _cuerpo(BuildContext context) {
    final alertas = _estado.visibles;
    if (alertas == null) {
      if (_estado.error != null) {
        return VistaError(mensaje: _estado.error!, alReintentar: _estado.cargar);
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
      contenido = _lista(context);
    }
    final lista = RefreshIndicator(onRefresh: _estado.cargar, child: contenido);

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

  Widget _lista(BuildContext context) {
    final porHacer = _estado.porHacer;
    final hechas = _estado.hechas;
    final tema = Theme.of(context);

    FilaAlerta fila(Alerta a) {
      final producto = _estado.producto(a);
      return FilaAlerta(
        alerta: a,
        producto: producto,
        fechaRetiro: producto == null
            ? null
            : widget.listado.fechaRetiro(producto),
        enProceso:
            _estado.enProceso(a.alertaId) || _preparando.contains(a.alertaId),
        alListo: () => _listo(a),
        alTocar: () => _abrirDetalle(a),
      );
    }

    final filas = <Widget>[
      _TituloSeccion(
        clave: 'seccion_por_hacer',
        texto: 'Por hacer · ${porHacer.length}',
        // Vacía no hay nada que plegar: sin flecha y sin acción al tocar.
        abierta: porHacer.isEmpty ? null : _porHacerAbiertas,
        alTocar: porHacer.isEmpty
            ? null
            : () => setState(() => _porHacerAbiertas = !_porHacerAbiertas),
      ),
      if (porHacer.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Text(
            PantallaAlertas.mensajeNadaPorHacer,
            key: const ValueKey('nada_por_hacer'),
            style: tema.textTheme.bodyLarge,
          ),
        ),
      if (_porHacerAbiertas) for (final a in porHacer) fila(a),
      if (hechas.isNotEmpty)
        _TituloSeccion(
          clave: 'seccion_hechas',
          texto: 'Hechas · ${hechas.length}',
          abierta: _hechasAbiertas,
          alTocar: () => setState(() => _hechasAbiertas = !_hechasAbiertas),
        ),
      if (_hechasAbiertas) for (final a in hechas) fila(a),
    ];

    return ListView.builder(
      key: const ValueKey('lista_alertas'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: filas.length,
      itemBuilder: (context, i) => filas[i],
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
          style: tema.textTheme.bodyMedium,
        ),
      ],
    );
  }
}

/// Título de una sección: `Por hacer · 2`. Las dos secciones se pliegan y
/// despliegan al tocar el título ("Por hacer" no, si está vacía).
class _TituloSeccion extends StatelessWidget {
  const _TituloSeccion({
    required this.clave,
    required this.texto,
    this.abierta,
    this.alTocar,
  });

  final String clave;
  final String texto;

  /// `null` si la sección no se pliega.
  final bool? abierta;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return InkWell(
      key: ValueKey(clave),
      onTap: alTocar,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  texto,
                  style: tema.textTheme.titleMedium?.copyWith(
                    color: tema.colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (abierta != null)
                Icon(abierta! ? Icons.expand_less : Icons.expand_more),
            ],
          ),
        ),
      ),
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
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

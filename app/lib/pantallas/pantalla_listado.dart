import 'package:flutter/material.dart';

import '../estado/estado_listado.dart';
import '../estado/sesion.dart';
import '../modelos/listado_riesgo.dart';
import '../modelos/nivel_riesgo.dart';
import '../utilidades/formato.dart';
import '../utilidades/lenguaje.dart';
import '../widgets/fila_producto.dart';
import '../widgets/menu_usuario.dart';
import '../widgets/nivel.dart';
import '../widgets/sin_areas.dart';
import 'pantalla_detalle.dart';

/// Listado de productos en riesgo (RF-29), agrupado por cuándo hay que actuar
/// (atrasados, hoy, mañana, esta semana, más adelante, sin stock), con
/// filtros, búsqueda (RF-02) y copia local para usarlo sin conexión.
///
/// El [estado] lo crea la pantalla principal, porque las alertas también lo
/// usan para mostrar los datos actuales de cada producto.
class PantallaListado extends StatefulWidget {
  const PantallaListado({super.key, required this.sesion, required this.estado});

  final Sesion sesion;
  final EstadoListado estado;

  static const leyendaPorcentaje =
      'El % del stock es la parte que no alcanzaría a venderse antes de la '
      'fecha de retiro.';

  @override
  State<PantallaListado> createState() => _PantallaListadoState();
}

class _PantallaListadoState extends State<PantallaListado> {
  final _buscador = TextEditingController();

  /// La sección "Sin stock" empieza plegada: ahí no hay nada que hacer.
  bool _sinStockAbierta = false;

  EstadoListado get _estado => widget.estado;

  @override
  void dispose() {
    _buscador.dispose();
    super.dispose();
  }

  /// Abre el detalle del producto (RF-03). Necesita conexión: sin ella, el
  /// detalle muestra el aviso y el botón para reintentar.
  void _abrirDetalle(ProductoRiesgo producto) {
    final sesion = widget.sesion;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PantallaDetalle(
          api: sesion.api,
          sku: producto.sku,
          descripcion: producto.descripcion,
          puedeEnviarAlertas: sesion.usuario?.puedeGestionar ?? false,
          alEnviarAlerta: sesion.avisarCambioAlertas,
        ),
      ),
    );
  }

  void _limpiarFiltros() {
    _buscador.clear();
    _estado.limpiarFiltros();
  }

  void _mostrarInformacion() {
    showDialog<void>(
      context: context,
      builder: (_) => _DialogoInformacion(listado: _estado.listado),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Productos en riesgo'),
        actions: [
          IconButton(
            key: const ValueKey('boton_info_listado'),
            tooltip: 'Cómo leer el listado',
            icon: const Icon(Icons.info_outline),
            onPressed: _mostrarInformacion,
          ),
          MenuUsuario(sesion: widget.sesion),
        ],
      ),
      body: ListenableBuilder(
        // También la sesión: al confirmarse el usuario con /auth/yo pueden
        // llegar sus áreas, y con ellas cambia el aviso de "sin áreas".
        listenable: Listenable.merge([_estado, widget.sesion]),
        builder: (context, _) {
          if (_estado.listado == null) return _sinListado(context);
          return Column(
            children: [
              if (_estado.sinConexion)
                _Aviso(
                  key: const ValueKey('aviso_sin_conexion'),
                  icono: Icons.cloud_off_outlined,
                  texto:
                      'Sin conexión. Mostrando el listado guardado el '
                      '${formatearFechaHora(_estado.guardadoEn!)}',
                ),
              if (_estado.error != null)
                _Aviso(
                  icono: Icons.error_outline,
                  texto: _estado.error!,
                  error: true,
                ),
              if (_estado.listado!.resumen.sinHistorial > 0)
                _Aviso(
                  key: const ValueKey('aviso_sin_historial'),
                  icono: Icons.history_toggle_off,
                  texto: textoAvisoSinHistorial(
                    _estado.listado!.resumen.sinHistorial,
                  ),
                ),
              _Filtros(estado: _estado, buscador: _buscador),
              const Divider(height: 1),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _estado.cargar,
                  child: _lista(context),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Primera carga, o error sin copia local.
  Widget _sinListado(BuildContext context) {
    final tema = Theme.of(context);
    return RefreshIndicator(
      onRefresh: _estado.cargar,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(32),
        children: [
          const SizedBox(height: 80),
          if (_estado.error == null) ...[
            const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 16),
            Text(
              'Cargando el listado…',
              textAlign: TextAlign.center,
              style: tema.textTheme.bodyLarge,
            ),
          ] else ...[
            Icon(
              Icons.cloud_off_outlined,
              size: 48,
              color: tema.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              _estado.error!,
              textAlign: TextAlign.center,
              style: tema.textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            Center(
              child: FilledButton.tonal(
                onPressed: _estado.cargando ? null : _estado.cargar,
                child: const Text('Reintentar'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _lista(BuildContext context) {
    // Operativo sin áreas: la API le manda el listado vacío (RF-38).
    if (_estado.listado!.productos.isEmpty && widget.sesion.sinAreas) {
      return const AvisoSinAreas();
    }
    final secciones = _estado.secciones;
    if (secciones.isEmpty) {
      final tema = Theme.of(context);
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(32),
        children: [
          Text(
            _estado.hayFiltros
                ? 'Ningún producto coincide con los filtros.'
                : 'No hay productos en el último cálculo.',
            textAlign: TextAlign.center,
            style: tema.textTheme.bodyLarge,
          ),
          if (_estado.hayFiltros)
            Center(
              child: TextButton(
                onPressed: _limpiarFiltros,
                child: const Text('Limpiar filtros'),
              ),
            ),
        ],
      );
    }

    // Con una búsqueda o un filtro se muestra todo lo que coincide, también
    // lo que no tiene stock.
    final sinStockAbierta = _sinStockAbierta || _estado.hayFiltros;
    final filas = <Widget>[];
    for (final s in secciones) {
      final plegable = s.urgencia == Urgencia.sinStock;
      final abierta = !plegable || sinStockAbierta;
      filas.add(
        _TituloSeccion(
          urgencia: s.urgencia,
          cantidad: s.productos.length,
          abierta: plegable ? abierta : null,
          alTocar: plegable && !_estado.hayFiltros
              ? () => setState(() => _sinStockAbierta = !_sinStockAbierta)
              : null,
        ),
      );
      if (abierta) {
        for (final p in s.productos) {
          filas.add(
            FilaProducto(
              producto: p,
              fechaRetiro: _estado.fechaRetiro(p),
              alTocar: () => _abrirDetalle(p),
            ),
          );
        }
      }
    }
    return ListView.builder(
      key: const ValueKey('lista_productos'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: filas.length,
      itemBuilder: (context, i) => filas[i],
    );
  }
}

/// Título de una sección: `Hoy · 2`. "Sin stock" se pliega y despliega.
class _TituloSeccion extends StatelessWidget {
  const _TituloSeccion({
    required this.urgencia,
    required this.cantidad,
    this.abierta,
    this.alTocar,
  });

  final Urgencia urgencia;
  final int cantidad;

  /// `null` si la sección no se pliega.
  final bool? abierta;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    // Color principal: el rojo, el ámbar y el verde son solo del nivel.
    final color = tema.colorScheme.primary;
    return InkWell(
      key: ValueKey('seccion_${urgencia.name}'),
      onTap: alTocar,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${urgencia.titulo} · $cantidad',
                  style: tema.textTheme.titleMedium?.copyWith(
                    color: color,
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

/// La leyenda y la fecha del cálculo, detrás del ícono ⓘ.
class _DialogoInformacion extends StatelessWidget {
  const _DialogoInformacion({required this.listado});

  final ListadoRiesgo? listado;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final fecha = listado?.fechaCalculo;
    final hora = listado?.actualizadoEn?.toLocal();
    final calculo = fecha == null
        ? 'Todavía no hay un cálculo cargado'
        : 'Cálculo del ${formatearFecha(fecha)}'
              '${hora == null ? '' : ' · actualizado ${formatearHora(hora)}'}';
    final estilo = tema.textTheme.bodyMedium;
    return AlertDialog(
      key: const ValueKey('dialogo_info_listado'),
      title: const Text('Cómo leer el listado'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            calculo,
            key: const ValueKey('encabezado_listado'),
            style: tema.textTheme.bodyLarge,
          ),
          const SizedBox(height: 12),
          Text(
            'Los productos se ordenan por cuándo hay que actuar: primero los '
            'atrasados, después los de hoy, mañana y esta semana. Dentro de '
            'cada grupo, primero los que tienen más unidades en riesgo.',
            style: estilo,
          ),
          const SizedBox(height: 12),
          for (final nivel in NivelRiesgo.values.reversed)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: MarcaNivel(nivel),
            ),
          const SizedBox(height: 8),
          Text(
            PantallaListado.leyendaPorcentaje,
            key: const ValueKey('leyenda_porcentaje'),
            style: estilo,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Entendido'),
        ),
      ],
    );
  }
}

/// Buscador y, en una sola fila que se desliza, los filtros por nivel y área.
class _Filtros extends StatelessWidget {
  const _Filtros({required this.estado, required this.buscador});

  final EstadoListado estado;
  final TextEditingController buscador;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        children: [
          TextField(
            key: const ValueKey('buscador'),
            controller: buscador,
            onChanged: estado.buscar,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Buscar producto o SKU',
              prefixIcon: const Icon(Icons.search),
              border: const OutlineInputBorder(),
              suffixIcon: estado.busqueda.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Borrar búsqueda',
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        buscador.clear();
                        estado.buscar('');
                      },
                    ),
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final nivel in [
                  NivelRiesgo.alto,
                  NivelRiesgo.medio,
                  NivelRiesgo.bajo,
                ]) ...[
                  FilterChip(
                    key: ValueKey('chip_${nivel.name}'),
                    avatar: CircleAvatar(
                      backgroundColor: colorNivel(nivel),
                      radius: 6,
                    ),
                    label: Text(
                      '${etiquetaNivel(nivel)} (${estado.conteo(nivel)})',
                    ),
                    selected: estado.niveles.contains(nivel),
                    showCheckmark: false,
                    onSelected: (_) => estado.alternarNivel(nivel),
                  ),
                  const SizedBox(width: 6),
                ],
                _FiltroCategoria(estado: estado),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Filtro por área (la categoría del producto).
class _FiltroCategoria extends StatelessWidget {
  const _FiltroCategoria({required this.estado});

  final EstadoListado estado;

  /// Valor del menú para "todas" (PopupMenuButton no avisa si se elige null).
  static const _todas = '';

  @override
  Widget build(BuildContext context) {
    final categoria = estado.categoria;
    return PopupMenuButton<String>(
      key: const ValueKey('filtro_categoria'),
      tooltip: 'Filtrar por área',
      onSelected: (v) => estado.elegirCategoria(v == _todas ? null : v),
      itemBuilder: (context) => [
        const PopupMenuItem(value: _todas, child: Text('Todas las áreas')),
        for (final c in estado.categorias)
          PopupMenuItem(value: c, child: Text(c)),
      ],
      child: Chip(
        avatar: const Icon(Icons.storefront_outlined, size: 18),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(categoria ?? 'Área'),
            const Icon(Icons.arrow_drop_down, size: 18),
          ],
        ),
        backgroundColor: categoria == null
            ? null
            : Theme.of(context).colorScheme.secondaryContainer,
      ),
    );
  }
}

class _Aviso extends StatelessWidget {
  const _Aviso({
    super.key,
    required this.icono,
    required this.texto,
    this.error = false,
  });

  final IconData icono;
  final String texto;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final fondo = error ? esquema.errorContainer : esquema.tertiaryContainer;
    final color = error
        ? esquema.onErrorContainer
        : esquema.onTertiaryContainer;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icono, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(texto, style: TextStyle(color: color)),
          ),
        ],
      ),
    );
  }
}

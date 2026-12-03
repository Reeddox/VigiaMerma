import 'dart:async';

import 'package:flutter/material.dart';

import '../estado/estado_listado.dart';
import '../estado/sesion.dart';
import '../modelos/listado_riesgo.dart';
import '../modelos/nivel_riesgo.dart';
import '../servicios/copia_local.dart';
import '../utilidades/formato.dart';
import '../widgets/fila_producto.dart';
import '../widgets/menu_usuario.dart';
import '../widgets/nivel.dart';
import '../widgets/sin_areas.dart';
import 'pantalla_detalle.dart';

/// Listado priorizado de productos (RF-29), con filtros, búsqueda (RF-02) y
/// copia local para usarlo sin conexión.
class PantallaListado extends StatefulWidget {
  const PantallaListado({super.key, required this.sesion, required this.copia});

  final Sesion sesion;
  final CopiaLocalListado copia;

  static const leyendaPorcentaje =
      'El % en riesgo es la parte del stock que no alcanzaría a venderse '
      'antes de la fecha de retiro.';

  @override
  State<PantallaListado> createState() => _PantallaListadoState();
}

class _PantallaListadoState extends State<PantallaListado> {
  late final EstadoListado _estado;
  final _buscador = TextEditingController();

  @override
  void initState() {
    super.initState();
    _estado = EstadoListado(api: widget.sesion.api, copia: widget.copia);
    unawaited(_estado.cargar());
  }

  @override
  void dispose() {
    _estado.dispose();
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Productos en riesgo'),
        actions: [MenuUsuario(sesion: widget.sesion)],
      ),
      body: ListenableBuilder(
        // También la sesión: al confirmarse el usuario con /auth/yo pueden
        // llegar sus áreas, y con ellas cambia el aviso de "sin áreas".
        listenable: Listenable.merge([_estado, widget.sesion]),
        builder: (context, _) {
          if (_estado.listado == null) return _sinListado(context);
          return Column(
            children: [
              _Encabezado(estado: _estado),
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
              _Filtros(estado: _estado, buscador: _buscador),
              const _Leyenda(),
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
              style: tema.textTheme.bodyMedium,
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
    final productos = _estado.productos;
    // Operativo sin áreas: la API le manda el listado vacío (RF-38).
    if (_estado.listado!.productos.isEmpty && widget.sesion.sinAreas) {
      return const AvisoSinAreas();
    }
    if (productos.isEmpty) {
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
    return ListView.builder(
      key: const ValueKey('lista_productos'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 4, bottom: 16),
      itemCount: productos.length,
      itemBuilder: (context, i) => FilaProducto(
        producto: productos[i],
        alTocar: () => _abrirDetalle(productos[i]),
      ),
    );
  }
}

class _Encabezado extends StatelessWidget {
  const _Encabezado({required this.estado});

  final EstadoListado estado;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final listado = estado.listado!;
    final fecha = listado.fechaCalculo;
    final hora = listado.actualizadoEn?.toLocal();

    final texto = fecha == null
        ? 'Todavía no hay un cálculo cargado'
        : 'Cálculo del ${formatearFecha(fecha)}'
              '${hora == null ? '' : ' · actualizado ${formatearHora(hora)}'}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
      child: Row(
        children: [
          Icon(
            Icons.schedule,
            size: 16,
            color: tema.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              texto,
              key: const ValueKey('encabezado_listado'),
              style: tema.textTheme.bodyMedium?.copyWith(
                color: tema.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Text(
            '${estado.productos.length} de ${listado.productos.length}',
            style: tema.textTheme.bodySmall?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Explica el porcentaje que muestra cada fila.
class _Leyenda extends StatelessWidget {
  const _Leyenda();

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final color = tema.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              PantallaListado.leyendaPorcentaje,
              key: const ValueKey('leyenda_porcentaje'),
              style: tema.textTheme.bodySmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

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
              hintText: 'Buscar por SKU o nombre',
              prefixIcon: const Icon(Icons.search),
              isDense: true,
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
      tooltip: 'Filtrar por categoría',
      onSelected: (v) => estado.elegirCategoria(v == _todas ? null : v),
      itemBuilder: (context) => [
        const PopupMenuItem(value: _todas, child: Text('Todas las categorías')),
        for (final c in estado.categorias)
          PopupMenuItem(value: c, child: Text(c)),
      ],
      child: Chip(
        avatar: const Icon(Icons.category_outlined, size: 18),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(categoria ?? 'Categoría'),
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

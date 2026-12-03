import 'dart:async';

import 'package:flutter/material.dart';

import '../estado/sesion.dart';
import '../modelos/area.dart';
import '../modelos/usuario.dart';
import '../servicios/errores_api.dart';
import '../widgets/vista_error.dart';

/// "Áreas del personal" (RF-37), para la jefatura y el administrador: la
/// lista de usuarios con sus áreas. Al tocar uno se marcan sus áreas y se
/// guardan con `PUT /usuarios/{id}/areas`.
class PantallaAreasPersonal extends StatefulWidget {
  const PantallaAreasPersonal({super.key, required this.sesion});

  final Sesion sesion;

  @override
  State<PantallaAreasPersonal> createState() => _PantallaAreasPersonalState();
}

class _PantallaAreasPersonalState extends State<PantallaAreasPersonal> {
  List<Usuario>? _usuarios;
  List<Area> _areas = const [];
  String? _error;
  bool _cargando = false;
  final Set<int> _guardando = {};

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
    final api = widget.sesion.api;
    try {
      final (usuarios, areas) = await (
        api.obtenerUsuarios(),
        api.obtenerAreas(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _usuarios = usuarios;
        _areas = areas;
      });
    } on ParallelWaitError<(List<Usuario>?, List<Area>?),
        (AsyncError?, AsyncError?)> catch (e) {
      final error = e.errors.$1?.error ?? e.errors.$2?.error;
      _mostrarError(error);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _mostrarError(Object? error) {
    if (!mounted || error is ErrorNoAutorizado) return;
    setState(
      () => _error = error is ErrorApi
          ? error.mensaje
          : 'No se pudieron cargar los usuarios.',
    );
  }

  Future<void> _editar(Usuario usuario) async {
    final codigos = await showDialog<List<String>>(
      context: context,
      builder: (_) => DialogoAreas(usuario: usuario, areas: _areas),
    );
    if (codigos == null || !mounted) return;

    setState(() => _guardando.add(usuario.usuarioId));
    final mensajero = ScaffoldMessenger.of(context);
    try {
      final actualizado = await widget.sesion.api.asignarAreas(
        usuario.usuarioId,
        codigos,
      );
      if (!mounted) return;
      setState(() {
        _usuarios = [
          for (final u in _usuarios!)
            u.usuarioId == actualizado.usuarioId ? actualizado : u,
        ];
      });
      // Si la jefatura se cambió sus propias áreas, el menú las muestra.
      widget.sesion.actualizarUsuario(actualizado);
      mensajero
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Áreas de ${actualizado.nombre} guardadas')),
        );
    } on ErrorNoAutorizado {
      // La sesión se cierra sola.
    } on ErrorApi catch (e) {
      mensajero
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _guardando.remove(usuario.usuarioId));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Áreas del personal')),
      body: _cuerpo(context),
    );
  }

  Widget _cuerpo(BuildContext context) {
    final usuarios = _usuarios;
    if (usuarios == null) {
      if (_error != null) {
        return VistaError(mensaje: _error!, alReintentar: _cargar);
      }
      return const Center(child: CircularProgressIndicator());
    }
    final tema = Theme.of(context);
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView.separated(
        key: const ValueKey('lista_personal'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: usuarios.length + 1,
        separatorBuilder: (_, i) =>
            i == 0 ? const SizedBox.shrink() : const Divider(height: 1),
        itemBuilder: (context, i) {
          if (i == 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                'Toca a una persona para elegir sus áreas. El personal de sala '
                'solo ve los productos y las alertas de sus áreas.',
                style: tema.textTheme.bodySmall?.copyWith(
                  color: tema.colorScheme.onSurfaceVariant,
                ),
              ),
            );
          }
          final u = usuarios[i - 1];
          final guardando = _guardando.contains(u.usuarioId);
          return ListTile(
            key: ValueKey('usuario_${u.username}'),
            enabled: !guardando,
            leading: const Icon(Icons.person_outline),
            title: Text(u.nombre),
            subtitle: Text(
              '${u.rolLegible}${u.activo ? '' : ' · inactivo'}\n'
              '${u.textoAreas(totalAreas: _areas.length)}',
              key: ValueKey('areas_${u.username}'),
            ),
            isThreeLine: true,
            trailing: guardando
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.edit_outlined),
            onTap: guardando ? null : () => _editar(u),
          );
        },
      ),
    );
  }
}

/// Casillas con las áreas de un usuario, más "Todas". Devuelve los códigos
/// marcados, o `null` si se cancela.
class DialogoAreas extends StatefulWidget {
  const DialogoAreas({super.key, required this.usuario, required this.areas});

  final Usuario usuario;
  final List<Area> areas;

  @override
  State<DialogoAreas> createState() => _DialogoAreasState();
}

class _DialogoAreasState extends State<DialogoAreas> {
  late final Set<String> _marcadas = {
    for (final a in widget.usuario.areas) a.codigo,
  };

  bool? get _todas {
    final total = widget.areas.length;
    final marcadas = widget.areas.where((a) => _marcadas.contains(a.codigo));
    if (marcadas.isEmpty) return false;
    return marcadas.length == total ? true : null;
  }

  void _alternarTodas(bool? valor) {
    setState(() {
      if (_todas == true) {
        _marcadas.clear();
      } else {
        _marcadas.addAll(widget.areas.map((a) => a.codigo));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return AlertDialog(
      key: const ValueKey('dialogo_areas'),
      title: Text('Áreas de ${widget.usuario.nombre}'),
      contentPadding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView(
          shrinkWrap: true,
          children: [
            CheckboxListTile(
              key: const ValueKey('area_todas'),
              tristate: true,
              value: _todas,
              onChanged: _alternarTodas,
              title: const Text('Todas'),
              subtitle: const Text('Operario omnicanal'),
              controlAffinity: ListTileControlAffinity.leading,
            ),
            const Divider(height: 1),
            for (final a in widget.areas)
              CheckboxListTile(
                key: ValueKey('area_${a.codigo}'),
                value: _marcadas.contains(a.codigo),
                onChanged: (v) => setState(
                  () => v == true
                      ? _marcadas.add(a.codigo)
                      : _marcadas.remove(a.codigo),
                ),
                title: Text(a.nombre),
                controlAffinity: ListTileControlAffinity.leading,
              ),
            if (_marcadas.isEmpty && widget.usuario.esOperativo)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  'Sin áreas no verá productos ni alertas.',
                  style: tema.textTheme.bodySmall?.copyWith(
                    color: tema.colorScheme.error,
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const ValueKey('guardar_areas'),
          onPressed: () => Navigator.of(context).pop([
            for (final a in widget.areas)
              if (_marcadas.contains(a.codigo)) a.codigo,
          ]),
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

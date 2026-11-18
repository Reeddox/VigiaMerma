import 'dart:async';

import 'package:flutter/material.dart';

import '../estado/estado_alertas.dart';
import '../estado/sesion.dart';
import '../modelos/alerta.dart';
import '../widgets/fila_alerta.dart';
import '../widgets/menu_usuario.dart';
import '../widgets/vista_error.dart';
import 'pantalla_detalle.dart';

/// Alertas de riesgo alto del último cálculo (RF-36), con los botones para
/// marcarlas como revisadas o atendidas.
class PantallaAlertas extends StatefulWidget {
  const PantallaAlertas({super.key, required this.sesion});

  final Sesion sesion;

  static const mensajeSinAlertas =
      'No hay alertas de riesgo alto en el último cálculo.';

  @override
  State<PantallaAlertas> createState() => _PantallaAlertasState();
}

class _PantallaAlertasState extends State<PantallaAlertas> {
  late final EstadoAlertas _estado;

  @override
  void initState() {
    super.initState();
    _estado = EstadoAlertas(api: widget.sesion.api);
    unawaited(_estado.cargar());
  }

  @override
  void dispose() {
    _estado.dispose();
    super.dispose();
  }

  Future<void> _cambiarEstado(Alerta alerta, EstadoAlerta estado) async {
    final error = await _estado.cambiarEstado(alerta, estado);
    if (error == null || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(error)));
  }

  void _abrirDetalle(Alerta alerta) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PantallaDetalle(
          api: widget.sesion.api,
          sku: alerta.sku,
          descripcion: alerta.descripcion,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Alertas'),
        actions: [MenuUsuario(sesion: widget.sesion)],
      ),
      body: ListenableBuilder(
        listenable: _estado,
        builder: (context, _) => _cuerpo(context),
      ),
    );
  }

  Widget _cuerpo(BuildContext context) {
    final alertas = _estado.alertas;
    if (alertas == null) {
      if (_estado.error != null) {
        return VistaError(
          mensaje: _estado.error!,
          alReintentar: _estado.cargar,
        );
      }
      return const Center(child: CircularProgressIndicator());
    }

    final tema = Theme.of(context);
    final lista = RefreshIndicator(
      onRefresh: _estado.cargar,
      child: alertas.isEmpty
          ? ListView(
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
                  PantallaAlertas.mensajeSinAlertas,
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
            )
          : ListView.builder(
              key: const ValueKey('lista_alertas'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(top: 8, bottom: 16),
              itemCount: alertas.length,
              itemBuilder: (context, i) {
                final alerta = alertas[i];
                return FilaAlerta(
                  alerta: alerta,
                  enProceso: _estado.enProceso(alerta.alertaId),
                  alCambiarEstado: (estado) => _cambiarEstado(alerta, estado),
                  alTocar: () => _abrirDetalle(alerta),
                );
              },
            ),
    );

    // Si falla una recarga, se mantiene la lista anterior con el aviso.
    final error = _estado.error;
    if (error == null) return lista;
    final esquema = tema.colorScheme;
    return Column(
      children: [
        Container(
          key: const ValueKey('aviso_error_alertas'),
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: esquema.errorContainer,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(error, style: TextStyle(color: esquema.onErrorContainer)),
        ),
        Expanded(child: lista),
      ],
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../estado/estado_alertas.dart';
import '../estado/estado_listado.dart';
import '../estado/sesion.dart';
import '../servicios/copia_local.dart';
import '../servicios/notificaciones.dart';
import 'pantalla_alertas.dart';
import 'pantalla_listado.dart';

/// Pantalla principal con la barra inferior: *Riesgo* (listado por urgencia)
/// y *Alertas*, con el número de alertas sin atender.
///
/// Crea el estado del listado y el de las alertas, y los carga al abrir la
/// app: el número de la barra se ve desde el inicio, y las alertas usan el
/// listado para mostrar los datos actuales de cada producto. Las dos
/// pestañas se mantienen vivas con un `IndexedStack`, para que al cambiar de
/// una a otra no se pierdan los filtros ni la posición de la lista.
///
/// Las alertas se recargan al abrir la app, al volver a su pestaña y al
/// deslizar hacia abajo; después de *Listo*, la alerta cambia sin recargar.
///
/// Notificaciones push (RF-40): al tocar una se abre la pestaña Alertas. Si
/// llega con la app abierta, Android no la muestra, así que se muestra un
/// aviso con el botón *Ver* y se recargan las alertas y el número de la barra.
class PantallaPrincipal extends StatefulWidget {
  const PantallaPrincipal({
    super.key,
    required this.sesion,
    required this.copia,
  });

  final Sesion sesion;
  final CopiaLocalListado copia;

  @override
  State<PantallaPrincipal> createState() => _PantallaPrincipalState();
}

class _PantallaPrincipalState extends State<PantallaPrincipal> {
  int _pestana = 0;
  late final EstadoListado _listado;
  late final EstadoAlertas _alertas;
  final List<StreamSubscription<AvisoPush>> _avisos = [];

  @override
  void initState() {
    super.initState();
    _listado = EstadoListado(api: widget.sesion.api, copia: widget.copia);
    _alertas = EstadoAlertas(
      api: widget.sesion.api,
      buscarProducto: _listado.producto,
    );
    unawaited(_listado.cargar());
    unawaited(_alertas.cargar());

    final notificaciones = widget.sesion.notificaciones;
    if (notificaciones != null) {
      // Solo el personal de sala recibe notificaciones.
      if (widget.sesion.usuario?.esOperativo ?? false) {
        unawaited(notificaciones.pedirPermiso());
      }
      // La app se abrió tocando una notificación.
      if (notificaciones.tomarAperturaInicial() != null) _pestana = 1;
      _avisos
        ..add(notificaciones.recibidas.listen(_alRecibir))
        ..add(notificaciones.abiertas.listen((_) => _abrirAlertas()));
    }
  }

  /// Notificación con la app abierta: aviso propio y alertas al día.
  void _alRecibir(AvisoPush aviso) {
    if (!mounted) return;
    unawaited(_alertas.cargar());
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: const ValueKey('aviso_push'),
          content: Text(aviso.texto.isEmpty ? 'Nueva alerta' : aviso.texto),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 8),
          action: SnackBarAction(label: 'Ver', onPressed: _abrirAlertas),
        ),
      );
  }

  /// Cierra las pantallas abiertas encima (p. ej. un detalle) y muestra la
  /// pestaña Alertas recargada.
  void _abrirAlertas() {
    if (!mounted) return;
    Navigator.of(context).popUntil((ruta) => ruta.isFirst);
    unawaited(_alertas.cargar());
    setState(() => _pestana = 1);
  }

  @override
  void dispose() {
    for (final s in _avisos) {
      unawaited(s.cancel());
    }
    _listado.dispose();
    _alertas.dispose();
    super.dispose();
  }

  void _elegir(int pestana) {
    if (pestana == 1 && _pestana != 1) unawaited(_alertas.cargar());
    setState(() => _pestana = pestana);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _pestana,
        children: [
          PantallaListado(sesion: widget.sesion, estado: _listado),
          PantallaAlertas(
            sesion: widget.sesion,
            estado: _alertas,
            listado: _listado,
          ),
        ],
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: _alertas,
        builder: (context, _) {
          final sinAtender = _alertas.sinAtender;
          Widget conNumero(Icon icono) => Badge(
            key: const ValueKey('contador_alertas'),
            label: Text('$sinAtender'),
            isLabelVisible: sinAtender > 0,
            child: icono,
          );
          return NavigationBar(
            key: const ValueKey('barra_inferior'),
            selectedIndex: _pestana,
            onDestinationSelected: _elegir,
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.warning_amber_outlined),
                selectedIcon: Icon(Icons.warning_amber),
                label: 'Riesgo',
              ),
              NavigationDestination(
                icon: conNumero(const Icon(Icons.notifications_outlined)),
                selectedIcon: conNumero(const Icon(Icons.notifications)),
                label: 'Alertas',
                tooltip: sinAtender == 0
                    ? 'Alertas'
                    : 'Alertas, $sinAtender sin atender',
              ),
            ],
          );
        },
      ),
    );
  }
}

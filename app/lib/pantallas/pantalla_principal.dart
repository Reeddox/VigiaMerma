import 'dart:async';

import 'package:flutter/material.dart';

import '../estado/estado_alertas.dart';
import '../estado/estado_listado.dart';
import '../estado/sesion.dart';
import '../servicios/copia_local.dart';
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
  }

  @override
  void dispose() {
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

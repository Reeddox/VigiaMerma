import 'package:flutter/material.dart';

import '../estado/sesion.dart';
import '../servicios/copia_local.dart';
import 'pantalla_alertas.dart';
import 'pantalla_listado.dart';

/// Pantalla principal con la barra inferior: *Riesgo* (listado priorizado) y
/// *Alertas*.
///
/// Las dos pestañas se mantienen vivas con un `IndexedStack`, para que al
/// cambiar de una a otra no se pierdan los filtros ni la posición de la
/// lista. La de alertas se construye recién la primera vez que se abre, para
/// no pedir `/alertas` si el usuario no la usa.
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
  bool _alertasAbiertas = false;

  void _elegir(int pestana) {
    setState(() {
      _pestana = pestana;
      if (pestana == 1) _alertasAbiertas = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _pestana,
        children: [
          PantallaListado(sesion: widget.sesion, copia: widget.copia),
          if (_alertasAbiertas)
            PantallaAlertas(sesion: widget.sesion, visible: _pestana == 1)
          else
            const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        key: const ValueKey('barra_inferior'),
        selectedIndex: _pestana,
        onDestinationSelected: _elegir,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.warning_amber_outlined),
            selectedIcon: Icon(Icons.warning_amber),
            label: 'Riesgo',
          ),
          NavigationDestination(
            icon: Icon(Icons.notifications_outlined),
            selectedIcon: Icon(Icons.notifications),
            label: 'Alertas',
          ),
        ],
      ),
    );
  }
}

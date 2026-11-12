import 'dart:async';

import 'package:flutter/material.dart';

import 'config.dart';
import 'estado/sesion.dart';
import 'pantallas/pantalla_login.dart';
import 'pantallas/pantalla_temporal.dart';
import 'servicios/almacen_sesion.dart';
import 'servicios/cliente_api.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final sesion = Sesion(api: ClienteApi(), almacen: AlmacenSesionSeguro());
  unawaited(sesion.restaurar());
  runApp(VigiaMermaApp(sesion: sesion));
}

/// Raíz de la app. Muestra el inicio de sesión o la app según la [Sesion].
class VigiaMermaApp extends StatefulWidget {
  const VigiaMermaApp({super.key, required this.sesion});

  final Sesion sesion;

  @override
  State<VigiaMermaApp> createState() => _VigiaMermaAppState();
}

class _VigiaMermaAppState extends State<VigiaMermaApp> {
  final _navegador = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    widget.sesion.addListener(_alCambiarSesion);
  }

  @override
  void dispose() {
    widget.sesion.removeListener(_alCambiarSesion);
    super.dispose();
  }

  /// Al cerrarse la sesión (por el usuario o por un 401), se cierran las
  /// pantallas abiertas encima para que no quede ningún dato a la vista.
  void _alCambiarSesion() {
    if (!widget.sesion.activa) {
      _navegador.currentState?.popUntil((ruta) => ruta.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VigiaMerma',
      navigatorKey: _navegador,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(colorBase)),
      ),
      home: ListenableBuilder(
        listenable: widget.sesion,
        builder: (context, _) => switch (widget.sesion.estado) {
          EstadoSesion.restaurando => const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          ),
          EstadoSesion.sinSesion => PantallaLogin(sesion: widget.sesion),
          EstadoSesion.activa => PantallaTemporal(sesion: widget.sesion),
        },
      ),
    );
  }
}

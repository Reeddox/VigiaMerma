import 'dart:async';

import 'package:flutter/material.dart';

import 'config.dart';
import 'estado/sesion.dart';
import 'pantallas/pantalla_login.dart';
import 'pantallas/pantalla_principal.dart';
import 'servicios/almacen_sesion.dart';
import 'servicios/cliente_api.dart';
import 'servicios/copia_local.dart';
import 'servicios/notificaciones_firebase.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Notificaciones push (RF-40). Si Firebase no inicia, la app funciona igual.
  final notificaciones = await NotificacionesFirebase.iniciar();
  final copia = CopiaLocalListado();
  final sesion = Sesion(
    api: ClienteApi(),
    almacen: AlmacenSesionSeguro(),
    alCerrar: copia.borrar,
    notificaciones: notificaciones,
  );
  unawaited(sesion.restaurar());
  runApp(VigiaMermaApp(sesion: sesion, copia: copia));
}

/// Tema de la app, pensado para usarla en sala con una mano: todos los
/// botones miden al menos 48 dp de alto.
ThemeData temaApp() {
  const alto = Size(64, 48);
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: const Color(colorBase)),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: alto),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: alto),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: alto),
    ),
  );
}

/// Raíz de la app. Muestra el inicio de sesión o la app según la [Sesion].
class VigiaMermaApp extends StatefulWidget {
  const VigiaMermaApp({super.key, required this.sesion, required this.copia});

  final Sesion sesion;
  final CopiaLocalListado copia;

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
      theme: temaApp(),
      home: ListenableBuilder(
        listenable: widget.sesion,
        builder: (context, _) => switch (widget.sesion.estado) {
          EstadoSesion.restaurando => const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          ),
          EstadoSesion.sinSesion => PantallaLogin(sesion: widget.sesion),
          EstadoSesion.activa => PantallaPrincipal(
            sesion: widget.sesion,
            copia: widget.copia,
          ),
        },
      ),
    );
  }
}

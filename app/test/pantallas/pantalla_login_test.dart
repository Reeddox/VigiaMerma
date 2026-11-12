import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:vigiamerma/estado/sesion.dart';
import 'package:vigiamerma/main.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vigiamerma/pantallas/pantalla_listado.dart';
import 'package:vigiamerma/pantallas/pantalla_login.dart';
import 'package:vigiamerma/servicios/copia_local.dart';

import '../apoyo.dart';
import '../respuestas_api.dart';

final _campoUsuario = find.byKey(const ValueKey('campo_usuario'));
final _campoContrasena = find.byKey(const ValueKey('campo_contrasena'));
final _botonIngresar = find.byKey(const ValueKey('boton_ingresar'));

/// Abre la app completa con [sesion] ya restaurada.
Future<void> _abrirApp(WidgetTester tester, Sesion sesion) async {
  await sesion.restaurar();
  await tester.pumpWidget(
    VigiaMermaApp(sesion: sesion, copia: CopiaLocalListado()),
  );
  await tester.pump();
}

Future<void> _escribirYIngresar(
  WidgetTester tester, {
  String usuario = 'oscar',
  String contrasena = 'clave',
}) async {
  await tester.enterText(_campoUsuario, usuario);
  await tester.enterText(_campoContrasena, contrasena);
  await tester.tap(_botonIngresar);
  await tester.pump();
}

bool _contrasenaOculta(WidgetTester tester) => tester
    .widget<EditableText>(
      find.descendant(
        of: _campoContrasena,
        matching: find.byType(EditableText),
      ),
    )
    .obscureText;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'RNF-01: sin sesión se muestra el inicio de sesión y ningún dato',
    (tester) async {
      final sesion = sesionDePrueba((_) async => throw StateError('sin red'));
      await _abrirApp(tester, sesion);

      expect(find.byType(PantallaLogin), findsOneWidget);
      expect(_campoUsuario, findsOneWidget);
      expect(_campoContrasena, findsOneWidget);
      expect(find.text('Ingresar'), findsOneWidget);
      expect(find.text('Cerrar sesión'), findsNothing);
    },
  );

  testWidgets('RF-01: pide usuario y contraseña antes de llamar a la API', (
    tester,
  ) async {
    final solicitudes = <http.Request>[];
    final sesion = sesionDePrueba(apiFalsa(), solicitudes: solicitudes);
    await _abrirApp(tester, sesion);

    await tester.tap(_botonIngresar);
    await tester.pump();

    expect(find.text('Ingresa tu usuario'), findsOneWidget);
    expect(find.text('Ingresa tu contraseña'), findsOneWidget);
    expect(solicitudes, isEmpty);
  });

  testWidgets('el botón del ojo muestra y oculta la contraseña', (
    tester,
  ) async {
    final sesion = sesionDePrueba(apiFalsa());
    await _abrirApp(tester, sesion);

    expect(_contrasenaOculta(tester), isTrue);
    await tester.tap(find.byTooltip('Mostrar contraseña'));
    await tester.pump();
    expect(_contrasenaOculta(tester), isFalse);
    await tester.tap(find.byTooltip('Ocultar contraseña'));
    await tester.pump();
    expect(_contrasenaOculta(tester), isTrue);
  });

  testWidgets(
    'RF-01: muestra el error de la API con credenciales incorrectas',
    (tester) async {
      final sesion = sesionDePrueba(
        (_) async =>
            respuestaJson({'detail': 'Usuario o contraseña incorrectos'}, 401),
      );
      await _abrirApp(tester, sesion);

      await _escribirYIngresar(tester, contrasena: 'mala');
      await tester.pumpAndSettle();

      expect(find.text('Usuario o contraseña incorrectos'), findsOneWidget);
      expect(find.byType(PantallaLogin), findsOneWidget);
    },
  );

  testWidgets('muestra el aviso de sin conexión', (tester) async {
    final sesion = sesionDePrueba(
      (_) async => throw http.ClientException('sin red'),
    );
    await _abrirApp(tester, sesion);

    await _escribirYIngresar(tester);
    await tester.pumpAndSettle();

    expect(find.textContaining('No hay conexión'), findsOneWidget);
  });

  testWidgets('RF-01: ingresa, muestra nombre y rol, y cierra sesión', (
    tester,
  ) async {
    final solicitudes = <http.Request>[];
    final almacen = AlmacenSesionEnMemoria();
    final sesion = sesionDePrueba(
      apiFalsa(),
      almacen: almacen,
      solicitudes: solicitudes,
    );
    await _abrirApp(tester, sesion);

    await _escribirYIngresar(tester, usuario: '  oscar ', contrasena: 'clave');
    await tester.pumpAndSettle();

    expect(solicitudes.first.url.path, '/auth/login');
    expect(solicitudes.first.bodyFields, {
      'username': 'oscar',
      'password': 'clave',
    });
    expect(find.byType(PantallaListado), findsOneWidget);
    expect(almacen.guardada, isNotNull);

    await tester.tap(find.byTooltip('Menú de usuario'));
    await tester.pumpAndSettle();
    expect(find.text('Oscar Acevedo'), findsOneWidget);
    expect(find.text('Administrador'), findsOneWidget);

    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();

    expect(find.byType(PantallaLogin), findsOneWidget);
    expect(find.byType(PantallaListado), findsNothing);
    expect(almacen.guardada, isNull);
  });

  testWidgets('avisa que el servidor se está activando si tarda más de 6 s', (
    tester,
  ) async {
    final sesion = sesionDePrueba(
      apiFalsa(demoraLogin: const Duration(seconds: 20)),
    );
    await _abrirApp(tester, sesion);

    await _escribirYIngresar(tester);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    expect(find.text(PantallaLogin.avisoServidorLento), findsNothing);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text(PantallaLogin.avisoServidorLento), findsOneWidget);

    await tester.pump(const Duration(seconds: 14));
    await tester.pumpAndSettle();
    expect(find.text(PantallaLogin.avisoServidorLento), findsNothing);
    expect(find.byType(PantallaListado), findsOneWidget);
  });

  testWidgets('con sesión guardada abre directo, sin pedir login', (
    tester,
  ) async {
    final sesion = sesionDePrueba(
      apiFalsa(),
      almacen: AlmacenSesionEnMemoria(sesionGuardada()),
    );
    await _abrirApp(tester, sesion);
    await tester.pumpAndSettle();

    expect(find.byType(PantallaLogin), findsNothing);
    expect(find.byType(PantallaListado), findsOneWidget);
  });

  testWidgets('RNF-01: si la sesión expira vuelve al login con el motivo', (
    tester,
  ) async {
    final sesion = sesionDePrueba(
      (_) async => respuestaJson({'detail': 'Sesión no válida'}, 401),
      almacen: AlmacenSesionEnMemoria(sesionGuardada()),
    );
    await _abrirApp(tester, sesion);
    await tester.pumpAndSettle();

    expect(find.byType(PantallaLogin), findsOneWidget);
    expect(find.text(Sesion.mensajeExpirada), findsOneWidget);
  });
}

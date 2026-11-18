import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vigiamerma/estado/sesion.dart';
import 'package:vigiamerma/main.dart';
import 'package:vigiamerma/pantallas/pantalla_alertas.dart';
import 'package:vigiamerma/pantallas/pantalla_detalle.dart';
import 'package:vigiamerma/pantallas/pantalla_listado.dart';
import 'package:vigiamerma/pantallas/pantalla_login.dart';
import 'package:vigiamerma/servicios/copia_local.dart';
import 'package:vigiamerma/utilidades/formato.dart';

import '../apoyo.dart';
import '../respuestas_api.dart';

final _copia = CopiaLocalListado(reloj: () => ahoraPrueba);

/// Abre la app con una sesión iniciada (token `guardado`).
Future<Sesion> _abrirApp(
  WidgetTester tester,
  Future<http.Response> Function(http.Request) api, {
  List<http.Request>? solicitudes,
  AlmacenSesionEnMemoria? almacen,
}) async {
  tester.view.physicalSize = const Size(392 * 3, 800 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final sesion = sesionDePrueba(
    api,
    almacen: almacen ?? AlmacenSesionEnMemoria(sesionGuardada()),
    solicitudes: solicitudes,
    alCerrar: _copia.borrar,
  );
  await sesion.restaurar();
  await tester.pumpWidget(VigiaMermaApp(sesion: sesion, copia: _copia));
  await tester.pumpAndSettle();
  return sesion;
}

/// Toca la pestaña [nombre] de la barra inferior.
Future<void> _irA(WidgetTester tester, String nombre) async {
  await tester.tap(
    find.descendant(
      of: find.byKey(const ValueKey('barra_inferior')),
      matching: find.text(nombre),
    ),
  );
  await tester.pumpAndSettle();
}

/// Abre la app directamente en la pestaña de alertas.
Future<Sesion> _abrirAlertas(
  WidgetTester tester,
  Future<http.Response> Function(http.Request) api, {
  List<http.Request>? solicitudes,
  AlmacenSesionEnMemoria? almacen,
}) async {
  final sesion = await _abrirApp(
    tester,
    api,
    solicitudes: solicitudes,
    almacen: almacen,
  );
  await _irA(tester, 'Alertas');
  return sesion;
}

/// Texto de la etiqueta de estado de la alerta [id].
String? _estadoDe(WidgetTester tester, int id) => tester
    .widget<Text>(
      find.descendant(
        of: find.byKey(ValueKey('estado_alerta_$id')),
        matching: find.byType(Text),
      ),
    )
    .data;

/// `true` si el botón con [clave] se puede tocar.
bool _activo(WidgetTester tester, String clave) =>
    tester.widget<ButtonStyleButton>(find.byKey(ValueKey(clave))).enabled;

int _pedidos(List<http.Request> solicitudes, String metodo, String ruta) =>
    solicitudes.where((s) => s.method == metodo && s.url.path == ruta).length;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('RF-36: lista las alertas del último cálculo con su estado', (
    tester,
  ) async {
    await _abrirAlertas(tester, apiFalsa());

    expect(find.text('Lechuga costina'), findsOneWidget);
    expect(find.text('Yogur control FEFO (caso de prueba)'), findsOneWidget);
    expect(
      find.text('100 % en riesgo · 22 unidades en riesgo · 12-11-2026'),
      findsOneWidget,
    );

    expect(_estadoDe(tester, 7), 'Pendiente');
    expect(_estadoDe(tester, 8), 'Revisada');
    final hora = formatearFechaHora(
      DateTime.parse('2026-11-12T08:30:00-03:00').toLocal(),
    );
    expect(find.text('Revisada por Sebastián Ojeda el $hora'), findsOneWidget);

    // Pendiente: se puede marcar de las dos formas. Revisada: solo atendida.
    expect(_activo(tester, 'revisada_7'), isTrue);
    expect(_activo(tester, 'atendida_7'), isTrue);
    expect(_activo(tester, 'revisada_8'), isFalse);
    expect(_activo(tester, 'atendida_8'), isTrue);
  });

  // PATCH con {"estado": "atendida"} y Bearer; solo cambia esa fila.
  testWidgets('RF-36: Atendida envía PATCH y actualiza solo esa fila', (
    tester,
  ) async {
    final solicitudes = <http.Request>[];
    await _abrirAlertas(tester, apiFalsa(), solicitudes: solicitudes);
    expect(_pedidos(solicitudes, 'GET', '/alertas'), 1);

    await tester.tap(find.byKey(const ValueKey('atendida_7')));
    await tester.pumpAndSettle();

    // La solicitud.
    final patch = solicitudes.singleWhere((s) => s.method == 'PATCH');
    expect(patch.url.path, '/alertas/7');
    expect(patch.headers['Authorization'], 'Bearer guardado');
    expect(patch.headers['Content-Type'], startsWith('application/json'));
    expect(jsonDecode(patch.body), {'estado': 'atendida'});

    // La fila muestra el nuevo estado y quién la atendió.
    expect(_estadoDe(tester, 7), 'Atendida');
    final hora = formatearFechaHora(
      DateTime.parse('2026-11-12T10:15:00-03:00').toLocal(),
    );
    expect(find.text('Atendida por Oscar Acevedo el $hora'), findsOneWidget);
    expect(_activo(tester, 'revisada_7'), isFalse);
    expect(_activo(tester, 'atendida_7'), isFalse);

    // La otra fila no cambia y la lista no se volvió a pedir.
    expect(_estadoDe(tester, 8), 'Revisada');
    expect(_pedidos(solicitudes, 'GET', '/alertas'), 1);
  });

  testWidgets('RF-36: Revisada envía PATCH y muestra el nuevo estado', (
    tester,
  ) async {
    final solicitudes = <http.Request>[];
    await _abrirAlertas(tester, apiFalsa(), solicitudes: solicitudes);

    await tester.tap(find.byKey(const ValueKey('revisada_7')));
    await tester.pumpAndSettle();

    final patch = solicitudes.singleWhere((s) => s.method == 'PATCH');
    expect(jsonDecode(patch.body), {'estado': 'revisada'});
    expect(_estadoDe(tester, 7), 'Revisada');
    expect(_activo(tester, 'revisada_7'), isFalse);
    expect(_activo(tester, 'atendida_7'), isTrue);
  });

  testWidgets('RF-36: si el PATCH falla, avisa y la fila no cambia', (
    tester,
  ) async {
    final base = apiFalsa();
    await _abrirAlertas(tester, (s) async {
      if (s.method == 'PATCH') {
        return respuestaJson({'detail': 'No se pudo guardar el estado'}, 500);
      }
      return base(s);
    });

    await tester.tap(find.byKey(const ValueKey('atendida_7')));
    await tester.pumpAndSettle();

    expect(find.text('No se pudo guardar el estado'), findsOneWidget);
    expect(_estadoDe(tester, 7), 'Pendiente');
    expect(_activo(tester, 'atendida_7'), isTrue);
  });

  testWidgets('RF-36: deslizar hacia abajo recarga la lista', (tester) async {
    final solicitudes = <http.Request>[];
    var vacia = false;
    final conAlertas = apiFalsa();
    final sinAlertas = apiFalsa(alertas: const []);
    await _abrirAlertas(
      tester,
      (s) => vacia ? sinAlertas(s) : conAlertas(s),
      solicitudes: solicitudes,
    );
    expect(find.text('Lechuga costina'), findsOneWidget);

    // En el servidor se resolvieron las alertas: la recarga llega vacía.
    vacia = true;
    await tester.fling(
      find.byKey(const ValueKey('lista_alertas')),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();

    expect(_pedidos(solicitudes, 'GET', '/alertas'), 2);
    expect(find.text('Lechuga costina'), findsNothing);
    expect(find.text(PantallaAlertas.mensajeSinAlertas), findsOneWidget);
  });

  testWidgets('las alertas caben en un teléfono angosto (360 px)', (
    tester,
  ) async {
    await _abrirAlertas(tester, apiFalsa());
    tester.view.physicalSize = const Size(360 * 3, 740 * 3);
    await tester.pumpAndSettle();

    // Un desborde haría fallar la prueba con una excepción de diseño.
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('atendida_7')), findsOneWidget);
  });

  testWidgets('RF-36: sin alertas muestra un mensaje claro', (tester) async {
    await _abrirAlertas(tester, apiFalsa(alertas: const []));

    expect(find.text(PantallaAlertas.mensajeSinAlertas), findsOneWidget);
    expect(find.text('Desliza hacia abajo para actualizar.'), findsOneWidget);
  });

  testWidgets('sin conexión: avisa y permite reintentar', (tester) async {
    final base = apiFalsa();
    var conRed = false;
    await _abrirAlertas(tester, (s) async {
      if (s.url.path == '/alertas' && !conRed) {
        throw http.ClientException('sin red');
      }
      return base(s);
    });

    expect(find.textContaining('No hay conexión'), findsOneWidget);
    conRed = true;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Lechuga costina'), findsOneWidget);
  });

  testWidgets('RF-36, RF-03: tocar una alerta abre el detalle del producto', (
    tester,
  ) async {
    await _abrirAlertas(tester, apiFalsa());

    await tester.tap(find.text('Yogur control FEFO (caso de prueba)'));
    await tester.pumpAndSettle();

    expect(find.byType(PantallaDetalle), findsOneWidget);
    expect(find.byKey(const ValueKey('a_retirar_LC-A')), findsOneWidget);
  });

  testWidgets(
    'barra inferior: cambia entre Riesgo y Alertas sin perder la búsqueda',
    (tester) async {
      final solicitudes = <http.Request>[];
      await _abrirApp(tester, apiFalsa(), solicitudes: solicitudes);

      // Empieza en Riesgo y no pide las alertas hasta abrir la pestaña.
      expect(find.text('Productos en riesgo'), findsOneWidget);
      expect(_pedidos(solicitudes, 'GET', '/alertas'), 0);
      await tester.enterText(find.byKey(const ValueKey('buscador')), 'yogur');
      await tester.pumpAndSettle();

      await _irA(tester, 'Alertas');
      expect(find.byType(PantallaAlertas), findsOneWidget);
      expect(_pedidos(solicitudes, 'GET', '/alertas'), 1);

      await _irA(tester, 'Riesgo');
      expect(find.text('Productos en riesgo'), findsOneWidget);
      expect(find.text('Yogur control (caso de prueba)'), findsOneWidget);
      expect(find.text('Lechuga costina'), findsNothing);

      // Volver a Alertas no la vuelve a pedir: la pestaña sigue viva.
      await _irA(tester, 'Alertas');
      expect(_pedidos(solicitudes, 'GET', '/alertas'), 1);
    },
  );

  testWidgets(
    'RF-01: cerrar sesión desde el menú borra el token y la copia local',
    (tester) async {
      final almacen = AlmacenSesionEnMemoria(sesionGuardada());
      final sesion = await _abrirAlertas(tester, apiFalsa(), almacen: almacen);
      // El listado ya se abrió y guardó su copia local.
      expect(await _copia.leer(), isNotNull);
      expect(sesion.api.token, 'guardado');

      // El ícono de la barra superior muestra nombre, rol y Cerrar sesión.
      await tester.tap(find.byTooltip('Menú de usuario').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Oscar Acevedo'), findsOneWidget);
      expect(find.text('Administrador'), findsOneWidget);
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();

      expect(find.byType(PantallaLogin), findsOneWidget);
      expect(find.byType(PantallaListado), findsNothing);
      expect(sesion.api.token, isNull); // token en memoria
      expect(almacen.guardada, isNull); // token guardado en el teléfono
      expect(await _copia.leer(), isNull); // copia local del listado
      final preferencias = await SharedPreferences.getInstance();
      expect(preferencias.containsKey(CopiaLocalListado.clave), isFalse);
    },
  );
}

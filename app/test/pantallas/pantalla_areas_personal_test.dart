import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:vigiamerma/estado/sesion.dart';
import 'package:vigiamerma/pantallas/pantalla_areas_personal.dart';

import '../apoyo.dart';
import '../respuestas_api.dart';

/// Abre "Áreas del personal" con la sesión de [usuario] (por defecto, el
/// administrador).
Future<Sesion> _abrir(
  WidgetTester tester,
  Future<http.Response> Function(http.Request) api, {
  List<http.Request>? solicitudes,
  Map<String, dynamic>? usuario,
}) async {
  tester.view.physicalSize = const Size(392 * 3, 800 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final sesion = sesionDePrueba(
    api,
    almacen: AlmacenSesionEnMemoria(sesionGuardada(usuario: usuario)),
    solicitudes: solicitudes,
  );
  await sesion.restaurar();
  await sesion.validacion;
  await tester.pumpWidget(
    MaterialApp(home: PantallaAreasPersonal(sesion: sesion)),
  );
  await tester.pumpAndSettle();
  return sesion;
}

String? _areasDe(WidgetTester tester, String username) => tester
    .widget<Text>(find.byKey(ValueKey('areas_$username')))
    .data;

bool? _marcada(WidgetTester tester, String clave) =>
    tester.widget<CheckboxListTile>(find.byKey(ValueKey(clave))).value;

void main() {
  testWidgets('RF-37: lista a cada usuario con su rol y sus áreas', (
    tester,
  ) async {
    await _abrir(tester, apiFalsa());

    expect(find.text('Ana Carnes'), findsOneWidget);
    expect(_areasDe(tester, 'carnes'), 'Operativo\nCarnes');
    expect(_areasDe(tester, 'jefa'), 'Jefatura\nVe todas las áreas');
    expect(_areasDe(tester, 'nuevo'), 'Operativo\nSin áreas asignadas');
  });

  testWidgets('RF-37: marcar áreas y guardar envía PUT y actualiza la fila', (
    tester,
  ) async {
    final solicitudes = <http.Request>[];
    await _abrir(tester, apiFalsa(), solicitudes: solicitudes);

    await tester.tap(find.byKey(const ValueKey('usuario_carnes')));
    await tester.pumpAndSettle();
    expect(find.text('Áreas de Ana Carnes'), findsOneWidget);
    expect(_marcada(tester, 'area_carnes'), isTrue);
    expect(_marcada(tester, 'area_lacteos'), isFalse);
    expect(_marcada(tester, 'area_todas'), isNull); // algunas marcadas

    await tester.tap(find.byKey(const ValueKey('area_lacteos')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('guardar_areas')));
    await tester.pumpAndSettle();

    final put = solicitudes.singleWhere((s) => s.method == 'PUT');
    expect(put.url.path, '/usuarios/5/areas');
    expect(put.headers['Authorization'], 'Bearer guardado');
    expect(jsonDecode(put.body), {
      'areas': ['carnes', 'lacteos'],
    });
    expect(_areasDe(tester, 'carnes'), 'Operativo\nCarnes, Lácteos');
    expect(find.text('Áreas de Ana Carnes guardadas'), findsOneWidget);
  });

  testWidgets('RF-37: "Todas" marca y desmarca todas las áreas', (
    tester,
  ) async {
    final solicitudes = <http.Request>[];
    await _abrir(tester, apiFalsa(), solicitudes: solicitudes);

    await tester.tap(find.byKey(const ValueKey('usuario_nuevo')));
    await tester.pumpAndSettle();
    expect(_marcada(tester, 'area_todas'), isFalse);
    expect(find.text('Sin áreas no verá productos ni alertas.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('area_todas')));
    await tester.pumpAndSettle();
    expect(_marcada(tester, 'area_todas'), isTrue);
    expect(_marcada(tester, 'area_carnes'), isTrue);
    expect(_marcada(tester, 'area_frutas_verduras'), isTrue);
    expect(_marcada(tester, 'area_lacteos'), isTrue);

    await tester.tap(find.byKey(const ValueKey('guardar_areas')));
    await tester.pumpAndSettle();

    final put = solicitudes.singleWhere((s) => s.method == 'PUT');
    expect(jsonDecode(put.body), {
      'areas': ['carnes', 'frutas_verduras', 'lacteos'],
    });
    expect(_areasDe(tester, 'nuevo'), 'Operativo\nTodas las áreas');

    // Y "Todas" otra vez las desmarca.
    await tester.tap(find.byKey(const ValueKey('usuario_nuevo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('area_todas')));
    await tester.pumpAndSettle();
    expect(_marcada(tester, 'area_carnes'), isFalse);
    expect(_marcada(tester, 'area_todas'), isFalse);
  });

  testWidgets('RF-37: cancelar no envía nada', (tester) async {
    final solicitudes = <http.Request>[];
    await _abrir(tester, apiFalsa(), solicitudes: solicitudes);

    await tester.tap(find.byKey(const ValueKey('usuario_carnes')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('area_lacteos')));
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(solicitudes.where((s) => s.method == 'PUT'), isEmpty);
    expect(_areasDe(tester, 'carnes'), 'Operativo\nCarnes');
  });

  testWidgets('RF-37: si la API rechaza el cambio, avisa y la fila no cambia', (
    tester,
  ) async {
    final base = apiFalsa();
    await _abrir(tester, (s) async {
      if (s.method == 'PUT') {
        return respuestaJson({'detail': 'No existe el área: flores'}, 422);
      }
      return base(s);
    });

    await tester.tap(find.byKey(const ValueKey('usuario_carnes')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('area_lacteos')));
    await tester.tap(find.byKey(const ValueKey('guardar_areas')));
    await tester.pumpAndSettle();

    expect(find.text('No existe el área: flores'), findsOneWidget);
    expect(_areasDe(tester, 'carnes'), 'Operativo\nCarnes');
  });

  testWidgets('RF-37: si la jefatura cambia sus propias áreas, la sesión las '
      'conoce', (tester) async {
    final sesion = await _abrir(
      tester,
      apiFalsa(usuario: jsonUsuarioJefa),
      usuario: jsonUsuarioJefa,
    );
    expect(sesion.usuario!.areas, isEmpty);

    await tester.tap(find.byKey(const ValueKey('usuario_jefa')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('area_lacteos')));
    await tester.tap(find.byKey(const ValueKey('guardar_areas')));
    await tester.pumpAndSettle();

    expect(sesion.usuario!.areas.map((a) => a.nombre), ['Lácteos']);
  });

  testWidgets('sin conexión: avisa y permite reintentar', (tester) async {
    final base = apiFalsa();
    var conRed = false;
    await _abrir(tester, (s) async {
      if (s.url.path == '/usuarios' && !conRed) {
        throw http.ClientException('sin red');
      }
      return base(s);
    });

    expect(find.textContaining('No hay conexión'), findsOneWidget);
    conRed = true;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Ana Carnes'), findsOneWidget);
  });
}

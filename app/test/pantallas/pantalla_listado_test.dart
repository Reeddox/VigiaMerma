import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vigiamerma/main.dart';
import 'package:vigiamerma/modelos/listado_riesgo.dart';
import 'package:vigiamerma/pantallas/pantalla_listado.dart';
import 'package:vigiamerma/pantallas/pantalla_login.dart';
import 'package:vigiamerma/servicios/copia_local.dart';
import 'package:vigiamerma/utilidades/formato.dart';

import '../apoyo.dart';
import '../respuestas_api.dart';

const _lechuga = 'Lechuga costina';
const _yogur = 'Yogur control (caso de prueba)';
const _platano = 'Plátano';

/// El listado de ejemplo con los productos en orden inverso (de menor a
/// mayor IR), para comprobar que la pantalla los ordena.
final _riesgoDesordenado = {
  ...jsonRiesgo,
  'productos': (jsonRiesgo['productos'] as List).reversed.toList(),
};

final _copia = CopiaLocalListado(reloj: () => ahoraPrueba);

/// Abre la app con una sesión ya iniciada, lo que muestra el listado.
Future<void> _abrirListado(
  WidgetTester tester,
  Future<http.Response> Function(http.Request) api, {
  List<http.Request>? solicitudes,
  AlmacenSesionEnMemoria? almacen,
}) async {
  final sesion = sesionDePrueba(
    api,
    almacen: almacen ?? AlmacenSesionEnMemoria(sesionGuardada()),
    solicitudes: solicitudes,
    alCerrar: _copia.borrar,
  );
  await sesion.restaurar();
  await tester.pumpWidget(VigiaMermaApp(sesion: sesion, copia: _copia));
  await tester.pumpAndSettle();
}

/// API que no responde: sin conexión.
Future<http.Response> _sinConexion(http.Request _) async =>
    throw http.ClientException('sin red');

double _y(WidgetTester tester, String texto) =>
    tester.getTopLeft(find.text(texto)).dy;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('RF-29: ordena de mayor a menor IR y muestra cada dato', (
    tester,
  ) async {
    await _abrirListado(tester, apiFalsa(riesgo: _riesgoDesordenado));

    // Orden: alto (IR 100 %), medio (38 %), bajo (0 %).
    expect(_y(tester, _lechuga), lessThan(_y(tester, _yogur)));
    expect(_y(tester, _yogur), lessThan(_y(tester, _platano)));

    // Encabezado con fecha de cálculo y hora de actualización.
    final hora = formatearHora(
      DateTime.parse('2026-11-12T02:05:10.123456-03:00').toLocal(),
    );
    expect(
      find.text('Cálculo del 12-11-2026 · actualizado $hora'),
      findsOneWidget,
    );

    // Leyenda que explica el porcentaje, una sola vez sobre el listado.
    expect(find.text(PantallaListado.leyendaPorcentaje), findsOneWidget);

    // Lechuga: alto, retirar hoy, 22 u., 1 lote, 100 % en riesgo.
    expect(find.text('100 % en riesgo'), findsOneWidget);
    expect(find.text('Retirar hoy'), findsOneWidget);
    expect(find.text('22 u. en riesgo'), findsOneWidget);
    expect(find.text('1 lote'), findsNWidgets(2));
    expect(find.text('Alto'), findsOneWidget);

    // Yogur: medio, retiro en 2 días, 45 u., 38 % en riesgo.
    expect(find.text('38 % en riesgo'), findsOneWidget);
    expect(find.text('Retiro en 2 días'), findsOneWidget);
    expect(find.text('45 u. en riesgo'), findsOneWidget);
    expect(find.text('Medio'), findsOneWidget);

    // Plátano: KG con 1 decimal, sin stock.
    expect(find.text('0,0 kg en riesgo'), findsOneWidget);
    expect(find.text('Sin stock'), findsOneWidget);
    expect(find.text('0 lotes'), findsOneWidget);
    expect(find.text('0 % en riesgo'), findsOneWidget);
  });

  testWidgets('las filas caben en un teléfono angosto (360 px)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360 * 3, 740 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await _abrirListado(tester, apiFalsa());

    // Un desborde de diseño haría fallar la prueba con una excepción.
    expect(tester.takeException(), isNull);
    expect(find.text('100 % en riesgo'), findsOneWidget);
  });

  testWidgets('RF-29: los chips muestran el conteo y filtran por nivel', (
    tester,
  ) async {
    await _abrirListado(tester, apiFalsa());

    expect(find.text('Alto (1)'), findsOneWidget);
    expect(find.text('Medio (1)'), findsOneWidget);
    expect(find.text('Bajo (1)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('chip_alto')));
    await tester.pumpAndSettle();
    expect(find.text(_lechuga), findsOneWidget);
    expect(find.text(_yogur), findsNothing);
    expect(find.text(_platano), findsNothing);

    await tester.tap(find.byKey(const ValueKey('chip_medio')));
    await tester.pumpAndSettle();
    expect(find.text(_lechuga), findsOneWidget);
    expect(find.text(_yogur), findsOneWidget);
    expect(find.text(_platano), findsNothing);

    await tester.tap(find.byKey(const ValueKey('chip_alto')));
    await tester.tap(find.byKey(const ValueKey('chip_medio')));
    await tester.pumpAndSettle();
    expect(find.text(_platano), findsOneWidget);
  });

  testWidgets('RF-02: busca por nombre sin tildes ni mayúsculas, y por SKU', (
    tester,
  ) async {
    await _abrirListado(tester, apiFalsa());
    final buscador = find.byKey(const ValueKey('buscador'));

    await tester.enterText(buscador, 'PLATANO');
    await tester.pumpAndSettle();
    expect(find.text(_platano), findsOneWidget);
    expect(find.text(_lechuga), findsNothing);
    expect(find.text(_yogur), findsNothing);

    await tester.enterText(buscador, 'yógur');
    await tester.pumpAndSettle();
    expect(find.text(_yogur), findsOneWidget);
    expect(find.text(_platano), findsNothing);
    // Los conteos de los chips siguen a la búsqueda.
    expect(find.text('Alto (0)'), findsOneWidget);
    expect(find.text('Medio (1)'), findsOneWidget);

    await tester.enterText(buscador, '2008');
    await tester.pumpAndSettle();
    expect(find.text(_lechuga), findsOneWidget);
    expect(find.text(_yogur), findsNothing);

    await tester.enterText(buscador, 'xyz');
    await tester.pumpAndSettle();
    expect(
      find.text('Ningún producto coincide con los filtros.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Limpiar filtros'));
    await tester.pumpAndSettle();
    expect(find.text(_lechuga), findsOneWidget);
    expect(find.text(_yogur), findsOneWidget);
    expect(find.text(_platano), findsOneWidget);
  });

  testWidgets('filtra por categoría', (tester) async {
    await _abrirListado(tester, apiFalsa());

    await tester.tap(find.byKey(const ValueKey('filtro_categoria')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lácteos').last);
    await tester.pumpAndSettle();

    expect(find.text(_yogur), findsOneWidget);
    expect(find.text(_lechuga), findsNothing);
    expect(find.text(_platano), findsNothing);

    await tester.tap(find.byKey(const ValueKey('filtro_categoria')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Todas las categorías'));
    await tester.pumpAndSettle();
    expect(find.text(_lechuga), findsOneWidget);
  });

  group('Copia local', () {
    testWidgets('guarda el listado recibido', (tester) async {
      await _abrirListado(tester, apiFalsa());

      final guardado = await _copia.leer();
      expect(guardado!.guardadoEn, ahoraPrueba);
      expect(guardado.listado.productos.length, 3);
      expect(find.byKey(const ValueKey('aviso_sin_conexion')), findsNothing);
    });

    testWidgets('sin conexión muestra la copia con la fecha en que se guardó', (
      tester,
    ) async {
      await _copia.guardar(ListadoRiesgo.desdeJson(jsonRiesgo));

      await _abrirListado(tester, _sinConexion);

      expect(
        find.text(
          'Sin conexión. Mostrando el listado guardado el 12-11-2026 10:00',
        ),
        findsOneWidget,
      );
      expect(find.text(_lechuga), findsOneWidget);
      expect(find.text(_yogur), findsOneWidget);
    });

    testWidgets('sin conexión y sin copia muestra el error y Reintentar', (
      tester,
    ) async {
      await _abrirListado(tester, _sinConexion);

      expect(find.textContaining('No hay conexión'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
      expect(find.text(_lechuga), findsNothing);
    });

    testWidgets('al deslizar hacia abajo recarga y quita el aviso', (
      tester,
    ) async {
      await _copia.guardar(ListadoRiesgo.desdeJson(jsonRiesgo));
      var conexion = false;
      final solicitudes = <http.Request>[];
      final api = apiFalsa();

      await _abrirListado(
        tester,
        (s) => conexion ? api(s) : _sinConexion(s),
        solicitudes: solicitudes,
      );
      expect(find.byKey(const ValueKey('aviso_sin_conexion')), findsOneWidget);

      conexion = true;
      await tester.fling(
        find.byKey(const ValueKey('lista_productos')),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      final pedidosRiesgo = solicitudes.where((s) => s.url.path == '/riesgo');
      expect(pedidosRiesgo.length, 2);
      expect(find.byKey(const ValueKey('aviso_sin_conexion')), findsNothing);
      expect(find.text(_lechuga), findsOneWidget);
    });

    testWidgets('RNF-01: cerrar sesión desde el menú borra la copia', (
      tester,
    ) async {
      final almacen = AlmacenSesionEnMemoria(sesionGuardada());
      await _abrirListado(tester, apiFalsa(), almacen: almacen);
      expect(await _copia.leer(), isNotNull);

      await tester.tap(find.byTooltip('Menú de usuario'));
      await tester.pumpAndSettle();
      expect(find.text('Oscar Acevedo'), findsOneWidget);
      expect(find.text('Administrador'), findsOneWidget);
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();

      expect(find.byType(PantallaLogin), findsOneWidget);
      expect(await _copia.leer(), isNull);
      expect(almacen.guardada, isNull);
    });
  });
}

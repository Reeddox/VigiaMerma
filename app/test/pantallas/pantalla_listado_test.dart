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

/// Pantalla alta, para que la lista (que construye solo lo visible) muestre
/// todas las secciones.
void _pantallaAlta(WidgetTester tester) {
  tester.view.physicalSize = const Size(400 * 3, 1600 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Frase de acción de la tarjeta del producto [sku].
String? _accion(WidgetTester tester, String sku) =>
    tester.widget<Text>(find.byKey(ValueKey('accion_$sku'))).data;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('RF-29: agrupa por cuándo actuar y muestra la acción de cada '
      'producto', (tester) async {
    _pantallaAlta(tester);
    await _abrirListado(tester, apiFalsa(riesgo: _riesgoDesordenado));

    // Secciones: Hoy (lechuga) antes que Esta semana (yogur); Sin stock al
    // final y plegada.
    expect(find.text('Hoy · 1'), findsOneWidget);
    expect(find.text('Esta semana · 1'), findsOneWidget);
    expect(find.text('Sin stock · 1'), findsOneWidget);
    expect(_y(tester, 'Hoy · 1'), lessThan(_y(tester, _lechuga)));
    expect(_y(tester, _lechuga), lessThan(_y(tester, 'Esta semana · 1')));
    expect(_y(tester, 'Esta semana · 1'), lessThan(_y(tester, _yogur)));
    expect(_y(tester, _yogur), lessThan(_y(tester, 'Sin stock · 1')));

    // Lechuga: la acción en grande, nivel en color y palabra, % secundario.
    expect(_accion(tester, '20080004'), 'Retirar 22 u. hoy');
    expect(find.text('Riesgo alto'), findsOneWidget);
    expect(find.text('· 100 % del stock'), findsOneWidget);

    // Yogur: retiro en 2 días (14-11) y 45 u. que no se venderían.
    expect(
      _accion(tester, '20999999'),
      '45 u. no se venderían antes del retiro (14-11)',
    );
    expect(find.text('Riesgo medio'), findsOneWidget);
    expect(find.text('· 38 % del stock'), findsOneWidget);

    // Plátano (sin stock) no se ve hasta desplegar la sección.
    expect(find.text(_platano), findsNothing);
    await tester.tap(find.byKey(const ValueKey('seccion_sinStock')));
    await tester.pumpAndSettle();
    expect(find.text(_platano), findsOneWidget);
    expect(_accion(tester, '20500001'), 'Sin stock');
    expect(find.text('Riesgo bajo'), findsOneWidget);

    // El porcentaje ya no es el dato principal ("100 % en riesgo").
    expect(find.textContaining('% en riesgo'), findsNothing);
  });

  testWidgets('RF-29: la fecha del cálculo y la leyenda están en el ícono de '
      'información', (tester) async {
    await _abrirListado(tester, apiFalsa());
    expect(find.text(PantallaListado.leyendaPorcentaje), findsNothing);

    await tester.tap(find.byKey(const ValueKey('boton_info_listado')));
    await tester.pumpAndSettle();
    final hora = formatearHora(
      DateTime.parse('2026-11-12T02:05:10.123456-03:00').toLocal(),
    );
    expect(
      find.text('Cálculo del 12-11-2026 · actualizado $hora'),
      findsOneWidget,
    );
    expect(find.text(PantallaListado.leyendaPorcentaje), findsOneWidget);
    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('dialogo_info_listado')), findsNothing);
  });

  testWidgets('RF-29: con más productos, cada sección en su orden y los de '
      'más unidades primero', (tester) async {
    Map<String, dynamic> producto(String sku, int? dhr, double ur) => {
      ...(jsonRiesgo['productos'] as List).first as Map<String, dynamic>,
      'sku': sku,
      'descripcion': 'Producto $sku',
      'dhr': dhr,
      'ur': ur,
      'stock': dhr == null ? 0.0 : 50.0,
      'ir': ur / 50,
    };
    _pantallaAlta(tester);
    await _abrirListado(
      tester,
      apiFalsa(
        riesgo: {
          ...jsonRiesgo,
          'productos': [
            producto('1', 8, 30),
            producto('2', 0, 5),
            producto('3', -1, 10),
            producto('4', 0, 12),
            producto('5', 1, 2),
          ],
        },
      ),
    );

    final secciones = [
      'seccion_atrasados',
      'seccion_hoy',
      'seccion_manana',
      'seccion_masAdelante',
    ];
    for (var i = 1; i < secciones.length; i++) {
      expect(
        tester.getTopLeft(find.byKey(ValueKey(secciones[i - 1]))).dy,
        lessThan(tester.getTopLeft(find.byKey(ValueKey(secciones[i]))).dy),
      );
    }
    expect(find.byKey(const ValueKey('seccion_semana')), findsNothing);
    // En "Hoy", 12 u. antes que 5 u.
    expect(_y(tester, 'Producto 4'), lessThan(_y(tester, 'Producto 2')));
    expect(_accion(tester, '3'), 'Retirar 10 u. hoy (debió ser el 11-11)');
    expect(_accion(tester, '5'), '2 u. no se venderían antes del retiro (13-11)');
  });

  testWidgets('las tarjetas caben en un teléfono angosto (360 px) y su '
      'texto es de al menos 14 sp', (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 740 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await _abrirListado(tester, apiFalsa());

    // Un desborde de diseño haría fallar la prueba con una excepción.
    expect(tester.takeException(), isNull);
    expect(find.text('Retirar 22 u. hoy'), findsOneWidget);

    final textos = tester.widgetList<RichText>(
      find.descendant(
        of: find.byKey(const ValueKey('producto_20080004')),
        matching: find.byType(RichText),
      ),
    );
    expect(textos, isNotEmpty);
    for (final t in textos) {
      expect(
        t.text.style?.fontSize,
        greaterThanOrEqualTo(14),
        reason: t.text.toPlainText(),
      );
    }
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

    // Con un filtro, la sección "Sin stock" se muestra abierta.
    await tester.tap(find.byKey(const ValueKey('chip_alto')));
    await tester.tap(find.byKey(const ValueKey('chip_medio')));
    await tester.tap(find.byKey(const ValueKey('chip_bajo')));
    await tester.pumpAndSettle();
    expect(find.text(_platano), findsOneWidget);
    expect(find.text(_lechuga), findsNothing);

    // Sin filtros vuelve a plegarse.
    await tester.tap(find.byKey(const ValueKey('chip_bajo')));
    await tester.pumpAndSettle();
    expect(find.text(_lechuga), findsOneWidget);
    expect(find.text(_platano), findsNothing);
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
    // Sin búsqueda, "Sin stock" vuelve a quedar plegada.
    expect(find.text('Sin stock · 1'), findsOneWidget);
    expect(find.text(_platano), findsNothing);
  });

  testWidgets('filtra por área', (tester) async {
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
    await tester.tap(find.text('Todas las áreas'));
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

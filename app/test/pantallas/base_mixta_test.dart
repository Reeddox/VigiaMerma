// Campos de la base mixta (paso 6c): estado del cálculo, días de historial y
// criterio de retiro con su origen. RF-20, RF-21 y RF-36.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vigiamerma/main.dart';
import 'package:vigiamerma/modelos/estado_calculo.dart';
import 'package:vigiamerma/modelos/listado_riesgo.dart';
import 'package:vigiamerma/modelos/producto.dart';
import 'package:vigiamerma/pantallas/pantalla_detalle.dart';
import 'package:vigiamerma/servicios/cliente_api.dart';
import 'package:vigiamerma/servicios/copia_local.dart';
import 'package:vigiamerma/utilidades/lenguaje.dart';

import '../apoyo.dart';
import '../respuestas_api.dart';

/// Detalle de un producto real con días propios de la tabla de retiro.
final Map<String, dynamic> _detalleTabla = {
  ...jsonDetalleControl,
  'dias_anticipacion': 10,
  'estado_calculo': 'completo',
  'dias_historial': 7,
  'ean': '0780000000017',
  'tipo_retiro': 'Lácteos: Yogurt, leche cultivada',
  'origen_dias': 'tabla',
  'origen': 'real',
};

/// Cálculo parcial: la VPD se calculó con 3 de los 7 días de la ventana.
final Map<String, dynamic> _detalleParcial = {
  ..._detalleTabla,
  'estado_calculo': 'parcial',
  'dias_historial': 3,
};

/// Sin historial: sin índice, con fecha de cálculo y stock.
final Map<String, dynamic> _detalleSinHistorial = {
  ..._detalleTabla,
  'estado_calculo': 'sin_historial',
  'dias_historial': 0,
  'vpd': null,
  'dc': null,
  'ur': null,
  'ir': null,
  'nivel': null,
  'lotes': <Object>[],
};

Future<void> _abrirDetalle(
  WidgetTester tester,
  Map<String, dynamic> detalle,
) async {
  tester.view.physicalSize = const Size(392 * 3, 800 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final api = ClienteApi(
    cliente: MockClient((_) async => respuestaJson(detalle)),
    urlBase: 'https://api.prueba',
  )..token = 'tkn';
  await tester.pumpWidget(
    MaterialApp(
      theme: temaApp(),
      home: PantallaDetalle(api: api, sku: detalle['sku'] as String),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _abrirComoSeCalcula(WidgetTester tester) async {
  final plegable = find.byKey(const ValueKey('como_se_calcula'));
  await tester.ensureVisible(plegable);
  await tester.tap(plegable);
  await tester.pumpAndSettle();
}

final _copia = CopiaLocalListado(reloj: () => ahoraPrueba);

Future<void> _abrirListado(
  WidgetTester tester,
  Future<http.Response> Function(http.Request) api,
) async {
  final sesion = sesionDePrueba(
    api,
    almacen: AlmacenSesionEnMemoria(sesionGuardada()),
    alCerrar: _copia.borrar,
  );
  await sesion.restaurar();
  await tester.pumpWidget(VigiaMermaApp(sesion: sesion, copia: _copia));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Modelos con los campos nuevos', () {
    test('RF-21: el listado lee el estado, los días de historial y el '
        'conteo sin historial', () {
      final listado = ListadoRiesgo.desdeJson({
        ...jsonRiesgo,
        'resumen': {'alto': 1, 'medio': 1, 'bajo': 1, 'sin_historial': 2},
        'productos': [
          {
            ...(jsonRiesgo['productos'] as List).first as Map<String, dynamic>,
            'estado_calculo': 'parcial',
            'dias_historial': 3,
          },
        ],
      });
      expect(listado.resumen.sinHistorial, 2);
      expect(listado.productos.single.estadoCalculo, EstadoCalculo.parcial);
      expect(listado.productos.single.esParcial, isTrue);
      expect(listado.productos.single.diasHistorial, 3);
      // La copia local guarda los campos nuevos y se vuelve a leer igual
      final copia = ListadoRiesgo.desdeJson(listado.aJson());
      expect(copia.resumen.sinHistorial, 2);
      expect(copia.productos.single.diasHistorial, 3);
    });

    test('con una API anterior (sin los campos nuevos) se asume completo', () {
      final listado = ListadoRiesgo.desdeJson(jsonRiesgo);
      expect(listado.resumen.sinHistorial, 0);
      final p = listado.productos.first;
      expect(p.estadoCalculo, EstadoCalculo.completo);
      expect(p.diasHistorial, isNull);
      final d = DetalleProducto.desdeJson(jsonDetalleControl);
      expect(d.estadoCalculo, isNull);
      expect(d.origenDias, isNull);
      expect(d.ean, isNull);
    });

    test('RF-20: el detalle lee el EAN, el criterio de retiro y su origen', () {
      final d = DetalleProducto.desdeJson(_detalleTabla);
      expect(d.ean, '0780000000017');
      expect(d.tipoRetiro, 'Lácteos: Yogurt, leche cultivada');
      expect(d.origenDias, OrigenDias.tabla);
      expect(d.origen, 'real');
      expect(DetalleProducto.desdeJson(_detalleSinHistorial).sinHistorial, isTrue);
    });
  });

  group('Textos', () {
    test('RF-20: criterio de retiro con su origen', () {
      expect(
        textoCriterioRetiro(
          tipoRetiro: 'Lácteos: Yogurt, leche cultivada',
          dias: 10,
          origen: OrigenDias.tabla,
          categoria: 'Lácteos',
        ),
        'Yogurt, leche cultivada: 10 días (tabla de retiro de Tottus)',
      );
      expect(
        textoCriterioRetiro(
          tipoRetiro: 'Panadería: Pan de molde variedades y especiales',
          dias: 2,
          origen: OrigenDias.respaldo,
          categoria: 'Panadería',
        ),
        'Pan de molde variedades y especiales: 2 días (respaldo del área)',
      );
      // Sin días propios: el calendario de su categoría
      expect(
        textoCriterioRetiro(
          tipoRetiro: null,
          dias: 1,
          origen: OrigenDias.area,
          categoria: 'Carnes',
        ),
        'Carnes: 1 día (respaldo del área)',
      );
      // Sin origen conocido (API anterior), sin paréntesis
      expect(
        textoCriterioRetiro(
          tipoRetiro: null,
          dias: 3,
          origen: null,
          categoria: 'Lácteos',
        ),
        'Lácteos: 3 días',
      );
    });

    test('RF-36: aviso de productos sin historial, en singular y plural', () {
      expect(textoAvisoSinHistorial(1), startsWith('1 producto sin historial'));
      expect(textoAvisoSinHistorial(4), startsWith('4 productos sin historial'));
      expect(textoHistorial(3), 'Historial de 3 días');
    });
  });

  group('Pantalla de detalle', () {
    testWidgets('RF-20: "¿Cómo se calcula?" muestra el criterio de retiro y '
        'su origen', (tester) async {
      await _abrirDetalle(tester, _detalleTabla);
      await _abrirComoSeCalcula(tester);
      expect(
        find.text(
          'Criterio de retiro: Yogurt, leche cultivada: 10 días '
          '(tabla de retiro de Tottus).',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('nota_historial')), findsNothing);
      expect(find.byKey(const ValueKey('etiqueta_sin_historial')), findsNothing);
    });

    testWidgets('RF-21: con cálculo parcial, la nota "Historial de 3 días"', (
      tester,
    ) async {
      await _abrirDetalle(tester, _detalleParcial);
      expect(find.byKey(const ValueKey('nota_historial')), findsOneWidget);
      expect(find.text('Historial de 3 días'), findsOneWidget);
      expect(find.byKey(const ValueKey('nivel_detalle')), findsOneWidget);
      await _abrirComoSeCalcula(tester);
      expect(
        find.textContaining('Promedio de los 3 días con historial'),
        findsOneWidget,
      );
    });

    testWidgets('RF-21, RF-36: sin historial, la etiqueta gris en vez del '
        'nivel', (tester) async {
      await _abrirDetalle(tester, _detalleSinHistorial);
      expect(find.byKey(const ValueKey('etiqueta_sin_historial')), findsOneWidget);
      expect(find.text('Sin historial'), findsOneWidget);
      expect(find.byKey(const ValueKey('nivel_detalle')), findsNothing);
      expect(find.text('Sin cálculo'), findsNothing);
      expect(
        find.text(
          'Este producto todavía no tiene días de venta suficientes para '
          'calcular su riesgo.',
        ),
        findsOneWidget,
      );
      await _abrirComoSeCalcula(tester);
      expect(
        find.textContaining('Sin historial: no hay días con inventario'),
        findsOneWidget,
      );
    });
  });

  group('Listado', () {
    testWidgets('RF-36: avisa cuántos productos sin historial no aparecen', (
      tester,
    ) async {
      await _abrirListado(
        tester,
        apiFalsa(
          riesgo: {
            ...jsonRiesgo,
            'resumen': {'alto': 1, 'medio': 1, 'bajo': 1, 'sin_historial': 2},
          },
        ),
      );
      expect(find.byKey(const ValueKey('aviso_sin_historial')), findsOneWidget);
      expect(find.text(textoAvisoSinHistorial(2)), findsOneWidget);
    });

    testWidgets('sin productos sin historial no hay aviso', (tester) async {
      await _abrirListado(tester, apiFalsa());
      expect(find.byKey(const ValueKey('aviso_sin_historial')), findsNothing);
    });
  });
}

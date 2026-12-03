import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vigiamerma/main.dart';
import 'package:vigiamerma/modelos/nivel_riesgo.dart';
import 'package:vigiamerma/pantallas/pantalla_detalle.dart';
import 'package:vigiamerma/pantallas/pantalla_historial.dart';
import 'package:vigiamerma/servicios/cliente_api.dart';
import 'package:vigiamerma/servicios/copia_local.dart';

import '../apoyo.dart';
import '../respuestas_api.dart';

/// Cliente con un MockClient que responde con [responder].
ClienteApi _api(
  Future<http.Response> Function(http.Request) responder, {
  List<http.Request>? solicitudes,
}) => ClienteApi(
  cliente: MockClient((s) {
    solicitudes?.add(s);
    return responder(s);
  }),
  urlBase: 'https://api.prueba',
)..token = 'tkn';

/// Muestra el detalle de [sku] con la API simulada.
Future<void> _abrirDetalle(
  WidgetTester tester,
  Future<http.Response> Function(http.Request) responder, {
  String sku = '20999998',
  double ancho = 392,
  bool puedeEnviarAlertas = false,
  VoidCallback? alEnviarAlerta,
  List<http.Request>? solicitudes,
}) async {
  // Un teléfono típico (en puntos lógicos), para probar el diseño real.
  tester.view.physicalSize = Size(ancho * 3, 800 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: PantallaDetalle(
        api: _api(responder, solicitudes: solicitudes),
        sku: sku,
        puedeEnviarAlertas: puedeEnviarAlertas,
        alEnviarAlerta: alEnviarAlerta,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Toca el botón "Enviar alerta al área" (está al final del detalle).
Future<void> _tocarEnviarAlerta(WidgetTester tester) async {
  final boton = find.byKey(const ValueKey('boton_enviar_alerta'));
  await tester.ensureVisible(boton);
  await tester.tap(boton);
  await tester.pumpAndSettle();
}

/// Texto dentro de la tarjeta del indicador [clave].
Finder _enIndicador(String clave, String texto) => find.descendant(
  of: find.byKey(ValueKey('indicador_$clave')),
  matching: find.text(texto),
);

void main() {
  group('Parseo del detalle con MockClient', () {
    test(
      'RF-03, RF-04, RF-27, RF-34: lee todos los campos del 20999998',
      () async {
        final solicitudes = <http.Request>[];
        final api = _api(
          (_) async => respuestaJson(jsonDetalleFefo),
          solicitudes: solicitudes,
        );

        final d = await api.obtenerProducto('20999998');

        final s = solicitudes.single;
        expect(s.method, 'GET');
        expect(s.url.path, '/productos/20999998');
        expect(s.headers['Authorization'], 'Bearer tkn');

        // Producto e indicadores.
        expect(d.descripcion, 'Yogur control FEFO (caso de prueba)');
        expect(d.categoria, 'Lácteos'); // con tilde: decodificado en UTF-8
        expect(d.unidadMedida, 'UN');
        expect(d.fechaCalculo, DateTime(2026, 11, 12));
        expect(d.stock, 90);
        expect(d.fechaVencimiento, DateTime(2026, 11, 16));
        expect(d.diasHastaVencimiento, 4);
        expect(d.diasAnticipacion, 3);
        expect(d.fechaRetiro, DateTime(2026, 11, 13));
        expect(d.dhr, 1);
        expect(d.vpd, 20);
        expect(d.diasVpd, 7);
        expect(d.dc, 4.5);
        expect(d.ur, 10);
        expect(d.ir, 0.1111);
        expect(d.nivel, NivelRiesgo.bajo);
        expect(d.umbralMedio, 0.25);
        expect(d.umbralAlto, 0.5);
        expect(d.merma30Dias, 0);
        expect(d.merma30DiasCosto, 0);

        // Lotes, en el orden FEFO en que vienen.
        expect(d.lotes.map((l) => l.lote), ['LC-A', 'LC-B']);
        final a = d.lotes[0];
        expect(a.fechaVencimiento, DateTime(2026, 11, 16));
        expect(a.fechaRetiro, DateTime(2026, 11, 13));
        expect(a.dhr, 1);
        expect(a.stock, 30);
        expect(a.unidadesVendibles, 20);
        expect(a.ur, 10);
        final b = d.lotes[1];
        expect(b.fechaVencimiento, DateTime(2026, 11, 19));
        expect(b.dhr, 4);
        expect(b.stock, 60);
        expect(b.unidadesVendibles, 60);
        expect(b.ur, 0);
      },
    );
  });

  group('Pantalla de detalle', () {
    testWidgets('RF-34: LC-A con 10 a retirar (resaltado) y LC-B con 0', (
      tester,
    ) async {
      await _abrirDetalle(tester, (_) async => respuestaJson(jsonDetalleFefo));

      final celdaA = tester.widget<CeldaARetirar>(
        find.byKey(const ValueKey('a_retirar_LC-A')),
      );
      final celdaB = tester.widget<CeldaARetirar>(
        find.byKey(const ValueKey('a_retirar_LC-B')),
      );
      expect(celdaA.texto, '10');
      expect(celdaA.resaltada, isTrue);
      expect(celdaB.texto, '0');
      expect(celdaB.resaltada, isFalse);

      // El resaltado se ve: fondo de color solo en LC-A.
      BoxDecoration? fondo(String lote) =>
          tester
                  .widget<Container>(
                    find.descendant(
                      of: find.byKey(ValueKey('a_retirar_$lote')),
                      matching: find.byType(Container),
                    ),
                  )
                  .decoration
              as BoxDecoration?;
      expect(fondo('LC-A')?.color, isNotNull);
      expect(fondo('LC-B'), isNull);

      // Resto de las columnas de cada lote.
      final tabla = find.byKey(const ValueKey('tabla_lotes'));
      for (final texto in [
        'LC-A', '16-11-2026', '13-11-2026', '30', '20', //
        'LC-B', '19-11-2026', '60',
      ]) {
        expect(
          find.descendant(of: tabla, matching: find.text(texto)),
          findsWidgets,
          reason: texto,
        );
      }
    });

    testWidgets(
      'RF-03, RF-04, RF-27: nivel, IR, frase de riesgo, indicadores y merma',
      (tester) async {
        await _abrirDetalle(
          tester,
          (_) async => respuestaJson(jsonDetalleFefo),
        );

        expect(find.text('Yogur control FEFO (caso de prueba)'), findsWidgets);
        expect(find.text('11 %'), findsOneWidget);
        expect(find.text('Bajo'), findsOneWidget);
        expect(
          find.text(
            'Si no se actúa, 10 de 90 unidades llegarán a la fecha de '
            'retiro sin venderse',
          ),
          findsOneWidget,
        );

        expect(_enIndicador('stock', '90 u.'), findsOneWidget);
        expect(_enIndicador('vencimiento', '16-11-2026'), findsOneWidget);
        expect(_enIndicador('vida_util', '4 días'), findsOneWidget);
        expect(_enIndicador('retiro', '13-11-2026'), findsOneWidget);
        expect(_enIndicador('vpd', '20 u. / día'), findsOneWidget);
        expect(_enIndicador('dhr', '1 día'), findsOneWidget);
        expect(_enIndicador('dc', '4,5 días'), findsOneWidget);
        expect(_enIndicador('ur', '10 u.'), findsOneWidget);
        // Cada tarjeta trae su explicación.
        expect(
          _enIndicador('vpd', 'Venta promedio diaria de los últimos 7 días.'),
          findsOneWidget,
        );
        expect(
          _enIndicador('retiro', 'Se retira 3 días antes de vencer.'),
          findsOneWidget,
        );

        final merma = find.byKey(const ValueKey('merma_30_dias'));
        expect(
          find.descendant(of: merma, matching: find.text('0 u.')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: merma, matching: find.text(r'$0')),
          findsOneWidget,
        );
        expect(find.text('Ver historial'), findsOneWidget);
      },
    );

    testWidgets('RF-03, RF-27: el 20999999 muestra UR 45, IR 38 % y medio', (
      tester,
    ) async {
      await _abrirDetalle(
        tester,
        (_) async => respuestaJson(jsonDetalleControl),
        sku: '20999999',
      );

      expect(find.text('38 %'), findsOneWidget);
      expect(find.text('Medio'), findsOneWidget);
      expect(_enIndicador('ur', '45 u.'), findsOneWidget);
      expect(
        find.text(
          'Si no se actúa, 45 de 120 unidades llegarán a la fecha de '
          'retiro sin venderse',
        ),
        findsOneWidget,
      );
      final merma = find.byKey(const ValueKey('merma_30_dias'));
      expect(
        find.descendant(of: merma, matching: find.text(r'$3.000')),
        findsOneWidget,
      );
    });

    testWidgets('sin unidades en riesgo: frase de que alcanza a venderse', (
      tester,
    ) async {
      final sinRiesgo = {
        ...jsonDetalleFefo,
        'ur': 0,
        'ir': 0.0,
        'lotes': [(jsonDetalleFefo['lotes'] as List)[1]],
      };
      await _abrirDetalle(tester, (_) async => respuestaJson(sinRiesgo));

      expect(
        find.text(
          'Con la venta actual, el stock alcanza a venderse antes del retiro',
        ),
        findsOneWidget,
      );
    });

    testWidgets('RF-03: muestra "—" en los campos que vienen en null', (
      tester,
    ) async {
      await _abrirDetalle(
        tester,
        (_) async => respuestaJson(jsonDetalleSinCalculo),
        sku: '20000001',
      );

      for (final clave in [
        'stock',
        'vencimiento',
        'vida_util',
        'retiro',
        'vpd',
        'dhr',
        'dc',
        'ur',
      ]) {
        expect(_enIndicador(clave, sinDato), findsOneWidget, reason: clave);
      }
      expect(find.byKey(const ValueKey('ir_detalle')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('ir_detalle'))).data,
        sinDato,
      );
      expect(find.text('Sin cálculo'), findsOneWidget);
      expect(
        find.text('Este producto todavía no tiene cálculo de riesgo.'),
        findsOneWidget,
      );
      expect(find.text('No hay lotes con stock.'), findsOneWidget);
    });

    testWidgets('cabe en un teléfono angosto (360 px)', (tester) async {
      await _abrirDetalle(
        tester,
        (_) async => respuestaJson(jsonDetalleFefo),
        ancho: 360,
      );
      // Un desborde haría fallar la prueba con una excepción de diseño.
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('tabla_lotes')), findsOneWidget);
    });

    testWidgets('404: mensaje claro y sin botón de reintentar', (tester) async {
      await _abrirDetalle(
        tester,
        (_) async => respuestaJson({'detail': 'Producto no encontrado'}, 404),
        sku: '123',
      );

      expect(
        find.text(
          'No se encontró el producto con SKU 123. '
          'Puede que ya no esté en el catálogo de la sucursal.',
        ),
        findsOneWidget,
      );
      expect(find.text('Reintentar'), findsNothing);
      expect(find.byKey(const ValueKey('tabla_lotes')), findsNothing);
    });

    testWidgets('sin conexión: avisa y permite reintentar', (tester) async {
      var intentos = 0;
      await _abrirDetalle(tester, (_) async {
        intentos++;
        if (intentos == 1) throw http.ClientException('sin red');
        return respuestaJson(jsonDetalleFefo);
      });

      expect(find.textContaining('No hay conexión'), findsOneWidget);
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(intentos, 2);
      expect(find.byKey(const ValueKey('tabla_lotes')), findsOneWidget);
    });
  });

  group('Navegación', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets(
      'RF-03, RF-05: tocar una fila abre el detalle y de ahí el historial',
      (tester) async {
        final sesion = sesionDePrueba(
          apiFalsa(),
          almacen: AlmacenSesionEnMemoria(sesionGuardada()),
        );
        await sesion.restaurar();
        final copia = CopiaLocalListado(reloj: () => ahoraPrueba);
        await tester.pumpWidget(VigiaMermaApp(sesion: sesion, copia: copia));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Yogur control (caso de prueba)'));
        await tester.pumpAndSettle();

        expect(find.byType(PantallaDetalle), findsOneWidget);
        expect(_enIndicador('ur', '45 u.'), findsOneWidget);

        await tester.ensureVisible(
          find.byKey(const ValueKey('boton_historial')),
        );
        await tester.tap(find.byKey(const ValueKey('boton_historial')));
        await tester.pumpAndSettle();

        expect(find.byType(PantallaHistorial), findsOneWidget);
        expect(find.text('Historial'), findsOneWidget);
      },
    );
  });

  group('Enviar alerta al área (RF-39)', () {
    testWidgets('RF-39: el personal de sala no ve el botón', (tester) async {
      await _abrirDetalle(tester, apiFalsa());
      expect(find.byKey(const ValueKey('boton_enviar_alerta')), findsNothing);
    });

    testWidgets(
      'RF-39: la jefatura envía la instrucción con lote y comentario',
      (tester) async {
        final solicitudes = <http.Request>[];
        var avisos = 0;
        await _abrirDetalle(
          tester,
          apiFalsa(),
          puedeEnviarAlertas: true,
          alEnviarAlerta: () => avisos++,
          solicitudes: solicitudes,
        );
        await _tocarEnviarAlerta(tester);
        expect(
          find.byKey(const ValueKey('formulario_enviar_alerta')),
          findsOneWidget,
        );

        // El lote se elige de los lotes del producto.
        expect(find.text('LC-A · vence 16-11-2026'), findsOneWidget);
        expect(find.text('LC-B · vence 19-11-2026'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('instruccion_rebajar')));
        await tester.tap(find.byKey(const ValueKey('lote_LC-A')));
        await tester.enterText(
          find.byKey(const ValueKey('campo_comentario_alerta')),
          'Rebajar al 30 %',
        );
        await tester.tap(find.byKey(const ValueKey('confirmar_enviar_alerta')));
        await tester.pumpAndSettle();

        final post = solicitudes.singleWhere((s) => s.method == 'POST');
        expect(post.url.path, '/alertas');
        expect(post.headers['Authorization'], 'Bearer tkn');
        expect(jsonDecode(post.body), {
          'sku': '20999998',
          'instruccion': 'rebajar',
          'comentario': 'Rebajar al 30 %',
          'lote': 'LC-A',
        });
        expect(
          find.byKey(const ValueKey('formulario_enviar_alerta')),
          findsNothing,
        );
        expect(find.text('Alerta enviada al área Lácteos'), findsOneWidget);
        expect(avisos, 1);
      },
    );

    testWidgets('RF-39: la instrucción es obligatoria; el lote no', (
      tester,
    ) async {
      final solicitudes = <http.Request>[];
      await _abrirDetalle(
        tester,
        apiFalsa(),
        puedeEnviarAlertas: true,
        solicitudes: solicitudes,
      );
      await _tocarEnviarAlerta(tester);

      await tester.tap(find.byKey(const ValueKey('confirmar_enviar_alerta')));
      await tester.pumpAndSettle();
      expect(find.text('Elige una instrucción'), findsOneWidget);
      expect(solicitudes.where((s) => s.method == 'POST'), isEmpty);

      await tester.tap(find.byKey(const ValueKey('instruccion_revisar')));
      await tester.tap(find.byKey(const ValueKey('confirmar_enviar_alerta')));
      await tester.pumpAndSettle();
      final post = solicitudes.singleWhere((s) => s.method == 'POST');
      expect(jsonDecode(post.body), {
        'sku': '20999998',
        'instruccion': 'revisar',
      });
    });

    testWidgets('RF-39: si la API rechaza el envío, el formulario sigue abierto '
        'con el mensaje', (tester) async {
      var avisos = 0;
      final base = apiFalsa();
      await _abrirDetalle(tester, (s) async {
        if (s.method == 'POST') {
          return respuestaJson({
            'detail': 'No existe el lote LC-A para este producto',
          }, 422);
        }
        return base(s);
      }, puedeEnviarAlertas: true, alEnviarAlerta: () => avisos++);
      await _tocarEnviarAlerta(tester);

      await tester.tap(find.byKey(const ValueKey('instruccion_retirar')));
      await tester.tap(find.byKey(const ValueKey('lote_LC-A')));
      await tester.tap(find.byKey(const ValueKey('confirmar_enviar_alerta')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('formulario_enviar_alerta')),
        findsOneWidget,
      );
      expect(
        find.text('No existe el lote LC-A para este producto'),
        findsOneWidget,
      );
      expect(avisos, 0);
    });
  });
}

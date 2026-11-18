import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vigiamerma/pantallas/pantalla_historial.dart';
import 'package:vigiamerma/servicios/cliente_api.dart';
import 'package:vigiamerma/widgets/grafico_historial.dart';

import '../respuestas_api.dart';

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

Future<void> _abrirHistorial(
  WidgetTester tester,
  Future<http.Response> Function(http.Request) responder, {
  double ancho = 392,
}) async {
  tester.view.physicalSize = Size(ancho * 3, 800 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: PantallaHistorial(
        api: _api(responder),
        sku: '20999998',
        descripcion: 'Yogur control FEFO (caso de prueba)',
        unidadMedida: 'UN',
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Texto dentro de la fila del día [fecha].
Finder _enDia(String fecha, String texto) => find.descendant(
  of: find.byKey(ValueKey('dia_$fecha')),
  matching: find.text(texto),
);

void main() {
  test(
    'RF-05: parseo del historial con MockClient (últimos 30 días)',
    () async {
      final solicitudes = <http.Request>[];
      final api = _api(
        (_) async => respuestaJson(jsonHistorial),
        solicitudes: solicitudes,
      );

      final h = await api.obtenerHistorial('20999998');

      final s = solicitudes.single;
      expect(s.url.path, '/productos/20999998/historial');
      // Sin fechas: la API usa los últimos 30 días por defecto.
      expect(s.url.queryParameters, isEmpty);
      expect(s.headers['Authorization'], 'Bearer tkn');

      expect(h.sku, '20999998');
      expect(h.desde, DateTime(2026, 10, 13));
      expect(h.hasta, DateTime(2026, 11, 11));
      expect(h.dias.map((d) => d.fecha), [
        DateTime(2026, 10, 13),
        DateTime(2026, 10, 14),
      ]);
      expect(h.dias[0].stock, 90);
      expect(h.dias[0].ventas, 20);
      expect(h.dias[0].merma, 0);
      expect(h.dias[1].stock, isNull);
      expect(h.dias[1].ventas, 0); // venía como entero
      expect(h.dias[1].merma, 2.5);
    },
  );

  testWidgets('RF-05: muestra el gráfico, los totales y la lista de días', (
    tester,
  ) async {
    await _abrirHistorial(tester, (_) async => respuestaJson(jsonHistorial));

    // El gráfico se dibuja con CustomPaint y el pintor propio.
    final grafico = tester.widget<CustomPaint>(
      find.byKey(const ValueKey('grafico_historial')),
    );
    final pintor = grafico.painter! as PintorHistorial;
    expect(pintor.dias.length, 2);

    expect(find.text('Ventas 20 u. · Merma 3 u.'), findsOneWidget);
    expect(
      find.text('SKU 20999998 · del 13-10-2026 al 11-11-2026'),
      findsOneWidget,
    );

    expect(_enDia('13-10-2026', '90 u.'), findsOneWidget);
    expect(_enDia('13-10-2026', '20 u.'), findsOneWidget);
    expect(_enDia('13-10-2026', '0 u.'), findsOneWidget);
    expect(_enDia('14-10-2026', '—'), findsOneWidget); // stock en null
    expect(_enDia('14-10-2026', '3 u.'), findsOneWidget);

    // El más reciente primero.
    final y14 = tester.getTopLeft(find.byKey(const ValueKey('dia_14-10-2026')));
    final y13 = tester.getTopLeft(find.byKey(const ValueKey('dia_13-10-2026')));
    expect(y14.dy, lessThan(y13.dy));
  });

  testWidgets('RF-05: tocar un día del gráfico muestra sus valores', (
    tester,
  ) async {
    await _abrirHistorial(tester, (_) async => respuestaJson(jsonHistorial));

    final area = find.byKey(const ValueKey('grafico_historial'));
    final esquina = tester.getTopLeft(area);
    final tamano = tester.getSize(area);
    final barras = PintorHistorial.areaDeBarras(tamano);

    // Un punto dentro de la mitad izquierda: el primer día.
    await tester.tapAt(
      esquina + Offset(barras.left + barras.width * 0.25, barras.center.dy),
    );
    await tester.pump();
    expect(find.text('13-10-2026 · Ventas 20 u. · Merma 0 u.'), findsOneWidget);

    // Mitad derecha: el segundo día.
    await tester.tapAt(
      esquina + Offset(barras.left + barras.width * 0.75, barras.center.dy),
    );
    await tester.pump();
    expect(find.text('14-10-2026 · Ventas 0 u. · Merma 3 u.'), findsOneWidget);
  });

  testWidgets('RF-05: sin días, avisa que no hay movimientos', (tester) async {
    await _abrirHistorial(
      tester,
      (_) async => respuestaJson({...jsonHistorial, 'dias': []}),
    );

    expect(find.text('No hay movimientos en este período.'), findsOneWidget);
    expect(find.byType(GraficoHistorial), findsNothing);
  });

  testWidgets('cabe en un teléfono angosto (360 px)', (tester) async {
    await _abrirHistorial(
      tester,
      (_) async => respuestaJson(jsonHistorial),
      ancho: 360,
    );
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('grafico_historial')), findsOneWidget);
  });

  testWidgets('sin conexión: avisa y permite reintentar', (tester) async {
    await _abrirHistorial(
      tester,
      (_) async => throw http.ClientException('sin red'),
    );

    expect(find.textContaining('No hay conexión'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
  });
}

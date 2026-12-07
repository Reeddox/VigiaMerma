// Notificaciones push en la pantalla principal (RF-40): aviso con la app
// abierta, abrir la pestaña Alertas al tocarla y permiso de notificaciones.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vigiamerma/main.dart';
import 'package:vigiamerma/pantallas/pantalla_detalle.dart';
import 'package:vigiamerma/servicios/copia_local.dart';
import 'package:vigiamerma/servicios/notificaciones.dart';

import '../apoyo.dart';
import '../respuestas_api.dart';

final _copia = CopiaLocalListado(reloj: () => ahoraPrueba);

const _instruccion = AvisoPush(
  titulo: 'Nueva instrucción: Retirar',
  cuerpo: 'Yogur control · Lácteos',
  datos: {'pestana': 'alertas', 'tipo': 'instruccion'},
);

/// Abre la app con la sesión del operativo de Carnes (o de [usuario]).
Future<void> _abrirApp(
  WidgetTester tester,
  NotificacionesFalsas n, {
  Future<http.Response> Function(http.Request)? api,
  Map<String, dynamic> usuario = jsonUsuarioCarnes,
}) async {
  tester.view.physicalSize = const Size(392 * 3, 800 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final sesion = sesionDePrueba(
    api ?? apiFalsa(usuario: usuario),
    almacen: AlmacenSesionEnMemoria(sesionGuardada(usuario: usuario)),
    alCerrar: _copia.borrar,
    notificaciones: n,
  );
  await sesion.restaurar();
  await tester.pumpWidget(VigiaMermaApp(sesion: sesion, copia: _copia));
  await tester.pumpAndSettle();
}

int _pestana(WidgetTester tester) => tester
    .widget<NavigationBar>(find.byKey(const ValueKey('barra_inferior')))
    .selectedIndex;

Finder _contador(String texto) => find.descendant(
  of: find.byKey(const ValueKey('contador_alertas')).first,
  matching: find.text(texto),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'RF-40: con la app abierta muestra un aviso, recarga las alertas y "Ver" abre Alertas',
    (tester) async {
      var alertas = [jsonAlerta];
      final solicitudes = <String>[];
      final n = NotificacionesFalsas();
      await _abrirApp(
        tester,
        n,
        api: (s) {
          solicitudes.add('${s.method} ${s.url.path}');
          return apiFalsa(alertas: alertas, usuario: jsonUsuarioCarnes)(s);
        },
      );
      expect(_pestana(tester), 0);
      expect(_contador('1'), findsOneWidget);

      // Llega una instrucción nueva de la jefatura.
      alertas = [jsonAlerta, jsonAlertaJefatura];
      final cargasAntes = solicitudes.where((s) => s == 'GET /alertas').length;
      n.recibir(_instruccion);
      await tester.pumpAndSettle();

      final aviso = find.byKey(const ValueKey('aviso_push'));
      expect(aviso, findsOneWidget);
      expect(
        find.descendant(
          of: aviso,
          matching: find.text(
            'Nueva instrucción: Retirar\nYogur control · Lácteos',
          ),
        ),
        findsOneWidget,
      );
      expect(
        solicitudes.where((s) => s == 'GET /alertas').length,
        cargasAntes + 1,
      );
      expect(_contador('2'), findsOneWidget);
      expect(_pestana(tester), 0, reason: 'el aviso no cambia de pestaña');

      await tester.tap(find.text('Ver'));
      await tester.pumpAndSettle();
      expect(_pestana(tester), 1);
    },
  );

  testWidgets(
    'RF-40: tocar la notificación abre Alertas aunque haya un detalle encima',
    (tester) async {
      final n = NotificacionesFalsas();
      await _abrirApp(tester, n);
      await tester.tap(find.text('Yogur control (caso de prueba)').first);
      await tester.pumpAndSettle();
      expect(find.byType(PantallaDetalle), findsOneWidget);

      n.tocar(_instruccion);
      await tester.pumpAndSettle();
      expect(find.byType(PantallaDetalle), findsNothing);
      expect(_pestana(tester), 1);
    },
  );

  testWidgets('RF-40: si la app se abrió tocando una notificación, parte en Alertas', (
    tester,
  ) async {
    final n = NotificacionesFalsas(aperturaInicial: _instruccion);
    await _abrirApp(tester, n);
    expect(_pestana(tester), 1);
  });

  testWidgets('RF-40: pide el permiso al operativo, no a la jefatura', (tester) async {
    final operativo = NotificacionesFalsas();
    await _abrirApp(tester, operativo);
    expect(operativo.permisosPedidos, 1);

    final jefatura = NotificacionesFalsas();
    await _abrirApp(tester, jefatura, usuario: jsonUsuarioJefa);
    expect(jefatura.permisosPedidos, 0);
  });
}

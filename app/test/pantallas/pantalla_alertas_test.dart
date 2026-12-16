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
  double alto = 800,
}) async {
  tester.view.physicalSize = Size(392 * 3, alto * 3);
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
  double alto = 800,
}) async {
  final sesion = await _abrirApp(
    tester,
    api,
    solicitudes: solicitudes,
    almacen: almacen,
    alto: alto,
  );
  await _irA(tester, 'Alertas');
  return sesion;
}

/// Sesión guardada del operativo de Carnes.
AlmacenSesionEnMemoria _comoCarnes() =>
    AlmacenSesionEnMemoria(sesionGuardada(usuario: jsonUsuarioCarnes));

/// Texto de la etiqueta de estado de la alerta [id].
String? _estadoDe(WidgetTester tester, int id) => tester
    .widget<Text>(
      find.descendant(
        of: find.byKey(ValueKey('estado_alerta_$id')),
        matching: find.byType(Text),
      ),
    )
    .data;

/// Texto del widget con la clave [clave].
String? _texto(WidgetTester tester, String clave) =>
    tester.widget<Text>(find.byKey(ValueKey(clave))).data;

int _pedidos(List<http.Request> solicitudes, String metodo, String ruta) =>
    solicitudes.where((s) => s.method == metodo && s.url.path == ruta).length;

/// `true` si la acción [accion] viene marcada en el formulario.
bool _marcada(WidgetTester tester, String accion) =>
    tester.widget<ChoiceChip>(find.byKey(ValueKey('accion_$accion'))).selected;

/// Texto del campo de unidades del formulario.
String _unidades(WidgetTester tester) => tester
    .widget<TextField>(find.byKey(const ValueKey('campo_unidades')))
    .controller!
    .text;

/// Toca *Listo* en la alerta [id] y espera el formulario.
Future<void> _abrirListo(WidgetTester tester, int id) async {
  final boton = find.byKey(ValueKey('listo_$id'));
  await tester.ensureVisible(boton);
  await tester.tap(boton);
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('formulario_atencion')), findsOneWidget);
}

/// Toca *Listo* en la alerta [id], cambia lo indicado y confirma.
Future<void> _listo(
  WidgetTester tester,
  int id, {
  String? accion,
  String? unidades,
  String? comentario,
}) async {
  await _abrirListo(tester, id);
  if (accion != null) {
    await tester.tap(find.byKey(ValueKey('accion_$accion')));
    await tester.pumpAndSettle();
  }
  if (unidades != null) {
    await tester.enterText(find.byKey(const ValueKey('campo_unidades')), unidades);
  }
  if (comentario != null) {
    await tester.enterText(
      find.byKey(const ValueKey('campo_comentario_atencion')),
      comentario,
    );
  }
  await tester.tap(find.byKey(const ValueKey('confirmar_atencion')));
  await tester.pumpAndSettle();
}

/// Día, mes y hora local de un instante de la API, como los muestra la app:
/// `12-11 08:30`.
String _cuando(String iso) {
  final local = DateTime.parse(iso).toLocal();
  return '${formatearDiaMes(local)} ${formatearHora(local)}';
}

/// Número de la barra inferior, o `null` si no se muestra.
String? _numeroBarra(WidgetTester tester) {
  final badge = tester.widgetList<Badge>(
    find.descendant(
      of: find.byKey(const ValueKey('barra_inferior')),
      matching: find.byType(Badge),
    ),
  );
  final b = badge.single;
  return b.isLabelVisible ? (b.label as Text).data : null;
}

/// Plátano (por kilo) con la alerta todavía pendiente.
final Map<String, dynamic> _platanoPendiente = {
  ...jsonAlertaAtendida,
  'estado': 'pendiente',
  'atendida_por': null,
  'accion': null,
  'unidades_accion': null,
  'comentario_atencion': null,
};

/// Alerta automática del yogur control (en el listado: retiro en 2 días,
/// 45 u. en riesgo).
final Map<String, dynamic> _yogurAutomatica = {
  ...jsonAlerta,
  'alerta_id': 12,
  'sku': '20999999',
  'descripcion': 'Yogur control (caso de prueba)',
  'categoria': 'Lácteos',
  'area': 'lacteos',
  'indice_riesgo': 0.375,
  'unidades_riesgo': 45.0,
};

/// Instrucción de rebajar el lote LC-A del 20999998, que no está en el
/// listado: las unidades salen del lote (10 u.) o de la alerta (18 u.).
final Map<String, dynamic> _rebajarLote = {
  ...jsonAlertaRevisada,
  'alerta_id': 13,
  'estado': 'pendiente',
  'atendida_por': null,
  'origen': 'jefatura',
  'instruccion': 'rebajar',
  'lote': 'LC-A',
  'enviada_por': 'Jefa de Departamento',
  'enviada_en': '2026-11-12T09:00:00-03:00',
};

/// Listado vacío, como el que recibe un operativo sin áreas (RF-38).
const Map<String, dynamic> _riesgoVacio = {
  'fecha_calculo': '2026-11-12',
  'actualizado_en': '2026-11-12T02:05:10.123456-03:00',
  'total': 0,
  'resumen': {'alto': 0, 'medio': 0, 'bajo': 0},
  'productos': [],
};

/// Abre el menú de usuario de la barra superior.
Future<void> _abrirMenu(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Menú de usuario').hitTestable());
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Lista de tareas', () {
    testWidgets('RF-36: cada alerta dice qué hacer en una frase, con los datos '
        'actuales del listado', (tester) async {
      await _abrirAlertas(tester, apiFalsa());

      expect(find.text('Por hacer · 2'), findsOneWidget);

      // Lechuga: en el listado, retiro hoy y 22 u. en riesgo.
      expect(_texto(tester, 'que_hacer_7'), 'Retirar 22 u. hoy');
      expect(
        _texto(tester, 'area_alerta_7'),
        'Lechuga costina · Frutas y verduras',
      );
      expect(find.text('Riesgo alto'), findsOneWidget);
      expect(find.text('· 22 u. en riesgo'), findsOneWidget);
      expect(find.text('· retiro 12-11'), findsOneWidget);
      expect(_estadoDe(tester, 7), 'Pendiente');

      // El 20999998 no está en el listado: datos de la alerta, sin fecha.
      expect(_texto(tester, 'que_hacer_8'), '18 u. no alcanzarían a venderse');
      expect(find.text('18 u. en riesgo'), findsOneWidget);
      expect(_estadoDe(tester, 8), 'Vista');
      expect(
        _texto(tester, 'detalle_estado_8'),
        'Vista por Sebastián Ojeda, ${_cuando('2026-11-12T08:30:00-03:00')}',
      );

      // Un solo botón principal, grande; ya no hay "Revisada".
      expect(find.byKey(const ValueKey('revisada_7')), findsNothing);
      for (final id in [7, 8]) {
        expect(
          tester.getSize(find.byKey(ValueKey('listo_$id'))).height,
          greaterThanOrEqualTo(48),
        );
      }
    });

    testWidgets('RF-36, RF-39: primero las de la jefatura (la más reciente '
        'arriba) y después las automáticas por días para el retiro', (
      tester,
    ) async {
      final jefaturaReciente = {
        ...jsonAlertaJefatura,
        'alerta_id': 11,
        'enviada_en': '2026-11-12T09:30:00-03:00',
      };
      await _abrirAlertas(
        tester,
        apiFalsa(
          alertas: [
            _yogurAutomatica, // automática, retiro en 2 días
            jsonAlertaJefatura, // jefatura, 08:15
            jsonAlerta, // automática, retiro hoy
            jefaturaReciente, // jefatura, 09:30
          ],
        ),
        alto: 2000,
      );

      final orden = [11, 9, 7, 12];
      for (var i = 1; i < orden.length; i++) {
        expect(
          tester.getTopLeft(find.byKey(ValueKey('alerta_${orden[i - 1]}'))).dy,
          lessThan(
            tester.getTopLeft(find.byKey(ValueKey('alerta_${orden[i]}'))).dy,
          ),
          reason: '${orden[i - 1]} antes que ${orden[i]}',
        );
      }
    });

    testWidgets('RF-39: la instrucción de la jefatura va primero, con su '
        'comentario y quién la envió', (tester) async {
      await _abrirAlertas(
        tester,
        apiFalsa(alertas: const [jsonAlerta, jsonAlertaJefatura]),
      );

      expect(_texto(tester, 'que_hacer_9'), 'Retirar el lote LC-1');
      expect(
        _texto(tester, 'area_alerta_9'),
        'Yogur control (caso de prueba) · Lácteos',
      );
      final instruccion = find.byKey(const ValueKey('instruccion_9'));
      Finder dentro(String texto) =>
          find.descendant(of: instruccion, matching: find.text(texto));
      expect(dentro('“Retirar antes de abrir”'), findsOneWidget);
      expect(
        dentro(
          'Enviada por Jefa de Departamento, '
          '${_cuando('2026-11-12T08:15:00-03:00')}',
        ),
        findsOneWidget,
      );
      // Datos actuales del listado: riesgo medio y retiro el 14-11.
      expect(find.text('Riesgo medio'), findsOneWidget);
      expect(find.text('· retiro 14-11'), findsOneWidget);
      // Las automáticas no tienen recuadro de instrucción.
      expect(find.byKey(const ValueKey('instruccion_7')), findsNothing);
    });

    testWidgets('RF-39: las hechas van abajo, plegadas, en gris con lo que '
        'se hizo', (tester) async {
      await _abrirAlertas(
        tester,
        apiFalsa(alertas: const [jsonAlerta, jsonAlertaAtendida]),
      );

      expect(find.text('Por hacer · 1'), findsOneWidget);
      expect(find.text('Hechas · 1'), findsOneWidget);
      expect(find.byKey(const ValueKey('alerta_10')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('seccion_hechas')));
      await tester.pumpAndSettle();
      expect(
        _texto(tester, 'detalle_estado_10'),
        'Hecha por Ana Carnes: rebaja de 2,5 kg · '
        '${_cuando('2026-11-12T11:00:00-03:00')}',
      );
      expect(find.text('“Rebajado al 50 %”'), findsOneWidget);
      expect(find.byKey(const ValueKey('listo_10')), findsNothing);
      expect(
        tester.widget<Icon>(find.byKey(const ValueKey('estado_alerta_10'))).icon,
        Icons.check_circle,
      );

      await tester.tap(find.byKey(const ValueKey('seccion_hechas')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('alerta_10')), findsNothing);
    });

    testWidgets('RF-36: sin nada por hacer lo dice, y las hechas siguen '
        'disponibles', (tester) async {
      await _abrirAlertas(
        tester,
        apiFalsa(alertas: const [jsonAlertaAtendida]),
      );
      expect(find.text(PantallaAlertas.mensajeNadaPorHacer), findsOneWidget);
      expect(find.text('Hechas · 1'), findsOneWidget);
      // Vacía no se pliega: sin flecha en su título.
      Finder flechaPorHacer(IconData icono) => find.descendant(
        of: find.byKey(const ValueKey('seccion_por_hacer')),
        matching: find.byIcon(icono),
      );
      expect(flechaPorHacer(Icons.expand_less), findsNothing);
      expect(flechaPorHacer(Icons.expand_more), findsNothing);
    });

    testWidgets('RF-36: "Por hacer" empieza abierta y se pliega y despliega '
        'al tocar su título; "Hechas" sigue plegada', (tester) async {
      await _abrirAlertas(
        tester,
        apiFalsa(alertas: const [jsonAlerta, jsonAlertaAtendida]),
      );
      final titulo = find.byKey(const ValueKey('seccion_por_hacer'));
      Finder flecha(IconData icono) =>
          find.descendant(of: titulo, matching: find.byIcon(icono));

      // Abierta: se ven sus filas, con la flecha hacia arriba.
      expect(find.text('Por hacer · 1'), findsOneWidget);
      expect(find.byKey(const ValueKey('alerta_7')), findsOneWidget);
      expect(flecha(Icons.expand_less), findsOneWidget);
      // "Hechas" no cambia: empieza plegada.
      expect(find.byKey(const ValueKey('alerta_10')), findsNothing);

      // Al tocar el título se esconden las filas; el contador se mantiene.
      await tester.tap(titulo);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('alerta_7')), findsNothing);
      expect(find.text('Por hacer · 1'), findsOneWidget);
      expect(flecha(Icons.expand_more), findsOneWidget);
      expect(find.text(PantallaAlertas.mensajeNadaPorHacer), findsNothing);

      // "Hechas" se despliega aparte, con "Por hacer" plegada.
      await tester.tap(find.byKey(const ValueKey('seccion_hechas')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('alerta_10')), findsOneWidget);
      expect(find.byKey(const ValueKey('alerta_7')), findsNothing);

      // Al tocar de nuevo, vuelven sus filas.
      await tester.tap(titulo);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('alerta_7')), findsOneWidget);
      expect(find.byKey(const ValueKey('listo_7')), findsOneWidget);
      expect(flecha(Icons.expand_less), findsOneWidget);
      expect(find.byKey(const ValueKey('alerta_10')), findsOneWidget);
    });
  });

  group('Número de la barra inferior', () {
    testWidgets('RF-36: cuenta las pendientes y las vistas desde que se abre '
        'la app', (tester) async {
      final solicitudes = <http.Request>[];
      await _abrirApp(
        tester,
        apiFalsa(
          alertas: const [jsonAlerta, jsonAlertaRevisada, jsonAlertaAtendida],
        ),
        solicitudes: solicitudes,
      );

      // Todavía en "Riesgo": las alertas ya se pidieron.
      expect(find.text('Productos en riesgo'), findsOneWidget);
      expect(_pedidos(solicitudes, 'GET', '/alertas'), 1);
      expect(_numeroBarra(tester), '2');
    });

    testWidgets('RF-36: baja después de "Listo" y desaparece en cero', (
      tester,
    ) async {
      await _abrirAlertas(tester, apiFalsa());
      expect(_numeroBarra(tester), '2');

      await _listo(tester, 7);
      expect(_numeroBarra(tester), '1');

      await _listo(tester, 8, accion: 'sin_accion');
      expect(_numeroBarra(tester), isNull);
    });

    testWidgets('RF-36: se actualiza al volver a la pestaña de alertas', (
      tester,
    ) async {
      final solicitudes = <http.Request>[];
      var alertas = [jsonAlerta];
      final api = apiFalsa();
      await _abrirApp(tester, (s) {
        if (s.method == 'GET' && s.url.path == '/alertas') {
          return Future.value(respuestaJson(alertas));
        }
        return api(s);
      }, solicitudes: solicitudes);
      expect(_numeroBarra(tester), '1');

      // Llega una alerta nueva en el servidor.
      alertas = [jsonAlerta, jsonAlertaJefatura];
      await _irA(tester, 'Alertas');
      expect(_pedidos(solicitudes, 'GET', '/alertas'), 2);
      expect(_numeroBarra(tester), '2');

      // Volver a "Riesgo" no la pide; volver a "Alertas", sí.
      await _irA(tester, 'Riesgo');
      expect(_pedidos(solicitudes, 'GET', '/alertas'), 2);
      await _irA(tester, 'Alertas');
      expect(_pedidos(solicitudes, 'GET', '/alertas'), 3);
    });
  });

  group('"Listo" con el formulario prellenado (RF-39)', () {
    testWidgets('RF-39: automática con retiro hoy: "Retiro" marcado y las '
        'unidades en riesgo; basta con confirmar', (tester) async {
      final solicitudes = <http.Request>[];
      await _abrirAlertas(tester, apiFalsa(), solicitudes: solicitudes);

      await _abrirListo(tester, 7);
      expect(find.text('¿Qué hiciste con Lechuga costina?'), findsOneWidget);
      expect(_texto(tester, 'que_hacer_atencion'), 'Retirar 22 u. hoy');
      expect(_marcada(tester, 'retiro'), isTrue);
      expect(_unidades(tester), '22');

      await tester.tap(find.byKey(const ValueKey('confirmar_atencion')));
      await tester.pumpAndSettle();

      final patch = solicitudes.singleWhere((s) => s.method == 'PATCH');
      expect(patch.url.path, '/alertas/7');
      expect(patch.headers['Authorization'], 'Bearer guardado');
      expect(patch.headers['Content-Type'], startsWith('application/json'));
      expect(jsonDecode(patch.body), {
        'estado': 'atendida',
        'accion': 'retiro',
        'unidades': 22,
      });

      // Pasa a "Hechas"; la otra alerta no cambia y la lista no se recarga.
      expect(find.text('Por hacer · 1'), findsOneWidget);
      expect(find.text('Hechas · 1'), findsOneWidget);
      expect(_estadoDe(tester, 8), 'Vista');
      expect(_pedidos(solicitudes, 'GET', '/alertas'), 2);

      await tester.tap(find.byKey(const ValueKey('seccion_hechas')));
      await tester.pumpAndSettle();
      expect(
        _texto(tester, 'detalle_estado_7'),
        'Hecha por Oscar Acevedo: retiro de 22 u. · '
        '${_cuando('2026-11-12T10:15:00-03:00')}',
      );
    });

    testWidgets('RF-39: automática con días por delante: sin acción marcada '
        '(puede convenir rebajar), pero con las unidades', (tester) async {
      final solicitudes = <http.Request>[];
      await _abrirAlertas(
        tester,
        apiFalsa(alertas: [_yogurAutomatica]),
        solicitudes: solicitudes,
      );

      await _abrirListo(tester, 12);
      expect(
        _texto(tester, 'que_hacer_atencion'),
        '45 u. no se venderían antes del retiro (14-11)',
      );
      for (final accion in ['retiro', 'rebaja', 'reubicacion', 'sin_accion']) {
        expect(_marcada(tester, accion), isFalse, reason: accion);
      }
      expect(_unidades(tester), '45');

      // Sin acción no se envía.
      await tester.tap(find.byKey(const ValueKey('confirmar_atencion')));
      await tester.pumpAndSettle();
      expect(find.text('Indique la acción realizada'), findsOneWidget);
      expect(solicitudes.where((s) => s.method == 'PATCH'), isEmpty);

      await tester.tap(find.byKey(const ValueKey('accion_rebaja')));
      await tester.tap(find.byKey(const ValueKey('confirmar_atencion')));
      await tester.pumpAndSettle();
      final patch = solicitudes.singleWhere((s) => s.method == 'PATCH');
      expect(jsonDecode(patch.body), {
        'estado': 'atendida',
        'accion': 'rebaja',
        'unidades': 45,
      });
    });

    testWidgets('RF-39: instrucción con lote: la acción según la instrucción '
        'y las unidades a retirar de ese lote', (tester) async {
      final solicitudes = <http.Request>[];
      await _abrirAlertas(
        tester,
        apiFalsa(alertas: [_rebajarLote]),
        solicitudes: solicitudes,
      );

      await _abrirListo(tester, 13);
      expect(_pedidos(solicitudes, 'GET', '/productos/20999998'), 1);
      expect(_texto(tester, 'que_hacer_atencion'), 'Rebajar el lote LC-A');
      expect(_marcada(tester, 'rebaja'), isTrue);
      expect(_unidades(tester), '10'); // LC-A, no las 18 u. del producto
    });

    testWidgets('RF-39: si no se puede leer el lote, usa las unidades del '
        'producto', (tester) async {
      final base = apiFalsa(alertas: [_rebajarLote]);
      await _abrirAlertas(tester, (s) async {
        if (s.url.path.startsWith('/productos/')) {
          throw http.ClientException('sin red');
        }
        return base(s);
      });

      await _abrirListo(tester, 13);
      expect(_marcada(tester, 'rebaja'), isTrue);
      expect(_unidades(tester), '18');
    });

    testWidgets('RF-39: "Revisar" no marca acción ni unidades', (tester) async {
      await _abrirAlertas(
        tester,
        apiFalsa(
          alertas: [
            {...jsonAlertaJefatura, 'instruccion': 'revisar'},
          ],
        ),
      );

      await _abrirListo(tester, 9);
      expect(_texto(tester, 'que_hacer_atencion'), 'Revisar el lote LC-1');
      for (final accion in ['retiro', 'rebaja', 'reubicacion', 'sin_accion']) {
        expect(_marcada(tester, accion), isFalse, reason: accion);
      }
      expect(_unidades(tester), isEmpty);
    });

    testWidgets('RF-39: se pueden cambiar la acción, las unidades y agregar '
        'un comentario', (tester) async {
      final solicitudes = <http.Request>[];
      await _abrirAlertas(tester, apiFalsa(), solicitudes: solicitudes);

      await _listo(
        tester,
        7,
        accion: 'reubicacion',
        unidades: '10',
        comentario: 'Hojas dañadas',
      );

      final patch = solicitudes.singleWhere((s) => s.method == 'PATCH');
      expect(jsonDecode(patch.body), {
        'estado': 'atendida',
        'accion': 'reubicacion',
        'unidades': 10,
        'comentario': 'Hojas dañadas',
      });
    });

    testWidgets('RF-39: "Sin acción" oculta las unidades y no las envía', (
      tester,
    ) async {
      final solicitudes = <http.Request>[];
      await _abrirAlertas(tester, apiFalsa(), solicitudes: solicitudes);

      await _abrirListo(tester, 7);
      await tester.tap(find.byKey(const ValueKey('accion_sin_accion')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('campo_unidades')), findsNothing);
      expect(find.byKey(const ValueKey('aviso_sin_unidades')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('confirmar_atencion')));
      await tester.pumpAndSettle();
      final patch = solicitudes.singleWhere((s) => s.method == 'PATCH');
      expect(jsonDecode(patch.body), {
        'estado': 'atendida',
        'accion': 'sin_accion',
      });
      await tester.tap(find.byKey(const ValueKey('seccion_hechas')));
      await tester.pumpAndSettle();
      expect(
        _texto(tester, 'detalle_estado_7'),
        'Hecha por Oscar Acevedo: sin acción · '
        '${_cuando('2026-11-12T10:15:00-03:00')}',
      );
    });

    testWidgets('RF-39: en productos por kilo acepta decimales con coma', (
      tester,
    ) async {
      final solicitudes = <http.Request>[];
      await _abrirAlertas(
        tester,
        apiFalsa(alertas: [_platanoPendiente]),
        solicitudes: solicitudes,
      );

      await _abrirListo(tester, 10);
      expect(find.text('Kilos (opcional)'), findsOneWidget);
      // El punto del teclado numérico se convierte en coma.
      await tester.enterText(find.byKey(const ValueKey('campo_unidades')), '2.5');
      await tester.pump();
      expect(find.text('2,5'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('accion_rebaja')));
      await tester.tap(find.byKey(const ValueKey('confirmar_atencion')));
      await tester.pumpAndSettle();

      final patch = solicitudes.singleWhere((s) => s.method == 'PATCH');
      expect(jsonDecode(patch.body), {
        'estado': 'atendida',
        'accion': 'rebaja',
        'unidades': 2.5,
      });
    });

    testWidgets('RF-39: cancelar el formulario no cambia la alerta', (
      tester,
    ) async {
      final solicitudes = <http.Request>[];
      await _abrirAlertas(tester, apiFalsa(), solicitudes: solicitudes);
      await _abrirListo(tester, 7);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(solicitudes.where((s) => s.method == 'PATCH'), isEmpty);
      expect(_estadoDe(tester, 7), 'Pendiente');
    });

    testWidgets('RF-36: si el PATCH falla, avisa y la alerta sigue por hacer', (
      tester,
    ) async {
      final base = apiFalsa();
      await _abrirAlertas(tester, (s) async {
        if (s.method == 'PATCH') {
          return respuestaJson({'detail': 'No se pudo guardar el estado'}, 500);
        }
        return base(s);
      });

      await _listo(tester, 7);

      expect(find.text('No se pudo guardar el estado'), findsOneWidget);
      expect(_estadoDe(tester, 7), 'Pendiente');
      expect(find.text('Por hacer · 2'), findsOneWidget);
    });
  });

  group('"Vista" automática (RF-36)', () {
    testWidgets('RF-36: el operativo abre el detalle desde la alerta y queda '
        'vista', (tester) async {
      final solicitudes = <http.Request>[];
      await _abrirAlertas(
        tester,
        apiFalsa(usuario: jsonUsuarioCarnes),
        solicitudes: solicitudes,
        almacen: _comoCarnes(),
      );

      await tester.tap(find.byKey(const ValueKey('que_hacer_7')));
      await tester.pumpAndSettle();
      expect(find.byType(PantallaDetalle), findsOneWidget);

      final patch = solicitudes.singleWhere((s) => s.method == 'PATCH');
      expect(patch.url.path, '/alertas/7');
      expect(jsonDecode(patch.body), {'estado': 'revisada'});

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(_estadoDe(tester, 7), 'Vista');
      expect(
        _texto(tester, 'detalle_estado_7'),
        'Vista por Oscar Acevedo, ${_cuando('2026-11-12T10:15:00-03:00')}',
      );
    });

    testWidgets('RF-36: una alerta ya vista no se vuelve a marcar', (
      tester,
    ) async {
      final solicitudes = <http.Request>[];
      await _abrirAlertas(
        tester,
        apiFalsa(usuario: jsonUsuarioCarnes),
        solicitudes: solicitudes,
        almacen: _comoCarnes(),
      );
      await tester.tap(find.byKey(const ValueKey('que_hacer_8')));
      await tester.pumpAndSettle();
      expect(solicitudes.where((s) => s.method == 'PATCH'), isEmpty);
    });

    testWidgets('RF-36: si la abre la jefatura o el administrador, no se marca',
        (tester) async {
      final solicitudes = <http.Request>[];
      await _abrirAlertas(tester, apiFalsa(), solicitudes: solicitudes);

      await tester.tap(find.byKey(const ValueKey('que_hacer_7')));
      await tester.pumpAndSettle();
      expect(find.byType(PantallaDetalle), findsOneWidget);
      expect(solicitudes.where((s) => s.method == 'PATCH'), isEmpty);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(_estadoDe(tester, 7), 'Pendiente');
    });

    testWidgets('RF-36: si falla la marca de vista, no se avisa', (
      tester,
    ) async {
      final base = apiFalsa(usuario: jsonUsuarioCarnes);
      await _abrirAlertas(tester, (s) async {
        if (s.method == 'PATCH') {
          return respuestaJson({'detail': 'Error'}, 500);
        }
        return base(s);
      }, almacen: _comoCarnes());

      await tester.tap(find.byKey(const ValueKey('que_hacer_7')));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byType(PantallaDetalle), findsOneWidget);
    });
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
    expect(find.byKey(const ValueKey('alerta_7')), findsOneWidget);
    final antes = _pedidos(solicitudes, 'GET', '/alertas');

    // En el servidor se resolvieron las alertas: la recarga llega vacía.
    vacia = true;
    await tester.fling(
      find.byKey(const ValueKey('lista_alertas')),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();

    expect(_pedidos(solicitudes, 'GET', '/alertas'), antes + 1);
    expect(find.byKey(const ValueKey('alerta_7')), findsNothing);
    expect(find.text(PantallaAlertas.mensajeSinAlertas), findsOneWidget);
  });

  testWidgets('las alertas caben en un teléfono angosto (360 px) y sus '
      'textos son de al menos 14 sp', (tester) async {
    await _abrirAlertas(
      tester,
      apiFalsa(alertas: const [jsonAlertaJefatura, jsonAlerta]),
    );
    tester.view.physicalSize = const Size(360 * 3, 740 * 3);
    await tester.pumpAndSettle();

    // Un desborde haría fallar la prueba con una excepción de diseño.
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('listo_9')), findsOneWidget);

    final textos = tester.widgetList<RichText>(
      find.descendant(
        of: find.byKey(const ValueKey('alerta_9')),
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

  testWidgets('RF-36: sin alertas muestra un mensaje claro', (tester) async {
    await _abrirAlertas(tester, apiFalsa(alertas: const []));

    expect(find.text(PantallaAlertas.mensajeSinAlertas), findsOneWidget);
    expect(find.text('Desliza hacia abajo para actualizar.'), findsOneWidget);
    expect(_numeroBarra(tester), isNull);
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
    expect(find.byKey(const ValueKey('alerta_7')), findsOneWidget);
  });

  testWidgets('RF-36, RF-03: tocar una alerta abre el detalle del producto', (
    tester,
  ) async {
    await _abrirAlertas(tester, apiFalsa());

    await tester.tap(find.byKey(const ValueKey('que_hacer_8')));
    await tester.pumpAndSettle();

    expect(find.byType(PantallaDetalle), findsOneWidget);
    expect(find.byKey(const ValueKey('a_retirar_LC-A')), findsOneWidget);
  });

  testWidgets(
    'barra inferior: cambia entre Riesgo y Alertas sin perder la búsqueda',
    (tester) async {
      await _abrirApp(tester, apiFalsa());

      expect(find.text('Productos en riesgo'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('buscador')), 'yogur');
      await tester.pumpAndSettle();

      await _irA(tester, 'Alertas');
      expect(find.byType(PantallaAlertas), findsOneWidget);

      await _irA(tester, 'Riesgo');
      expect(find.text('Productos en riesgo'), findsOneWidget);
      expect(find.text('Yogur control (caso de prueba)'), findsOneWidget);
      expect(find.text('Lechuga costina'), findsNothing);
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
      await _abrirMenu(tester);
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

  group('Alertas por área (RF-37, RF-38)', () {
    testWidgets('RF-38: la jefatura y el administrador filtran por área', (
      tester,
    ) async {
      await _abrirAlertas(
        tester,
        apiFalsa(
          alertas: const [jsonAlerta, jsonAlertaRevisada, jsonAlertaJefatura],
        ),
      );
      expect(find.text('3 de 3'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('filtro_area')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lácteos').last);
      await tester.pumpAndSettle();

      expect(find.text('2 de 3'), findsOneWidget);
      expect(find.byKey(const ValueKey('alerta_7')), findsNothing);
      expect(find.byKey(const ValueKey('alerta_9')), findsOneWidget);
      // El número de la barra cuenta todas las áreas.
      expect(_numeroBarra(tester), '3');

      await tester.tap(find.byKey(const ValueKey('filtro_area')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Todas las áreas').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('alerta_7')), findsOneWidget);
    });

    testWidgets('RF-37, RF-38: el operativo de Carnes no tiene filtro ni '
        '"Áreas del personal", y ve sus áreas en el menú', (tester) async {
      await _abrirAlertas(
        tester,
        apiFalsa(usuario: jsonUsuarioCarnes),
        almacen: _comoCarnes(),
      );

      expect(find.byKey(const ValueKey('filtro_area')), findsNothing);
      await _abrirMenu(tester);
      expect(find.text('Ana Carnes'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('menu_areas')),
          matching: find.text('Carnes'),
        ),
        findsOneWidget,
      );
      expect(find.text('Áreas del personal'), findsNothing);
    });

    testWidgets('RF-37: el administrador ve "Áreas del personal" en el menú', (
      tester,
    ) async {
      await _abrirAlertas(tester, apiFalsa());
      await _abrirMenu(tester);
      expect(find.text('Ve todas las áreas'), findsOneWidget);
      expect(find.text('Áreas del personal'), findsOneWidget);
    });

    testWidgets('RF-38: un operativo sin áreas ve el aviso en el listado y en '
        'Alertas', (tester) async {
      await _abrirApp(
        tester,
        apiFalsa(
          usuario: jsonUsuarioSinAreas,
          riesgo: _riesgoVacio,
          alertas: const [],
        ),
        almacen: AlmacenSesionEnMemoria(
          sesionGuardada(usuario: jsonUsuarioSinAreas),
        ),
      );
      expect(find.text(Sesion.mensajeSinAreas), findsOneWidget);

      await _irA(tester, 'Alertas');
      expect(find.text(Sesion.mensajeSinAreas), findsOneWidget);
      expect(find.text(PantallaAlertas.mensajeSinAlertas), findsNothing);
    });

    testWidgets('RF-38: con áreas y sin alertas, muestra el mensaje normal', (
      tester,
    ) async {
      await _abrirAlertas(
        tester,
        apiFalsa(usuario: jsonUsuarioCarnes, alertas: const []),
        almacen: _comoCarnes(),
      );
      expect(find.text(PantallaAlertas.mensajeSinAlertas), findsOneWidget);
      expect(find.text(Sesion.mensajeSinAreas), findsNothing);
    });
  });

  group('Recarga después de enviar una alerta (RF-39)', () {
    /// API cuyas alertas incluyen la de la jefatura después del POST.
    Future<http.Response> Function(http.Request) apiConEnvio() {
      var enviada = false;
      final antes = apiFalsa();
      final despues = apiFalsa(
        alertas: const [jsonAlertaJefatura, jsonAlerta, jsonAlertaRevisada],
      );
      return (s) {
        if (s.method == 'POST') enviada = true;
        return enviada ? despues(s) : antes(s);
      };
    }

    Future<void> enviarDesdeDetalle(WidgetTester tester) async {
      final boton = find.byKey(const ValueKey('boton_enviar_alerta'));
      await tester.ensureVisible(boton);
      await tester.tap(boton);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('instruccion_retirar')));
      await tester.tap(find.byKey(const ValueKey('confirmar_enviar_alerta')));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
    }

    testWidgets('RF-39: al ir a la pestaña Alertas aparece la alerta enviada '
        'desde el listado', (tester) async {
      await _abrirApp(tester, apiConEnvio());

      await tester.tap(find.text('Yogur control (caso de prueba)'));
      await tester.pumpAndSettle();
      await enviarDesdeDetalle(tester);

      await _irA(tester, 'Alertas');
      expect(find.byKey(const ValueKey('instruccion_9')), findsOneWidget);
      expect(_numeroBarra(tester), '3');
    });

    testWidgets('RF-39: al volver del detalle abierto desde Alertas, la lista '
        'se recarga', (tester) async {
      final solicitudes = <http.Request>[];
      await _abrirAlertas(tester, apiConEnvio(), solicitudes: solicitudes);
      final antes = _pedidos(solicitudes, 'GET', '/alertas');

      await tester.tap(find.byKey(const ValueKey('que_hacer_8')));
      await tester.pumpAndSettle();
      await enviarDesdeDetalle(tester);

      expect(_pedidos(solicitudes, 'GET', '/alertas'), antes + 1);
      expect(find.byKey(const ValueKey('instruccion_9')), findsOneWidget);
    });

    testWidgets('RF-39: abrir el detalle sin enviar no recarga las alertas', (
      tester,
    ) async {
      final solicitudes = <http.Request>[];
      await _abrirAlertas(tester, apiFalsa(), solicitudes: solicitudes);
      final antes = _pedidos(solicitudes, 'GET', '/alertas');
      await tester.tap(find.byKey(const ValueKey('que_hacer_8')));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(_pedidos(solicitudes, 'GET', '/alertas'), antes);
    });
  });
}

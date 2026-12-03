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

/// Toca *Atendida* en la alerta [id], llena el formulario y lo confirma.
Future<void> _atender(
  WidgetTester tester,
  int id, {
  String? accion,
  String? unidades,
  String? comentario,
}) async {
  await tester.tap(find.byKey(ValueKey('atendida_$id')));
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('formulario_atencion')), findsOneWidget);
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

/// Hora local de un instante de la API, como la muestra la app.
String _hora(String iso) => formatearFechaHora(DateTime.parse(iso).toLocal());

/// Plátano (por kilo) con la alerta todavía pendiente.
final Map<String, dynamic> _platanoPendiente = {
  ...jsonAlertaAtendida,
  'estado': 'pendiente',
  'atendida_por': null,
  'accion': null,
  'unidades_accion': null,
  'comentario_atencion': null,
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

  testWidgets('RF-36: lista las alertas del último cálculo con su estado', (
    tester,
  ) async {
    await _abrirAlertas(tester, apiFalsa());

    expect(find.text('Lechuga costina'), findsOneWidget);
    expect(find.text('Yogur control FEFO (caso de prueba)'), findsOneWidget);
    expect(
      find.text('100 % en riesgo · 22 u. en riesgo · 12-11-2026'),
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

  // PATCH con el estado, la acción y Bearer; solo cambia esa fila.
  testWidgets('RF-36, RF-39: Atendida pide la acción, envía PATCH y '
      'actualiza solo esa fila', (tester) async {
    final solicitudes = <http.Request>[];
    await _abrirAlertas(tester, apiFalsa(), solicitudes: solicitudes);
    expect(_pedidos(solicitudes, 'GET', '/alertas'), 1);

    await _atender(
      tester,
      7,
      accion: 'retiro',
      unidades: '10',
      comentario: 'Hojas dañadas',
    );

    // La solicitud.
    final patch = solicitudes.singleWhere((s) => s.method == 'PATCH');
    expect(patch.url.path, '/alertas/7');
    expect(patch.headers['Authorization'], 'Bearer guardado');
    expect(patch.headers['Content-Type'], startsWith('application/json'));
    expect(jsonDecode(patch.body), {
      'estado': 'atendida',
      'accion': 'retiro',
      'unidades': 10,
      'comentario': 'Hojas dañadas',
    });

    // La fila muestra el nuevo estado, quién la atendió y qué hizo.
    expect(_estadoDe(tester, 7), 'Atendida');
    final hora = _hora('2026-11-12T10:15:00-03:00');
    expect(
      find.text('Atendida por Oscar Acevedo: retiro de 10 u. · $hora'),
      findsOneWidget,
    );
    expect(find.text('“Hojas dañadas”'), findsOneWidget);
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

    await _atender(tester, 7, accion: 'sin_accion');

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

  group('Formulario de atención (RF-39)', () {
    testWidgets('RF-39: sin acción no se envía y muestra el aviso', (
      tester,
    ) async {
      final solicitudes = <http.Request>[];
      await _abrirAlertas(tester, apiFalsa(), solicitudes: solicitudes);

      await _atender(tester, 7);

      expect(find.byKey(const ValueKey('formulario_atencion')), findsOneWidget);
      expect(find.text('Indique la acción realizada'), findsOneWidget);
      expect(solicitudes.where((s) => s.method == 'PATCH'), isEmpty);
    });

    testWidgets('RF-39: "Sin acción" desactiva y borra las unidades', (
      tester,
    ) async {
      final solicitudes = <http.Request>[];
      await _abrirAlertas(tester, apiFalsa(), solicitudes: solicitudes);
      await tester.tap(find.byKey(const ValueKey('atendida_7')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('accion_retiro')));
      await tester.enterText(find.byKey(const ValueKey('campo_unidades')), '5');
      await tester.tap(find.byKey(const ValueKey('accion_sin_accion')));
      await tester.pumpAndSettle();

      final campo = tester.widget<TextField>(
        find.byKey(const ValueKey('campo_unidades')),
      );
      expect(campo.enabled, isFalse);
      expect(campo.controller!.text, isEmpty);

      await tester.tap(find.byKey(const ValueKey('confirmar_atencion')));
      await tester.pumpAndSettle();
      final patch = solicitudes.singleWhere((s) => s.method == 'PATCH');
      expect(jsonDecode(patch.body), {
        'estado': 'atendida',
        'accion': 'sin_accion',
      });
      expect(
        find.text(
          'Atendida por Oscar Acevedo: sin acción · '
          '${_hora('2026-11-12T10:15:00-03:00')}',
        ),
        findsOneWidget,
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

      await tester.tap(find.byKey(const ValueKey('atendida_10')));
      await tester.pumpAndSettle();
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
      expect(
        find.text(
          'Atendida por Oscar Acevedo: rebaja de 2,5 kg · '
          '${_hora('2026-11-12T10:15:00-03:00')}',
        ),
        findsOneWidget,
      );
    });

    testWidgets('RF-39: cancelar el formulario no cambia la alerta', (
      tester,
    ) async {
      final solicitudes = <http.Request>[];
      await _abrirAlertas(tester, apiFalsa(), solicitudes: solicitudes);
      await tester.tap(find.byKey(const ValueKey('atendida_7')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(solicitudes.where((s) => s.method == 'PATCH'), isEmpty);
      expect(_estadoDe(tester, 7), 'Pendiente');
    });
  });

  group('Alertas por área (RF-37, RF-38, RF-39)', () {
    testWidgets('RF-39: muestra el área, el origen y la instrucción de la '
        'jefatura', (tester) async {
      await _abrirAlertas(
        tester,
        apiFalsa(alertas: const [jsonAlerta, jsonAlertaJefatura]),
      );

      expect(find.text('SKU 20080004 · Área Frutas y verduras'), findsOneWidget);
      expect(find.text('Automática por riesgo alto'), findsOneWidget);
      expect(find.text('Enviada por la jefatura'), findsOneWidget);

      final instruccion = find.byKey(const ValueKey('instruccion_9'));
      Finder dentro(String texto) =>
          find.descendant(of: instruccion, matching: find.text(texto));
      expect(dentro('Retirar · lote LC-1'), findsOneWidget);
      expect(
        dentro(
          'Enviada por Jefa de Departamento el '
          '${_hora('2026-11-12T08:15:00-03:00')}',
        ),
        findsOneWidget,
      );
      expect(dentro('“Retirar antes de abrir”'), findsOneWidget);
      expect(find.byKey(const ValueKey('instruccion_7')), findsNothing);
    });

    testWidgets('RF-39: una alerta atendida muestra lo que se hizo', (
      tester,
    ) async {
      await _abrirAlertas(tester, apiFalsa(alertas: const [jsonAlertaAtendida]));

      expect(
        find.text(
          'Atendida por Ana Carnes: rebaja de 2,5 kg · '
          '${_hora('2026-11-12T11:00:00-03:00')}',
        ),
        findsOneWidget,
      );
      expect(find.text('“Rebajado al 50 %”'), findsOneWidget);
      expect(_activo(tester, 'atendida_10'), isFalse);
    });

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
      expect(find.text('Lechuga costina'), findsNothing);
      expect(find.text('Yogur control (caso de prueba)'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('filtro_area')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Todas las áreas').last);
      await tester.pumpAndSettle();
      expect(find.text('Lechuga costina'), findsOneWidget);
    });

    testWidgets('RF-37, RF-38: el operativo de Carnes no tiene filtro ni '
        '"Áreas del personal", y ve sus áreas en el menú', (tester) async {
      await _abrirAlertas(
        tester,
        apiFalsa(usuario: jsonUsuarioCarnes),
        almacen: AlmacenSesionEnMemoria(
          sesionGuardada(usuario: jsonUsuarioCarnes),
        ),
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
        almacen: AlmacenSesionEnMemoria(
          sesionGuardada(usuario: jsonUsuarioCarnes),
        ),
      );
      expect(find.text(PantallaAlertas.mensajeSinAlertas), findsOneWidget);
      expect(find.text(Sesion.mensajeSinAreas), findsNothing);
    });
  });

  group('Recarga después de enviar una alerta (RF-39)', () {
    /// API cuyas alertas incluyen la de la jefatura después del POST (la
    /// primera, para que su tarjeta quede a la vista).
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

    testWidgets('RF-39: al volver a la pestaña Alertas aparece la alerta '
        'enviada desde el listado', (tester) async {
      final solicitudes = <http.Request>[];
      await _abrirApp(tester, apiConEnvio(), solicitudes: solicitudes);
      await _irA(tester, 'Alertas');
      await _irA(tester, 'Riesgo');
      expect(_pedidos(solicitudes, 'GET', '/alertas'), 1);

      await tester.tap(find.text('Yogur control (caso de prueba)'));
      await tester.pumpAndSettle();
      await enviarDesdeDetalle(tester);

      await _irA(tester, 'Alertas');
      expect(_pedidos(solicitudes, 'GET', '/alertas'), 2);
      expect(find.byKey(const ValueKey('instruccion_9')), findsOneWidget);

      // Sin cambios nuevos, volver a la pestaña no la pide otra vez.
      await _irA(tester, 'Riesgo');
      await _irA(tester, 'Alertas');
      expect(_pedidos(solicitudes, 'GET', '/alertas'), 2);
    });

    testWidgets('RF-39: al volver del detalle abierto desde Alertas, la lista '
        'se recarga', (tester) async {
      final solicitudes = <http.Request>[];
      await _abrirAlertas(tester, apiConEnvio(), solicitudes: solicitudes);

      await tester.tap(find.text('Yogur control FEFO (caso de prueba)'));
      await tester.pumpAndSettle();
      await enviarDesdeDetalle(tester);

      expect(_pedidos(solicitudes, 'GET', '/alertas'), 2);
      expect(find.byKey(const ValueKey('instruccion_9')), findsOneWidget);
    });

    testWidgets('RF-39: abrir el detalle sin enviar no recarga las alertas', (
      tester,
    ) async {
      final solicitudes = <http.Request>[];
      await _abrirAlertas(tester, apiFalsa(), solicitudes: solicitudes);
      await tester.tap(find.text('Yogur control FEFO (caso de prueba)'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(_pedidos(solicitudes, 'GET', '/alertas'), 1);
    });
  });
}

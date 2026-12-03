import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vigiamerma/modelos/alerta.dart';
import 'package:vigiamerma/modelos/nivel_riesgo.dart';
import 'package:vigiamerma/servicios/cliente_api.dart';
import 'package:vigiamerma/servicios/errores_api.dart';

import '../respuestas_api.dart';

const _url = 'https://api.prueba';

/// Crea un cliente con un MockClient que responde con [responder] y guarda
/// las solicitudes recibidas en [solicitudes].
ClienteApi _cliente(
  Future<http.Response> Function(http.Request) responder, {
  List<http.Request>? solicitudes,
  Duration tiempoEspera = const Duration(seconds: 5),
  void Function()? alNoAutorizado,
}) => ClienteApi(
  cliente: MockClient((s) {
    solicitudes?.add(s);
    return responder(s);
  }),
  urlBase: _url,
  tiempoEspera: tiempoEspera,
  alNoAutorizado: alNoAutorizado,
);

void main() {
  group('Inicio de sesión', () {
    test(
      'RF-01: envía usuario y contraseña como formulario y guarda el token',
      () async {
        final solicitudes = <http.Request>[];
        final api = _cliente(
          (_) async => respuestaJson(jsonLogin),
          solicitudes: solicitudes,
        );

        final r = await api.iniciarSesion('oscar', 'clave secreta');

        final s = solicitudes.single;
        expect(s.method, 'POST');
        expect(s.url.toString(), '$_url/auth/login');
        expect(
          s.headers['content-type'],
          startsWith('application/x-www-form-urlencoded'),
        );
        expect(s.bodyFields, {
          'username': 'oscar',
          'password': 'clave secreta',
        });
        expect(s.headers.containsKey('authorization'), isFalse);
        expect(r.usuario.nombre, 'Oscar Acevedo');
        expect(api.token, 'eyJ.prueba');
      },
    );

    test(
      'RF-01: credenciales incorrectas dan ErrorNoAutorizado con el detail',
      () async {
        var avisado = false;
        final api = _cliente(
          (_) async => respuestaJson({
            'detail': 'Usuario o contraseña incorrectos',
          }, 401),
          alNoAutorizado: () => avisado = true,
        );

        await expectLater(
          api.iniciarSesion('oscar', 'mala'),
          throwsA(
            isA<ErrorNoAutorizado>().having(
              (e) => e.mensaje,
              'mensaje',
              'Usuario o contraseña incorrectos',
            ),
          ),
        );
        // En el login, un 401 no es "sesión expirada": no se avisa.
        expect(avisado, isFalse);
        expect(api.token, isNull);
      },
    );
  });

  group('Rutas protegidas', () {
    test('RNF-01: envía el token como Authorization: Bearer', () async {
      final solicitudes = <http.Request>[];
      final api = _cliente(
        (_) async => respuestaJson(jsonRiesgo),
        solicitudes: solicitudes,
      )..token = 'abc123';

      await api.obtenerRiesgo();

      expect(solicitudes.single.headers['authorization'], 'Bearer abc123');
      expect(solicitudes.single.url.toString(), '$_url/riesgo');
    });

    test(
      'RNF-01: un 401 lanza ErrorNoAutorizado y avisa para volver al login',
      () async {
        var avisos = 0;
        final api = _cliente(
          (_) async => respuestaJson({
            'detail': 'Sesión no válida o expirada. Inicie sesión nuevamente.',
          }, 401),
          alNoAutorizado: () => avisos++,
        )..token = 'vencido';

        await expectLater(
          api.obtenerRiesgo(),
          throwsA(isA<ErrorNoAutorizado>()),
        );
        expect(avisos, 1);
      },
    );

    test(
      'RF-29: obtenerRiesgo arma los filtros y conserva el orden por IR',
      () async {
        final solicitudes = <http.Request>[];
        final api = _cliente(
          (_) async => respuestaJson(jsonRiesgo),
          solicitudes: solicitudes,
        );

        final l = await api.obtenerRiesgo(
          niveles: [NivelRiesgo.alto, NivelRiesgo.medio],
          categoria: 'lacteos',
          limite: 200,
        );

        final url = solicitudes.single.url;
        expect(url.path, '/riesgo');
        expect(url.queryParametersAll['nivel'], ['alto', 'medio']);
        expect(url.queryParameters['categoria'], 'lacteos');
        expect(url.queryParameters['limite'], '200');
        final irs = l.productos.map((p) => p.ir).toList();
        expect(irs, [1.0, 0.375, 0.0]);
      },
    );

    test(
      'decodifica las tildes en UTF-8 aunque la API no declare charset',
      () async {
        final api = _cliente((_) async => respuestaJson(jsonRiesgo));
        final l = await api.obtenerRiesgo();
        expect(l.productos[1].categoria, 'Lácteos');
      },
    );

    test('RF-02: buscarProductos envía q y devuelve la lista', () async {
      final solicitudes = <http.Request>[];
      final api = _cliente(
        (_) async => respuestaJson(jsonBusqueda),
        solicitudes: solicitudes,
      );

      final r = await api.buscarProductos(texto: ' yogur ');

      expect(solicitudes.single.url.queryParameters, {'q': 'yogur'});
      expect(r.single.sku, '20999999');
    });

    test(
      'RF-03, RF-04, RF-27, RF-34: obtenerProducto trae el detalle y lotes',
      () async {
        final solicitudes = <http.Request>[];
        final api = _cliente(
          (_) async => respuestaJson(jsonDetalleFefo),
          solicitudes: solicitudes,
        );

        final d = await api.obtenerProducto('20999998');

        expect(solicitudes.single.url.path, '/productos/20999998');
        expect(d.lotes.length, 2);
        expect(d.lotes.first.ur, 10);
      },
    );

    test('obtenerProducto con 404 lanza ErrorServidor con el detail', () async {
      final api = _cliente(
        (_) async => respuestaJson({'detail': 'No existe el producto 1'}, 404),
      );

      await expectLater(
        api.obtenerProducto('1'),
        throwsA(
          isA<ErrorServidor>()
              .having((e) => e.noEncontrado, 'noEncontrado', isTrue)
              .having((e) => e.mensaje, 'mensaje', 'No existe el producto 1'),
        ),
      );
    });

    test(
      'RF-05: obtenerHistorial envía las fechas en formato AAAA-MM-DD',
      () async {
        final solicitudes = <http.Request>[];
        final api = _cliente(
          (_) async => respuestaJson(jsonHistorial),
          solicitudes: solicitudes,
        );

        final h = await api.obtenerHistorial(
          '20999998',
          desde: DateTime(2026, 10, 13),
          hasta: DateTime(2026, 11, 1),
        );

        final url = solicitudes.single.url;
        expect(url.path, '/productos/20999998/historial');
        expect(url.queryParameters, {
          'desde': '2026-10-13',
          'hasta': '2026-11-01',
        });
        expect(h.dias.length, 2);
      },
    );

    test('RF-36: obtenerAlertas filtra por estado', () async {
      final solicitudes = <http.Request>[];
      final api = _cliente(
        (_) async => respuestaJson([jsonAlerta]),
        solicitudes: solicitudes,
      );

      final a = await api.obtenerAlertas(estado: EstadoAlerta.pendiente);

      expect(solicitudes.single.url.queryParameters, {'estado': 'pendiente'});
      expect(a.single.alertaId, 7);
    });

    test('RF-36: marcarRevisada envía PATCH con JSON', () async {
      final solicitudes = <http.Request>[];
      final api = _cliente(
        (_) async => respuestaJson({
          ...jsonAlerta,
          'estado': 'revisada',
          'atendida_por': 'Oscar Acevedo',
        }),
        solicitudes: solicitudes,
      )..token = 't';

      final a = await api.marcarRevisada(7);

      final s = solicitudes.single;
      expect(s.method, 'PATCH');
      expect(s.url.path, '/alertas/7');
      expect(s.headers['content-type'], startsWith('application/json'));
      expect(s.headers['authorization'], 'Bearer t');
      expect(jsonDecode(s.body), {'estado': 'revisada'});
      expect(a.estado, EstadoAlerta.revisada);
      expect(a.atendidaPor, 'Oscar Acevedo');
    });

    test(
      'RF-39: marcarAtendida envía la acción, las unidades y el comentario',
      () async {
        final solicitudes = <http.Request>[];
        final api = _cliente(
          (_) async => respuestaJson(jsonAlertaAtendida),
          solicitudes: solicitudes,
        )..token = 't';

        final a = await api.marcarAtendida(
          10,
          accion: AccionAlerta.rebaja,
          unidades: 2.5,
          comentario: '  Rebajado al 50 %  ',
        );

        final s = solicitudes.single;
        expect(s.method, 'PATCH');
        expect(s.url.path, '/alertas/10');
        expect(jsonDecode(s.body), {
          'estado': 'atendida',
          'accion': 'rebaja',
          'unidades': 2.5,
          'comentario': 'Rebajado al 50 %',
        });
        expect(a.accion, AccionAlerta.rebaja);
      },
    );

    test('RF-39: marcarAtendida sin unidades ni comentario no los envía', () async {
      final solicitudes = <http.Request>[];
      final api = _cliente(
        (_) async => respuestaJson(jsonAlertaAtendida),
        solicitudes: solicitudes,
      );

      await api.marcarAtendida(10, accion: AccionAlerta.sinAccion);

      expect(jsonDecode(solicitudes.single.body), {
        'estado': 'atendida',
        'accion': 'sin_accion',
      });
    });

    test('RF-39: el 422 de la API llega con su mensaje', () async {
      final api = _cliente(
        (_) async =>
            respuestaJson({'detail': 'Indique la acción realizada'}, 422),
      );
      await expectLater(
        api.marcarAtendida(7, accion: AccionAlerta.retiro),
        throwsA(
          isA<ErrorServidor>()
              .having((e) => e.codigo, 'codigo', 422)
              .having((e) => e.mensaje, 'mensaje', 'Indique la acción realizada'),
        ),
      );
    });

    test('RF-38: obtenerAlertas filtra por área', () async {
      final solicitudes = <http.Request>[];
      final api = _cliente(
        (_) async => respuestaJson([jsonAlerta]),
        solicitudes: solicitudes,
      );
      await api.obtenerAlertas(area: 'carnes');
      expect(solicitudes.single.url.queryParameters, {'area': 'carnes'});
    });

    test('RF-39: enviarAlerta hace POST con la instrucción', () async {
      final solicitudes = <http.Request>[];
      final api = _cliente(
        (_) async => respuestaJson(jsonAlertaJefatura),
        solicitudes: solicitudes,
      )..token = 't';

      final a = await api.enviarAlerta(
        sku: '20999999',
        instruccion: Instruccion.retirar,
        comentario: 'Retirar antes de abrir',
        lote: 'LC-1',
      );

      final s = solicitudes.single;
      expect(s.method, 'POST');
      expect(s.url.path, '/alertas');
      expect(s.headers['authorization'], 'Bearer t');
      expect(jsonDecode(s.body), {
        'sku': '20999999',
        'instruccion': 'retirar',
        'comentario': 'Retirar antes de abrir',
        'lote': 'LC-1',
      });
      expect(a.origen, OrigenAlerta.jefatura);
    });

    test('RF-39: enviarAlerta sin lote ni comentario no los envía', () async {
      final solicitudes = <http.Request>[];
      final api = _cliente(
        (_) async => respuestaJson(jsonAlertaJefatura),
        solicitudes: solicitudes,
      );
      await api.enviarAlerta(
        sku: '20999999',
        instruccion: Instruccion.revisar,
        comentario: '   ',
      );
      expect(jsonDecode(solicitudes.single.body), {
        'sku': '20999999',
        'instruccion': 'revisar',
      });
    });
  });

  group('Áreas y usuarios', () {
    test('RF-37: obtenerAreas lee la lista de áreas', () async {
      final solicitudes = <http.Request>[];
      final api = _cliente(
        (_) async => respuestaJson(jsonAreas),
        solicitudes: solicitudes,
      );
      final areas = await api.obtenerAreas();
      expect(solicitudes.single.url.path, '/areas');
      expect(areas.map((a) => a.codigo), ['carnes', 'frutas_verduras', 'lacteos']);
      expect(areas.last.nombre, 'Lácteos');
    });

    test('RF-37: obtenerUsuarios lee los usuarios con sus áreas', () async {
      final api = _cliente((_) async => respuestaJson(jsonUsuarios));
      final usuarios = await api.obtenerUsuarios();
      expect(usuarios.map((u) => u.username), ['carnes', 'jefa', 'nuevo']);
      expect(usuarios.first.areas.single.nombre, 'Carnes');
    });

    test('RF-37: asignarAreas hace PUT con los códigos', () async {
      final solicitudes = <http.Request>[];
      final api = _cliente(
        (_) async => respuestaJson({
          ...jsonUsuarioCarnes,
          'areas': [jsonAreaCarnes, jsonAreaLacteos],
        }),
        solicitudes: solicitudes,
      )..token = 't';

      final u = await api.asignarAreas(5, ['carnes', 'lacteos']);

      final s = solicitudes.single;
      expect(s.method, 'PUT');
      expect(s.url.path, '/usuarios/5/areas');
      expect(s.headers['content-type'], startsWith('application/json'));
      expect(s.headers['authorization'], 'Bearer t');
      expect(jsonDecode(s.body), {
        'areas': ['carnes', 'lacteos'],
      });
      expect(u.areas.map((a) => a.codigo), ['carnes', 'lacteos']);
    });

    test('RF-37: el 422 por un área inexistente llega con su mensaje', () async {
      final api = _cliente(
        (_) async => respuestaJson({'detail': 'No existe el área: flores'}, 422),
      );
      await expectLater(
        api.asignarAreas(5, ['flores']),
        throwsA(
          isA<ErrorServidor>().having(
            (e) => e.mensaje,
            'mensaje',
            'No existe el área: flores',
          ),
        ),
      );
    });
  });

  group('Errores', () {
    test('timeout: lanza ErrorSinConexion(porTiempo: true)', () async {
      final api = _cliente(
        (_) => Completer<http.Response>().future, // nunca responde
        tiempoEspera: const Duration(milliseconds: 50),
      );

      await expectLater(
        api.obtenerRiesgo(),
        throwsA(
          isA<ErrorSinConexion>().having(
            (e) => e.porTiempo,
            'porTiempo',
            isTrue,
          ),
        ),
      );
    });

    test('error de red (ClientException): lanza ErrorSinConexion', () async {
      final api = _cliente((_) async => throw http.ClientException('caída'));
      await expectLater(
        api.obtenerRiesgo(),
        throwsA(
          isA<ErrorSinConexion>().having(
            (e) => e.porTiempo,
            'porTiempo',
            isFalse,
          ),
        ),
      );
    });

    test('error de socket: lanza ErrorSinConexion', () async {
      final api = _cliente(
        (_) async => throw const SocketException('Failed host lookup'),
      );
      await expectLater(api.obtenerRiesgo(), throwsA(isA<ErrorSinConexion>()));
    });

    test(
      '500 sin JSON (página de Render): mensaje genérico con el código',
      () async {
        final api = _cliente(
          (_) async => http.Response('<html>Bad Gateway</html>', 502),
        );
        await expectLater(
          api.obtenerRiesgo(),
          throwsA(
            isA<ErrorServidor>()
                .having((e) => e.codigo, 'codigo', 502)
                .having(
                  (e) => e.mensaje,
                  'mensaje',
                  'Error del servidor (código 502).',
                ),
          ),
        );
      },
    );

    test('422 de validación: toma el msg del primer error', () async {
      final api = _cliente(
        (_) async => respuestaJson({
          'detail': [
            {
              'loc': ['query', 'q'],
              'msg': 'String should have at least 1 character',
            },
          ],
        }, 422),
      );
      await expectLater(
        api.buscarProductos(texto: 'x'),
        throwsA(
          isA<ErrorServidor>().having(
            (e) => e.mensaje,
            'mensaje',
            'String should have at least 1 character',
          ),
        ),
      );
    });

    test('respuesta 200 con formato inesperado: ErrorServidor', () async {
      final api = _cliente((_) async => respuestaJson({'otra': 'cosa'}));
      await expectLater(api.obtenerRiesgo(), throwsA(isA<ErrorServidor>()));
    });
  });

  test('admite URL base con barra final', () async {
    final solicitudes = <http.Request>[];
    final api = ClienteApi(
      cliente: MockClient((s) async {
        solicitudes.add(s);
        return respuestaJson({'estado': 'ok', 'base_datos': 'ok'});
      }),
      urlBase: '$_url/',
    );
    final salud = await api.obtenerSalud();
    expect(solicitudes.single.url.toString(), '$_url/salud');
    expect(salud.ok, isTrue);
  });
}

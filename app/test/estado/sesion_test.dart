import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:vigiamerma/estado/sesion.dart';
import 'package:vigiamerma/servicios/almacen_sesion.dart';

import '../apoyo.dart';
import '../respuestas_api.dart';

/// Respuesta de `/auth/yo` con el rol cambiado, para ver que se actualiza.
final _yoJefatura = {
  ...(jsonLogin['usuario'] as Map<String, dynamic>),
  'rol': 'jefatura',
};

void main() {
  group('Restaurar al abrir la app', () {
    test('sin sesión guardada queda sin sesión', () async {
      final sesion = sesionDePrueba((_) async => throw StateError('sin red'));
      expect(sesion.estado, EstadoSesion.restaurando);

      await sesion.restaurar();

      expect(sesion.estado, EstadoSesion.sinSesion);
      expect(sesion.usuario, isNull);
    });

    test('con token vigente queda activa y lo confirma con /auth/yo', () async {
      final solicitudes = <http.Request>[];
      final almacen = AlmacenSesionEnMemoria(sesionGuardada());
      final sesion = sesionDePrueba(
        (_) async => respuestaJson(_yoJefatura),
        almacen: almacen,
        solicitudes: solicitudes,
      );

      await sesion.restaurar();

      // Queda activa de inmediato, con los datos guardados.
      expect(sesion.estado, EstadoSesion.activa);
      expect(sesion.api.token, 'guardado');
      expect(sesion.usuario!.rol, 'administrador');

      await sesion.validacion;
      expect(solicitudes.single.url.path, '/auth/yo');
      expect(solicitudes.single.headers['authorization'], 'Bearer guardado');
      expect(sesion.usuario!.rol, 'jefatura');
      expect(almacen.guardada!.usuario.rol, 'jefatura');
    });

    test('con token vencido lo borra y pide iniciar sesión', () async {
      final almacen = AlmacenSesionEnMemoria(
        sesionGuardada(vigencia: const Duration(minutes: -1)),
      );
      final sesion = sesionDePrueba(
        (_) async => throw StateError('no debe llamar a la API'),
        almacen: almacen,
      );

      await sesion.restaurar();

      expect(sesion.estado, EstadoSesion.sinSesion);
      expect(sesion.mensaje, Sesion.mensajeExpirada);
      expect(almacen.guardada, isNull);
    });

    test('sin conexión mantiene la sesión guardada', () async {
      final sesion = sesionDePrueba(
        (_) async => throw http.ClientException('sin red'),
        almacen: AlmacenSesionEnMemoria(sesionGuardada()),
      );

      await sesion.restaurar();
      await sesion.validacion;

      expect(sesion.estado, EstadoSesion.activa);
      expect(sesion.usuario!.nombre, 'Oscar Acevedo');
    });

    test('RNF-01: si /auth/yo responde 401 cierra la sesión', () async {
      final almacen = AlmacenSesionEnMemoria(sesionGuardada());
      final sesion = sesionDePrueba(
        (_) async => respuestaJson({'detail': 'Sesión no válida'}, 401),
        almacen: almacen,
      );

      await sesion.restaurar();
      await sesion.validacion;

      expect(sesion.estado, EstadoSesion.sinSesion);
      expect(sesion.mensaje, Sesion.mensajeExpirada);
      expect(sesion.api.token, isNull);
      expect(almacen.guardada, isNull);
    });
  });

  group('Iniciar y cerrar sesión', () {
    test('RF-01: iniciar sesión guarda token, usuario y vencimiento', () async {
      final almacen = AlmacenSesionEnMemoria();
      final sesion = sesionDePrueba(
        (_) async => respuestaJson(jsonLogin),
        almacen: almacen,
      );
      await sesion.restaurar();

      await sesion.iniciarSesion('oscar', 'clave');

      expect(sesion.estado, EstadoSesion.activa);
      expect(sesion.usuario!.nombre, 'Oscar Acevedo');
      expect(almacen.guardada!.token, 'eyJ.prueba');
      expect(
        almacen.guardada!.expiraEn,
        ahoraPrueba.add(const Duration(hours: 8)),
      );
    });

    test('RF-01: con credenciales incorrectas sigue sin sesión', () async {
      final almacen = AlmacenSesionEnMemoria();
      final sesion = sesionDePrueba(
        (_) async =>
            respuestaJson({'detail': 'Usuario o contraseña incorrectos'}, 401),
        almacen: almacen,
      );
      await sesion.restaurar();

      await expectLater(sesion.iniciarSesion('oscar', 'mala'), throwsException);

      expect(sesion.estado, EstadoSesion.sinSesion);
      expect(sesion.mensaje, isNull); // no es "sesión expirada"
      expect(almacen.guardada, isNull);
    });

    test('cerrar sesión borra el token en memoria y guardado', () async {
      final almacen = AlmacenSesionEnMemoria(sesionGuardada());
      final sesion = sesionDePrueba(
        (_) async => respuestaJson(_yoJefatura),
        almacen: almacen,
      );
      await sesion.restaurar();
      await sesion.validacion;

      await sesion.cerrarSesion();

      expect(sesion.estado, EstadoSesion.sinSesion);
      expect(sesion.usuario, isNull);
      expect(sesion.api.token, isNull);
      expect(sesion.mensaje, isNull);
      expect(almacen.guardada, isNull);
    });

    test(
      'RNF-01: un 401 en cualquier ruta protegida cierra la sesión',
      () async {
        final almacen = AlmacenSesionEnMemoria();
        final sesion = sesionDePrueba(
          (s) async => s.url.path == '/auth/login'
              ? respuestaJson(jsonLogin)
              : respuestaJson({'detail': 'Sesión no válida'}, 401),
          almacen: almacen,
        );
        await sesion.restaurar();
        await sesion.iniciarSesion('oscar', 'clave');

        await expectLater(sesion.api.obtenerRiesgo(), throwsException);
        await Future<void>.delayed(Duration.zero);

        expect(sesion.estado, EstadoSesion.sinSesion);
        expect(sesion.mensaje, Sesion.mensajeExpirada);
        expect(almacen.guardada, isNull);
      },
    );
  });

  group('Borrado de datos locales (alCerrar)', () {
    test('RNF-01: se ejecuta al cerrar sesión', () async {
      var borrados = 0;
      final sesion = sesionDePrueba(
        apiFalsa(),
        almacen: AlmacenSesionEnMemoria(sesionGuardada()),
        alCerrar: () async => borrados++,
      );
      await sesion.restaurar();
      expect(borrados, 0);

      await sesion.cerrarSesion();

      expect(borrados, 1);
    });

    test(
      'RNF-01: se ejecuta al abrir la app sin sesión o con ella vencida',
      () async {
        var borrados = 0;
        Future<void> borrar() async => borrados++;

        await sesionDePrueba(apiFalsa(), alCerrar: borrar).restaurar();
        expect(borrados, 1);

        await sesionDePrueba(
          apiFalsa(),
          almacen: AlmacenSesionEnMemoria(
            sesionGuardada(vigencia: const Duration(minutes: -1)),
          ),
          alCerrar: borrar,
        ).restaurar();
        expect(borrados, 2);
      },
    );
  });

  group('Áreas del usuario (RF-37, RF-38)', () {
    test('RF-37: /auth/yo trae las áreas nuevas y se guardan', () async {
      final almacen = AlmacenSesionEnMemoria(
        sesionGuardada(usuario: jsonUsuarioSinAreas),
      );
      final sesion = sesionDePrueba(
        (_) async => respuestaJson({
          ...jsonUsuarioSinAreas,
          'areas': [jsonAreaCarnes],
        }),
        almacen: almacen,
      );
      await sesion.restaurar();
      expect(sesion.sinAreas, isTrue);

      await sesion.validacion;

      expect(sesion.sinAreas, isFalse);
      expect(sesion.usuario!.areas.single.nombre, 'Carnes');
      expect(almacen.guardada!.usuario.areas.single.codigo, 'carnes');
    });

    test('RF-38: sinAreas solo vale para el operativo', () async {
      final jefa = sesionDePrueba(
        apiFalsa(usuario: jsonUsuarioJefa),
        almacen: AlmacenSesionEnMemoria(
          sesionGuardada(usuario: jsonUsuarioJefa),
        ),
      );
      await jefa.restaurar();
      expect(jefa.usuario!.areas, isEmpty);
      expect(jefa.sinAreas, isFalse);
    });

    test('RF-37: actualizarUsuario cambia y guarda solo al mismo usuario', () async {
      final almacen = AlmacenSesionEnMemoria(
        sesionGuardada(usuario: jsonUsuarioJefa),
      );
      final sesion = sesionDePrueba(
        apiFalsa(usuario: jsonUsuarioJefa),
        almacen: almacen,
      );
      await sesion.restaurar();
      await sesion.validacion;
      var avisos = 0;
      sesion.addListener(() => avisos++);

      // Otro usuario: no cambia nada.
      sesion.actualizarUsuario(usuarioDe(jsonUsuarioCarnes));
      expect(sesion.usuario!.username, 'jefa');
      expect(avisos, 0);

      sesion.actualizarUsuario(
        usuarioDe({...jsonUsuarioJefa, 'areas': [jsonAreaLacteos]}),
      );
      await Future<void>.delayed(Duration.zero);
      expect(sesion.usuario!.areas.single.nombre, 'Lácteos');
      expect(avisos, 1);
      expect(almacen.guardada!.usuario.areas.single.codigo, 'lacteos');
      expect(almacen.guardada!.token, 'guardado');
    });

    test('RF-39: avisarCambioAlertas sube la versión', () {
      final sesion = sesionDePrueba(apiFalsa());
      final antes = sesion.versionAlertas;
      sesion.avisarCambioAlertas();
      expect(sesion.versionAlertas, antes + 1);
    });
  });

  test('AlmacenSesionSeguro guarda, lee y borra la sesión', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final almacen = AlmacenSesionSeguro();

    expect(await almacen.leer(), isNull);

    await almacen.guardar(sesionGuardada(token: 'abc'));
    final leida = await almacen.leer();
    expect(leida!.token, 'abc');
    expect(leida.usuario.nombre, 'Oscar Acevedo');
    expect(leida.expiraEn, ahoraPrueba.add(const Duration(hours: 4)));

    await almacen.borrar();
    expect(await almacen.leer(), isNull);
  });

  test('AlmacenSesionSeguro descarta datos dañados', () async {
    FlutterSecureStorage.setMockInitialValues({
      'token': 'abc',
      'usuario': 'no es JSON',
      'expira_en': '2026-11-12T10:00:00Z',
    });
    final almacen = AlmacenSesionSeguro();

    expect(await almacen.leer(), isNull);
    expect(await const FlutterSecureStorage().read(key: 'token'), isNull);
  });
}

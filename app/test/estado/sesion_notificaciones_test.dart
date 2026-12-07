// La sesión mantiene las suscripciones a los temas de las áreas (RF-40).

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../apoyo.dart';
import '../respuestas_api.dart';

/// API que inicia sesión como [usuario] y responde `/auth/yo` con [yo].
Future<http.Response> Function(http.Request) _api(
  Map<String, dynamic> usuario, {
  Map<String, dynamic>? yo,
}) =>
    (s) async => s.url.path == '/auth/yo'
    ? respuestaJson(yo ?? usuario)
    : respuestaJson({...jsonLogin, 'usuario': usuario});

void main() {
  test(
    'RF-40: el operativo se suscribe al iniciar sesión y se desuscribe al cerrarla',
    () async {
      final n = NotificacionesFalsas();
      final sesion = sesionDePrueba(_api(jsonUsuarioCarnes), notificaciones: n);
      await sesion.restaurar();
      await sesion.iniciarSesion('carnes', 'clave');
      await pumpEventQueue();
      expect(n.suscritos, {'area_carnes'});

      await sesion.cerrarSesion();
      await pumpEventQueue();
      expect(n.suscritos, isEmpty);
    },
  );

  test('RF-40: jefatura y administrador no se suscriben', () async {
    for (final usuario in [jsonUsuarioJefa, jsonLogin['usuario']]) {
      final n = NotificacionesFalsas();
      final sesion = sesionDePrueba(
        _api(usuario as Map<String, dynamic>),
        notificaciones: n,
      );
      await sesion.restaurar();
      await sesion.iniciarSesion('usuario', 'clave');
      await pumpEventQueue();
      expect(n.llamadas, isEmpty);
    }
  });

  test(
    'RF-40: al abrir la app, si le cambiaron las áreas, cambia los temas',
    () async {
      final n = NotificacionesFalsas();
      final sesion = sesionDePrueba(
        _api(
          jsonUsuarioCarnes,
          yo: {
            ...jsonUsuarioCarnes,
            'areas': [jsonAreaLacteos],
          },
        ),
        almacen: AlmacenSesionEnMemoria(
          sesionGuardada(usuario: jsonUsuarioCarnes),
        ),
        notificaciones: n,
      );
      await sesion.restaurar();
      await sesion.validacion;
      await pumpEventQueue();
      expect(n.suscritos, {'area_lacteos'});
      expect(n.llamadas, ['+area_carnes', '-area_carnes', '+area_lacteos']);
    },
  );

  test('RF-40: si la sesión guardada venció, se desuscribe', () async {
    final n = NotificacionesFalsas();
    await n.sincronizarTemas(usuarioDe(jsonUsuarioCarnes));
    final sesion = sesionDePrueba(
      (_) async => throw StateError('no debe llamar a la API'),
      almacen: AlmacenSesionEnMemoria(
        sesionGuardada(
          usuario: jsonUsuarioCarnes,
          vigencia: const Duration(minutes: -1),
        ),
      ),
      notificaciones: n,
    );
    await sesion.restaurar();
    await pumpEventQueue();
    expect(n.suscritos, isEmpty);
  });

  test('RF-40: si la sesión se cierra por un 401, se desuscribe', () async {
    final n = NotificacionesFalsas();
    final sesion = sesionDePrueba(
      (s) async => s.url.path == '/auth/login'
          ? respuestaJson({...jsonLogin, 'usuario': jsonUsuarioCarnes})
          : respuestaJson({'detail': 'Token vencido'}, 401),
      notificaciones: n,
    );
    await sesion.restaurar();
    await sesion.iniciarSesion('carnes', 'clave');
    await pumpEventQueue();
    expect(n.suscritos, {'area_carnes'});

    await expectLater(sesion.api.obtenerUsuarioActual(), throwsA(anything));
    await pumpEventQueue();
    expect(sesion.activa, isFalse);
    expect(n.suscritos, isEmpty);
  });
}

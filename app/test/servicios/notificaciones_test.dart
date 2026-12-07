// Notificaciones push por área (RF-40): temas y suscripciones. Nunca se
// llama a Firebase: se usa NotificacionesFalsas.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vigiamerma/servicios/notificaciones.dart';

import '../apoyo.dart';
import '../respuestas_api.dart';

/// Operativo de Lácteos y Frutas y verduras.
final _operativoDosAreas = usuarioDe({
  ...jsonUsuarioCarnes,
  'areas': [jsonAreaLacteos, jsonAreaFrutas],
});

void main() {
  group('Temas por área (RF-40)', () {
    test('RF-40: el tema corresponde al código del área', () {
      expect(ServicioNotificaciones.temaDeArea('carnes'), 'area_carnes');
      expect(
        ServicioNotificaciones.temaDeArea('frutas_verduras'),
        'area_frutas_verduras',
      );
    });

    test('RF-40: el operativo tiene un tema por cada una de sus áreas', () {
      expect(ServicioNotificaciones.temasDe(usuarioDe(jsonUsuarioCarnes)), {
        'area_carnes',
      });
      expect(ServicioNotificaciones.temasDe(_operativoDosAreas), {
        'area_lacteos',
        'area_frutas_verduras',
      });
      expect(
        ServicioNotificaciones.temasDe(usuarioDe(jsonUsuarioSinAreas)),
        isEmpty,
      );
    });

    test('RF-40: jefatura, administrador y sin sesión no tienen temas', () {
      expect(
        ServicioNotificaciones.temasDe(usuarioDe(jsonUsuarioJefa)),
        isEmpty,
      );
      expect(ServicioNotificaciones.temasDe(usuarioPrueba), isEmpty);
      expect(ServicioNotificaciones.temasDe(null), isEmpty);
    });
  });

  group('Sincronizar las suscripciones (RF-40)', () {
    test('RF-40: suscribe a las áreas y desuscribe las que ya no tiene', () async {
      final n = NotificacionesFalsas();

      await n.sincronizarTemas(usuarioDe(jsonUsuarioCarnes));
      expect(n.suscritos, {'area_carnes'});

      await n.sincronizarTemas(_operativoDosAreas);
      expect(n.suscritos, {'area_lacteos', 'area_frutas_verduras'});
      expect(n.llamadas, contains('-area_carnes'));

      // Sin cambios no vuelve a llamar a Firebase.
      final antes = n.llamadas.length;
      await n.sincronizarTemas(_operativoDosAreas);
      expect(n.llamadas.length, antes);

      await n.sincronizarTemas(null);
      expect(n.suscritos, isEmpty);
    });

    test('RF-40: si falla (sin conexión), reintenta en la próxima', () async {
      final n = NotificacionesFalsas()..falla = true;
      await n.sincronizarTemas(usuarioDe(jsonUsuarioCarnes));
      expect(n.suscritos, isEmpty);

      n.falla = false;
      await n.sincronizarTemas(usuarioDe(jsonUsuarioCarnes));
      expect(n.suscritos, {'area_carnes'});
    });

    test('RF-40: recuerda los temas en el teléfono entre aperturas', () async {
      SharedPreferences.setMockInitialValues({});
      final primera = NotificacionesFalsas(almacen: AlmacenTemasPreferencias());
      await primera.sincronizarTemas(usuarioDe(jsonUsuarioCarnes));

      // Otra apertura de la app, con otro usuario: desuscribe lo anterior.
      final segunda = NotificacionesFalsas(almacen: AlmacenTemasPreferencias());
      await segunda.sincronizarTemas(usuarioDe(jsonUsuarioJefa));
      expect(segunda.llamadas, ['-area_carnes']);
      expect(await AlmacenTemasPreferencias().leer(), isEmpty);
    });

    test('RF-40: las llamadas se hacen en orden', () async {
      final n = NotificacionesFalsas();
      final a = n.sincronizarTemas(usuarioDe(jsonUsuarioCarnes));
      final b = n.sincronizarTemas(null);
      await Future.wait([a, b]);
      expect(n.llamadas, ['+area_carnes', '-area_carnes']);
      expect(n.suscritos, isEmpty);
    });
  });

  test('RF-40: el texto del aviso junta título y cuerpo', () {
    const aviso = AvisoPush(
      titulo: 'Nueva instrucción: Retirar',
      cuerpo: 'Yogur control · Lácteos',
    );
    expect(aviso.texto, 'Nueva instrucción: Retirar\nYogur control · Lácteos');
    expect(const AvisoPush().texto, isEmpty);
  });
}

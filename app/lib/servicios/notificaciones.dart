import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../modelos/usuario.dart';

/// Notificación push recibida, sin depender de los tipos de Firebase.
class AvisoPush {
  const AvisoPush({this.titulo, this.cuerpo, this.datos = const {}});

  final String? titulo;
  final String? cuerpo;

  /// Datos que agregan la API y el ETL: `pestana` (`alertas`) y `tipo`
  /// (`instruccion`, `riesgo_alto` o `aviso`).
  final Map<String, String> datos;

  /// Texto para mostrarlo dentro de la app: el título y el cuerpo.
  String get texto =>
      [titulo, cuerpo].where((t) => t != null && t.isNotEmpty).join('\n');
}

/// Dónde se recuerdan los temas a los que está suscrito el teléfono, para
/// poder desuscribirlo cuando cambian las áreas o se cierra la sesión.
abstract class AlmacenTemas {
  Future<Set<String>> leer();
  Future<void> guardar(Set<String> temas);
}

class AlmacenTemasPreferencias implements AlmacenTemas {
  static const _clave = 'temas_notificaciones';

  @override
  Future<Set<String>> leer() async =>
      (await SharedPreferences.getInstance()).getStringList(_clave)?.toSet() ??
      {};

  @override
  Future<void> guardar(Set<String> temas) async =>
      (await SharedPreferences.getInstance()).setStringList(
        _clave,
        temas.toList()..sort(),
      );
}

class AlmacenTemasEnMemoria implements AlmacenTemas {
  Set<String> temas = {};

  @override
  Future<Set<String>> leer() async => {...temas};

  @override
  Future<void> guardar(Set<String> temas) async => this.temas = {...temas};
}

/// Notificaciones push de las alertas por área (RF-40).
///
/// Cada usuario operativo se suscribe al tema de cada una de sus áreas
/// (`area_lacteos`, `area_carnes`, ...); la API y el ETL envían a esos temas.
/// La jefatura y el administrador no se suscriben. Al cerrar la sesión o al
/// cambiar las áreas se desuscribe de los temas que ya no corresponden.
///
/// Ningún error de este servicio afecta al resto de la app: si Firebase no
/// está disponible, simplemente no llegan notificaciones.
abstract class ServicioNotificaciones {
  ServicioNotificaciones({AlmacenTemas? almacen})
    : _almacen = almacen ?? AlmacenTemasPreferencias();

  final AlmacenTemas _almacen;
  Future<void> _cola = Future.value();

  /// Tema de FCM de un área, el mismo que usan la API y el ETL.
  static String temaDeArea(String codigo) => 'area_$codigo';

  /// Temas que corresponden al [usuario]: los de sus áreas si es operativo;
  /// ninguno si es jefatura, administrador o no hay sesión.
  static Set<String> temasDe(Usuario? usuario) =>
      usuario == null || !usuario.esOperativo
      ? {}
      : {for (final area in usuario.areas) temaDeArea(area.codigo)};

  @protected
  Future<void> suscribir(String tema);

  @protected
  Future<void> desuscribir(String tema);

  /// Pide el permiso para mostrar notificaciones (Android 13 o superior).
  /// Si el usuario lo rechaza, la app funciona igual.
  Future<void> pedirPermiso();

  /// Notificaciones que llegan con la app abierta: Android no las muestra,
  /// así que la app muestra un aviso propio.
  Stream<AvisoPush> get recibidas;

  /// Notificaciones que el usuario tocó con la app en segundo plano.
  Stream<AvisoPush> get abiertas;

  /// La notificación que abrió la app cuando estaba cerrada, si la hay. Se
  /// entrega una sola vez.
  AvisoPush? tomarAperturaInicial();

  /// Deja el teléfono suscrito exactamente a los temas de [usuario] (ninguno
  /// si es `null`). Las llamadas se hacen en orden, una tras otra.
  Future<void> sincronizarTemas(Usuario? usuario) {
    final deseados = temasDe(usuario);
    return _cola = _cola.then((_) => _sincronizar(deseados));
  }

  Future<void> _sincronizar(Set<String> deseados) async {
    try {
      final actuales = await _almacen.leer();
      final quedan = {...actuales};
      for (final tema in actuales.difference(deseados)) {
        try {
          await desuscribir(tema);
          quedan.remove(tema);
        } catch (_) {
          // Se reintenta en la próxima sincronización.
        }
      }
      for (final tema in deseados.difference(actuales)) {
        try {
          await suscribir(tema);
          quedan.add(tema);
        } catch (_) {
          // Sin conexión, por ejemplo: se reintenta en la próxima.
        }
      }
      await _almacen.guardar(quedan);
    } catch (_) {
      // Si falla el almacenamiento, la app sigue funcionando.
    }
  }
}

/// Servicio sin notificaciones: cuando Firebase no se pudo iniciar, y en las
/// pruebas que no las usan.
class NotificacionesInactivas extends ServicioNotificaciones {
  NotificacionesInactivas() : super(almacen: AlmacenTemasEnMemoria());

  @override
  Future<void> suscribir(String tema) async {}

  @override
  Future<void> desuscribir(String tema) async {}

  @override
  Future<void> pedirPermiso() async {}

  @override
  Stream<AvisoPush> get recibidas => const Stream.empty();

  @override
  Stream<AvisoPush> get abiertas => const Stream.empty();

  @override
  AvisoPush? tomarAperturaInicial() => null;
}

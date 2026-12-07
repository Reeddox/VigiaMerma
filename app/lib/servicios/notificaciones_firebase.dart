import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'notificaciones.dart';

/// Notificaciones push con Firebase Cloud Messaging (RF-40).
///
/// Se configura con `android/app/google-services.json`. Las pruebas usan
/// otra implementación de [ServicioNotificaciones] y nunca llaman a Firebase.
class NotificacionesFirebase extends ServicioNotificaciones {
  NotificacionesFirebase._(this._mensajeria, this._inicial);

  final FirebaseMessaging _mensajeria;
  AvisoPush? _inicial;

  /// Inicia Firebase. Si no se puede (sin Google Play Services, por
  /// ejemplo), devuelve un servicio inactivo y la app funciona igual.
  static Future<ServicioNotificaciones> iniciar() async {
    try {
      await Firebase.initializeApp();
      final mensajeria = FirebaseMessaging.instance;
      final inicial = await mensajeria.getInitialMessage();
      return NotificacionesFirebase._(
        mensajeria,
        inicial == null ? null : _aviso(inicial),
      );
    } catch (_) {
      return NotificacionesInactivas();
    }
  }

  static AvisoPush _aviso(RemoteMessage m) => AvisoPush(
    titulo: m.notification?.title,
    cuerpo: m.notification?.body,
    datos: {for (final e in m.data.entries) e.key: '${e.value}'},
  );

  @override
  Future<void> suscribir(String tema) => _mensajeria.subscribeToTopic(tema);

  @override
  Future<void> desuscribir(String tema) =>
      _mensajeria.unsubscribeFromTopic(tema);

  @override
  Future<void> pedirPermiso() async {
    try {
      await _mensajeria.requestPermission();
    } catch (_) {
      // Si se rechaza o falla, la app funciona igual, sin notificaciones.
    }
  }

  @override
  Stream<AvisoPush> get recibidas => FirebaseMessaging.onMessage.map(_aviso);

  @override
  Stream<AvisoPush> get abiertas =>
      FirebaseMessaging.onMessageOpenedApp.map(_aviso);

  @override
  AvisoPush? tomarAperturaInicial() {
    final aviso = _inicial;
    _inicial = null;
    return aviso;
  }
}

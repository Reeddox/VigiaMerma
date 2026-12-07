import 'dart:async';

import 'package:flutter/foundation.dart';

import '../modelos/usuario.dart';
import '../servicios/almacen_sesion.dart';
import '../servicios/cliente_api.dart';
import '../servicios/errores_api.dart';
import '../servicios/notificaciones.dart';

enum EstadoSesion {
  /// Al abrir la app, mientras se lee la sesión guardada.
  restaurando,

  /// No hay sesión: se muestra el inicio de sesión.
  sinSesion,

  /// Hay sesión: se puede usar la app.
  activa,
}

/// Sesión del usuario: quién es, su token y si sigue vigente.
///
/// Las pantallas la escuchan con `ListenableBuilder`; cada cambio de [estado]
/// llama a `notifyListeners`.
///
/// Cada vez que cambia el usuario (al iniciar, restaurar o cerrar la sesión,
/// o si le cambian las áreas) deja el teléfono suscrito a los temas de
/// notificaciones que le corresponden (RF-40).
class Sesion extends ChangeNotifier {
  Sesion({
    required this.api,
    required this._almacen,
    this.alCerrar,
    this.notificaciones,
    DateTime Function()? reloj,
  }) : _reloj = reloj ?? DateTime.now {
    // Si una ruta protegida responde 401, la sesión se cierra sola.
    api.alNoAutorizado = _alNoAutorizado;
  }

  static const mensajeExpirada = 'Tu sesión expiró. Inicia sesión nuevamente.';

  /// Aviso para un operativo sin áreas, que recibe el listado y las alertas
  /// vacíos (RF-38).
  static const mensajeSinAreas =
      'No tienes áreas asignadas. Pídeselas a tu jefatura.';

  final ClienteApi api;
  final AlmacenSesion _almacen;
  final DateTime Function() _reloj;

  /// Se ejecuta al cerrar sesión, para borrar los datos guardados en el
  /// teléfono (la copia local del listado).
  final Future<void> Function()? alCerrar;

  /// Notificaciones push (RF-40). `null` en las pruebas que no las usan.
  final ServicioNotificaciones? notificaciones;

  EstadoSesion _estado = EstadoSesion.restaurando;
  Usuario? _usuario;
  DateTime? _expiraEn;
  String? _mensaje;
  Future<void>? _validacion;
  int _versionAlertas = 0;

  EstadoSesion get estado => _estado;
  bool get activa => _estado == EstadoSesion.activa;

  /// Usuario de la sesión; `null` si no hay sesión.
  Usuario? get usuario => _usuario;

  /// Motivo del último cierre automático (por ejemplo, sesión expirada), para
  /// mostrarlo en el inicio de sesión.
  String? get mensaje => _mensaje;

  /// `true` si el usuario es operativo y no tiene áreas asignadas.
  bool get sinAreas => _usuario?.sinAreas ?? false;

  /// Aumenta cada vez que alguna pantalla cambia las alertas en el servidor
  /// (por ejemplo, al enviar una desde el detalle). La pestaña de alertas la
  /// compara con la versión que cargó para saber si debe recargarse.
  int get versionAlertas => _versionAlertas;

  /// Avisa que las alertas del servidor cambiaron. No llama a
  /// `notifyListeners`: la pestaña de alertas lo revisa al volver a mostrarse.
  void avisarCambioAlertas() => _versionAlertas++;

  /// Reemplaza los datos del usuario de la sesión si [usuario] es el mismo
  /// (por ejemplo, cuando la jefatura cambia sus propias áreas).
  void actualizarUsuario(Usuario usuario) {
    final actual = _usuario;
    final token = api.token;
    if (!activa || actual == null || token == null) return;
    if (actual.usuarioId != usuario.usuarioId) return;
    _usuario = usuario;
    notifyListeners();
    _sincronizarTemas();
    unawaited(_guardar(token));
  }

  /// Validación en segundo plano que lanza [restaurar]. Solo para pruebas.
  @visibleForTesting
  Future<void>? get validacion => _validacion;

  /// Lee la sesión guardada al abrir la app.
  ///
  /// Si el token sigue vigente, la sesión queda activa de inmediato (sin
  /// esperar a la red) y se confirma con la API en segundo plano.
  Future<void> restaurar() async {
    final guardada = await _almacen.leer();
    if (guardada == null) {
      // Sin sesión no debe quedar ningún dato guardado (RNF-01).
      await alCerrar?.call();
      _cambiar(EstadoSesion.sinSesion);
      return;
    }
    if (!guardada.expiraEn.isAfter(_reloj())) {
      await _almacen.borrar();
      await alCerrar?.call();
      _mensaje = mensajeExpirada;
      _cambiar(EstadoSesion.sinSesion);
      return;
    }
    api.token = guardada.token;
    _usuario = guardada.usuario;
    _expiraEn = guardada.expiraEn;
    _cambiar(EstadoSesion.activa);
    _validacion = _validar(guardada.token);
  }

  /// Confirma el token con `GET /auth/yo` y actualiza los datos del usuario
  /// (por ejemplo, si le cambiaron el rol).
  Future<void> _validar(String token) async {
    try {
      final usuario = await api.obtenerUsuarioActual();
      // Si mientras tanto se cerró la sesión o cambió el token, no hacer nada.
      if (!activa || api.token != token) return;
      _usuario = usuario;
      notifyListeners();
      _sincronizarTemas();
      await _guardar(token);
    } on ErrorApi {
      // 401: ya lo cerró _alNoAutorizado. Sin conexión o error del servidor:
      // se mantiene la sesión, para poder ver la copia local.
    }
  }

  /// Inicia sesión. Si falla, lanza el [ErrorApi] para que la pantalla
  /// muestre el mensaje.
  Future<void> iniciarSesion(String usuario, String contrasena) async {
    final respuesta = await api.iniciarSesion(usuario, contrasena);
    _usuario = respuesta.usuario;
    _expiraEn = _reloj().add(respuesta.expiraEn);
    _mensaje = null;
    await _guardar(respuesta.token);
    _cambiar(EstadoSesion.activa);
  }

  /// Cierra la sesión y borra el token guardado.
  Future<void> cerrarSesion({String? motivo}) async {
    api.token = null;
    _usuario = null;
    _expiraEn = null;
    _mensaje = motivo;
    _cambiar(EstadoSesion.sinSesion);
    await _almacen.borrar();
    await alCerrar?.call();
  }

  /// Borra el motivo del último cierre (al volver a intentar ingresar).
  void limpiarMensaje() {
    if (_mensaje == null) return;
    _mensaje = null;
    notifyListeners();
  }

  void _alNoAutorizado() {
    if (activa) unawaited(cerrarSesion(motivo: mensajeExpirada));
  }

  Future<void> _guardar(String token) async {
    try {
      await _almacen.guardar(
        SesionGuardada(token: token, usuario: _usuario!, expiraEn: _expiraEn!),
      );
    } catch (_) {
      // Si el almacén falla, la sesión sigue en memoria; solo habrá que
      // volver a ingresar la próxima vez que se abra la app.
    }
  }

  void _cambiar(EstadoSesion nuevo) {
    _estado = nuevo;
    notifyListeners();
    _sincronizarTemas();
  }

  /// Suscribe a los temas de las áreas del usuario operativo, o desuscribe
  /// de todos si no hay sesión (RF-40). No espera ni falla: las
  /// notificaciones nunca bloquean la app.
  void _sincronizarTemas() {
    final servicio = notificaciones;
    if (servicio == null) return;
    unawaited(servicio.sincronizarTemas(activa ? _usuario : null));
  }
}

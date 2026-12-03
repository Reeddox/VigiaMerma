import 'area.dart';
import 'json.dart';

/// Usuario de la app, tal como lo entrega la API.
class Usuario {
  const Usuario({
    required this.usuarioId,
    required this.username,
    required this.nombre,
    required this.rol,
    this.email,
    this.activo = true,
    this.areas = const [],
  });

  final int usuarioId;
  final String username;
  final String nombre;
  final String? email;

  /// `operativo`, `jefatura` o `administrador`.
  final String rol;
  final bool activo;

  /// Áreas asignadas (RF-37). El rol operativo solo ve los productos y las
  /// alertas de estas áreas; la jefatura y el administrador ven todo.
  final List<Area> areas;

  /// Rol con mayúscula inicial, para mostrarlo.
  String get rolLegible =>
      rol.isEmpty ? rol : rol[0].toUpperCase() + rol.substring(1);

  bool get esOperativo => rol == 'operativo';

  /// Jefatura y administrador: envían alertas y asignan áreas.
  bool get puedeGestionar => rol == 'jefatura' || rol == 'administrador';

  /// Operativo sin áreas: la API le entrega el listado y las alertas vacíos.
  bool get sinAreas => esOperativo && areas.isEmpty;

  /// Las áreas para mostrarlas: `Carnes, Lácteos`. Si tiene las
  /// [totalAreas] existentes, `Todas las áreas`. Sin áreas, la jefatura y el
  /// administrador igual ven todo.
  String textoAreas({int? totalAreas}) {
    if (areas.isEmpty) {
      return puedeGestionar ? 'Ve todas las áreas' : 'Sin áreas asignadas';
    }
    if (totalAreas != null && areas.length >= totalAreas) {
      return 'Todas las áreas';
    }
    return areas.map((a) => a.nombre).join(', ');
  }

  factory Usuario.desdeJson(Map<String, dynamic> json) => Usuario(
    usuarioId: json['usuario_id'] as int,
    username: json['username'] as String,
    nombre: json['nombre'] as String,
    email: json['email'] as String?,
    rol: json['rol'] as String,
    activo: json['activo'] as bool? ?? true,
    // Las sesiones guardadas antes de que existieran las áreas no las traen.
    areas: json['areas'] == null
        ? const []
        : leerLista(json['areas'], Area.desdeJson),
  );

  Map<String, dynamic> aJson() => {
    'usuario_id': usuarioId,
    'username': username,
    'nombre': nombre,
    'email': email,
    'rol': rol,
    'activo': activo,
    'areas': [for (final a in areas) a.aJson()],
  };
}

/// Respuesta de `POST /auth/login`.
class RespuestaLogin {
  const RespuestaLogin({
    required this.token,
    required this.expiraEn,
    required this.usuario,
  });

  /// Token JWT que se envía como `Authorization: Bearer <token>`.
  final String token;

  /// Tiempo de validez del token.
  final Duration expiraEn;
  final Usuario usuario;

  factory RespuestaLogin.desdeJson(Map<String, dynamic> json) => RespuestaLogin(
    token: json['access_token'] as String,
    expiraEn: Duration(seconds: json['expira_en'] as int),
    usuario: Usuario.desdeJson(json['usuario'] as Map<String, dynamic>),
  );
}

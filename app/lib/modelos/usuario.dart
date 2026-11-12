/// Usuario de la app, tal como lo entrega la API.
class Usuario {
  const Usuario({
    required this.usuarioId,
    required this.username,
    required this.nombre,
    required this.rol,
    this.email,
    this.activo = true,
  });

  final int usuarioId;
  final String username;
  final String nombre;
  final String? email;

  /// `operativo`, `jefatura` o `administrador`.
  final String rol;
  final bool activo;

  /// Rol con mayúscula inicial, para mostrarlo.
  String get rolLegible =>
      rol.isEmpty ? rol : rol[0].toUpperCase() + rol.substring(1);

  factory Usuario.desdeJson(Map<String, dynamic> json) => Usuario(
    usuarioId: json['usuario_id'] as int,
    username: json['username'] as String,
    nombre: json['nombre'] as String,
    email: json['email'] as String?,
    rol: json['rol'] as String,
    activo: json['activo'] as bool? ?? true,
  );

  Map<String, dynamic> aJson() => {
    'usuario_id': usuarioId,
    'username': username,
    'nombre': nombre,
    'email': email,
    'rol': rol,
    'activo': activo,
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

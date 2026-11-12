/// Errores que puede lanzar `ClienteApi`.
///
/// Son tres casos, porque la app reacciona distinto a cada uno:
/// - [ErrorSinConexion]: mostrar la copia local o pedir que reintente.
/// - [ErrorNoAutorizado]: volver al inicio de sesión.
/// - [ErrorServidor]: mostrar el mensaje (`detail`) que manda la API.
///
/// Al ser `sealed`, un `switch` sobre `ErrorApi` obliga a cubrir los tres.
library;

sealed class ErrorApi implements Exception {
  const ErrorApi(this.mensaje);

  /// Mensaje en español, listo para mostrarlo al usuario.
  final String mensaje;

  @override
  String toString() => '$runtimeType: $mensaje';
}

/// No se pudo llegar al servidor: sin Internet, error de red o se agotó el
/// tiempo de espera.
class ErrorSinConexion extends ErrorApi {
  const ErrorSinConexion({this.porTiempo = false})
    : super(
        porTiempo
            ? 'El servidor no respondió a tiempo. Intenta nuevamente.'
            : 'No hay conexión con el servidor. Revisa tu conexión a Internet.',
      );

  /// `true` si el error fue por superar el tiempo de espera.
  final bool porTiempo;
}

/// La API respondió 401: credenciales incorrectas o sesión expirada.
class ErrorNoAutorizado extends ErrorApi {
  const ErrorNoAutorizado([
    super.mensaje = 'Sesión no válida o expirada. Inicia sesión nuevamente.',
  ]);
}

/// La API respondió con otro error (4xx o 5xx), o con datos que la app no
/// entiende.
class ErrorServidor extends ErrorApi {
  const ErrorServidor(this.codigo, super.mensaje);

  /// Código HTTP de la respuesta (por ejemplo, 404 o 500).
  final int codigo;

  bool get noEncontrado => codigo == 404;
}

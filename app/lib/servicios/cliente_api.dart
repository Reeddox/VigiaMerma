import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../modelos/alerta.dart';
import '../modelos/area.dart';
import '../modelos/historial.dart';
import '../modelos/json.dart';
import '../modelos/listado_riesgo.dart';
import '../modelos/nivel_riesgo.dart';
import '../modelos/producto.dart';
import '../modelos/salud.dart';
import '../modelos/usuario.dart';
import 'errores_api.dart';

/// Cliente de la API de VigiaMerma.
///
/// Cada método hace una solicitud y devuelve el modelo ya decodificado. Si algo
/// falla, lanza un [ErrorApi] ([ErrorSinConexion], [ErrorNoAutorizado] o
/// [ErrorServidor]); nunca una excepción de `http` o de `dart:io`.
class ClienteApi {
  ClienteApi({
    http.Client? cliente,
    String urlBase = urlApi,
    this.tiempoEspera = tiempoEsperaApi,
    this.alNoAutorizado,
  }) : _http = cliente ?? http.Client(),
       _urlBase = urlBase.endsWith('/')
           ? urlBase.substring(0, urlBase.length - 1)
           : urlBase;

  final http.Client _http;
  final String _urlBase;

  /// Tiempo máximo que se espera cada respuesta.
  final Duration tiempoEspera;

  /// Token de la sesión. Lo fija [iniciarSesion]; también se puede asignar al
  /// recuperar una sesión guardada.
  String? token;

  /// Se llama cuando una ruta protegida responde 401 (sesión expirada), para
  /// que la app vuelva al inicio de sesión. No se llama si el 401 viene del
  /// propio inicio de sesión (credenciales incorrectas).
  void Function()? alNoAutorizado;

  // ---------------------------------------------------------------------------
  // Rutas
  // ---------------------------------------------------------------------------

  /// `POST /auth/login`. Si funciona, guarda el token en [token].
  Future<RespuestaLogin> iniciarSesion(
    String usuario,
    String contrasena,
  ) async {
    final respuesta = await _enviar(
      () => _http.post(
        _uri('/auth/login'),
        headers: const {'Accept': 'application/json'},
        // Con un Map, http lo envía como application/x-www-form-urlencoded.
        body: {'username': usuario, 'password': contrasena},
      ),
      convertir: (json) =>
          RespuestaLogin.desdeJson(json as Map<String, dynamic>),
      esLogin: true,
    );
    token = respuesta.token;
    return respuesta;
  }

  /// `GET /auth/yo`: el usuario del token actual. Sirve para comprobar que una
  /// sesión guardada sigue vigente.
  Future<Usuario> obtenerUsuarioActual() => _get(
    '/auth/yo',
    (json) => Usuario.desdeJson(json as Map<String, dynamic>),
  );

  /// `GET /riesgo`: listado priorizado, de mayor a menor IR.
  Future<ListadoRiesgo> obtenerRiesgo({
    List<NivelRiesgo>? niveles,
    String? categoria,
    int? limite,
  }) => _get(
    '/riesgo',
    (json) => ListadoRiesgo.desdeJson(json as Map<String, dynamic>),
    consulta: {
      if (niveles != null && niveles.isNotEmpty)
        'nivel': [for (final n in niveles) n.name],
      'categoria': ?categoria,
      if (limite != null) 'limite': '$limite',
    },
  );

  /// `GET /productos`: busca por SKU o parte del nombre.
  Future<List<ProductoBusqueda>> buscarProductos({
    String? texto,
    String? categoria,
    int? limite,
  }) => _get(
    '/productos',
    (json) => leerLista(json, ProductoBusqueda.desdeJson),
    consulta: {
      if (texto != null && texto.trim().isNotEmpty) 'q': texto.trim(),
      'categoria': ?categoria,
      if (limite != null) 'limite': '$limite',
    },
  );

  /// `GET /productos/{sku}`. Lanza [ErrorServidor] con código 404 si no existe.
  Future<DetalleProducto> obtenerProducto(String sku) => _get(
    '/productos/${Uri.encodeComponent(sku)}',
    (json) => DetalleProducto.desdeJson(json as Map<String, dynamic>),
  );

  /// `GET /productos/{sku}/historial`. Sin fechas, la API entrega los últimos
  /// 30 días.
  Future<Historial> obtenerHistorial(
    String sku, {
    DateTime? desde,
    DateTime? hasta,
  }) => _get(
    '/productos/${Uri.encodeComponent(sku)}/historial',
    (json) => Historial.desdeJson(json as Map<String, dynamic>),
    consulta: {
      if (desde != null) 'desde': escribirFecha(desde),
      if (hasta != null) 'hasta': escribirFecha(hasta),
    },
  );

  /// `GET /alertas`: alertas del último cálculo más las instrucciones de la
  /// jefatura sin atender. El rol operativo recibe solo las de sus áreas.
  Future<List<Alerta>> obtenerAlertas({EstadoAlerta? estado, String? area}) =>
      _get(
        '/alertas',
        (json) => leerLista(json, Alerta.desdeJson),
        consulta: {'estado': ?estado?.name, 'area': ?area},
      );

  /// `PATCH /alertas/{id}` con `{"estado": "revisada"}`.
  Future<Alerta> marcarRevisada(int alertaId) =>
      _enviarJson('PATCH', '/alertas/$alertaId', {
        'estado': EstadoAlerta.revisada.name,
      }, _alerta);

  /// `PATCH /alertas/{id}` como atendida, con la acción realizada (RF-39).
  /// Las [unidades] y el [comentario] son opcionales.
  Future<Alerta> marcarAtendida(
    int alertaId, {
    required AccionAlerta accion,
    double? unidades,
    String? comentario,
  }) => _enviarJson('PATCH', '/alertas/$alertaId', {
    'estado': EstadoAlerta.atendida.name,
    'accion': accion.json,
    'unidades': ?unidades,
    if (comentario != null && comentario.trim().isNotEmpty)
      'comentario': comentario.trim(),
  }, _alerta);

  /// `POST /alertas` (jefatura y administrador): envía una instrucción al
  /// área del producto (RF-39). Devuelve la alerta resultante, nueva o la que
  /// ya estaba abierta.
  Future<Alerta> enviarAlerta({
    required String sku,
    required Instruccion instruccion,
    String? comentario,
    String? lote,
  }) => _enviarJson('POST', '/alertas', {
    'sku': sku,
    'instruccion': instruccion.json,
    if (comentario != null && comentario.trim().isNotEmpty)
      'comentario': comentario.trim(),
    'lote': ?lote,
  }, _alerta);

  /// `GET /areas`: las áreas (categorías activas), ordenadas por nombre.
  Future<List<Area>> obtenerAreas() =>
      _get('/areas', (json) => leerLista(json, Area.desdeJson));

  /// `GET /usuarios` (jefatura y administrador): usuarios con sus áreas.
  Future<List<Usuario>> obtenerUsuarios() =>
      _get('/usuarios', (json) => leerLista(json, Usuario.desdeJson));

  /// `PUT /usuarios/{id}/areas` (jefatura y administrador): deja al usuario
  /// exactamente con las áreas [codigos] (RF-37).
  Future<Usuario> asignarAreas(int usuarioId, List<String> codigos) =>
      _enviarJson(
        'PUT',
        '/usuarios/$usuarioId/areas',
        {'areas': codigos},
        (json) => Usuario.desdeJson(json as Map<String, dynamic>),
      );

  /// `GET /salud` (sin sesión). Sirve para despertar el servidor de Render.
  Future<Salud> obtenerSalud() =>
      _get('/salud', (json) => Salud.desdeJson(json as Map<String, dynamic>));

  /// Libera las conexiones abiertas.
  void cerrar() => _http.close();

  // ---------------------------------------------------------------------------
  // Funcionamiento interno
  // ---------------------------------------------------------------------------

  Uri _uri(String ruta, [Map<String, Object>? consulta]) {
    final uri = Uri.parse('$_urlBase$ruta');
    return consulta == null || consulta.isEmpty
        ? uri
        : uri.replace(queryParameters: consulta);
  }

  Map<String, String> _encabezados({bool json = false}) => {
    'Accept': 'application/json',
    if (json) 'Content-Type': 'application/json',
    if (token != null) 'Authorization': 'Bearer $token',
  };

  static Alerta _alerta(Object? json) =>
      Alerta.desdeJson(json as Map<String, dynamic>);

  /// POST, PUT o PATCH con un cuerpo JSON.
  Future<T> _enviarJson<T>(
    String metodo,
    String ruta,
    Map<String, Object?> cuerpo,
    T Function(Object? json) convertir,
  ) => _enviar(() {
    final uri = _uri(ruta);
    final encabezados = _encabezados(json: true);
    final body = jsonEncode(cuerpo);
    return switch (metodo) {
      'POST' => _http.post(uri, headers: encabezados, body: body),
      'PUT' => _http.put(uri, headers: encabezados, body: body),
      'PATCH' => _http.patch(uri, headers: encabezados, body: body),
      _ => throw ArgumentError.value(metodo, 'metodo'),
    };
  }, convertir: convertir);

  Future<T> _get<T>(
    String ruta,
    T Function(Object? json) convertir, {
    Map<String, Object>? consulta,
  }) => _enviar(
    () => _http.get(_uri(ruta, consulta), headers: _encabezados()),
    convertir: convertir,
  );

  /// Hace la solicitud, aplica el tiempo de espera y traduce cualquier falla a
  /// un [ErrorApi].
  Future<T> _enviar<T>(
    Future<http.Response> Function() solicitud, {
    required T Function(Object? json) convertir,
    bool esLogin = false,
  }) async {
    final http.Response respuesta;
    try {
      respuesta = await solicitud().timeout(tiempoEspera);
    } on TimeoutException {
      throw const ErrorSinConexion(porTiempo: true);
    } on http.ClientException {
      throw const ErrorSinConexion();
    } on IOException {
      // SocketException, HandshakeException, etc.
      throw const ErrorSinConexion();
    }

    final codigo = respuesta.statusCode;
    if (codigo == 401) {
      final detalle = _leerDetalle(respuesta);
      if (!esLogin) alNoAutorizado?.call();
      throw detalle == null
          ? const ErrorNoAutorizado()
          : ErrorNoAutorizado(detalle);
    }
    if (codigo < 200 || codigo >= 300) {
      throw ErrorServidor(
        codigo,
        _leerDetalle(respuesta) ?? 'Error del servidor (código $codigo).',
      );
    }

    try {
      // La API no declara el charset; sin utf8.decode las tildes salen mal.
      return convertir(jsonDecode(utf8.decode(respuesta.bodyBytes)));
    } on FormatException {
      throw ErrorServidor(codigo, _mensajeFormato);
    } on TypeError {
      throw ErrorServidor(codigo, _mensajeFormato);
    }
  }

  static const _mensajeFormato =
      'La respuesta del servidor no tiene el formato esperado.';

  /// Extrae el `detail` de un error de FastAPI. Puede ser un texto o, en los
  /// errores de validación (422), una lista de objetos con `msg`.
  static String? _leerDetalle(http.Response respuesta) {
    try {
      final json = jsonDecode(utf8.decode(respuesta.bodyBytes));
      if (json is! Map) return null;
      final detalle = json['detail'];
      if (detalle is String && detalle.isNotEmpty) return detalle;
      if (detalle is List && detalle.isNotEmpty) {
        final primero = detalle.first;
        if (primero is Map && primero['msg'] is String) {
          return primero['msg'] as String;
        }
      }
    } on FormatException {
      // Respuesta que no es JSON (por ejemplo, una página HTML de Render).
    }
    return null;
  }
}

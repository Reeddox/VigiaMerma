import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../modelos/alerta.dart';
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

  /// `GET /alertas`: alertas del último cálculo, opcionalmente por estado.
  Future<List<Alerta>> obtenerAlertas({EstadoAlerta? estado}) => _get(
    '/alertas',
    (json) => leerLista(json, Alerta.desdeJson),
    consulta: {'estado': ?estado?.name},
  );

  /// `PATCH /alertas/{id}`: marca la alerta como revisada o atendida.
  Future<Alerta> cambiarEstadoAlerta(int alertaId, EstadoAlerta estado) {
    if (estado == EstadoAlerta.pendiente) {
      throw ArgumentError.value(
        estado,
        'estado',
        'Solo se puede marcar como revisada o atendida',
      );
    }
    return _enviar(
      () => _http.patch(
        _uri('/alertas/$alertaId'),
        headers: _encabezados(json: true),
        body: jsonEncode({'estado': estado.name}),
      ),
      convertir: (json) => Alerta.desdeJson(json as Map<String, dynamic>),
    );
  }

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

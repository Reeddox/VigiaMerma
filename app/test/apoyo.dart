// Utilidades compartidas por las pruebas de sesión y de pantallas.

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vigiamerma/estado/sesion.dart';
import 'package:vigiamerma/modelos/usuario.dart';
import 'package:vigiamerma/servicios/almacen_sesion.dart';
import 'package:vigiamerma/servicios/cliente_api.dart';

import 'respuestas_api.dart';

/// Almacén de sesión en memoria, en vez del almacenamiento seguro del teléfono.
class AlmacenSesionEnMemoria implements AlmacenSesion {
  AlmacenSesionEnMemoria([this.guardada]);

  SesionGuardada? guardada;

  @override
  Future<SesionGuardada?> leer() async => guardada;

  @override
  Future<void> guardar(SesionGuardada sesion) async => guardada = sesion;

  @override
  Future<void> borrar() async => guardada = null;
}

/// Fecha fija para las pruebas.
final ahoraPrueba = DateTime(2026, 11, 12, 10);

final usuarioPrueba = Usuario.desdeJson(
  jsonLogin['usuario'] as Map<String, dynamic>,
);

/// Una sesión guardada que vence en [vigencia] desde [ahoraPrueba].
SesionGuardada sesionGuardada({
  String token = 'guardado',
  Duration vigencia = const Duration(hours: 4),
}) => SesionGuardada(
  token: token,
  usuario: usuarioPrueba,
  expiraEn: ahoraPrueba.add(vigencia),
);

/// Crea una [Sesion] cuya API es un MockClient que responde con [responder].
Sesion sesionDePrueba(
  Future<http.Response> Function(http.Request) responder, {
  AlmacenSesion? almacen,
  List<http.Request>? solicitudes,
  Future<void> Function()? alCerrar,
}) => Sesion(
  api: ClienteApi(
    cliente: MockClient((s) {
      solicitudes?.add(s);
      return responder(s);
    }),
    urlBase: 'https://api.prueba',
  ),
  almacen: almacen ?? AlmacenSesionEnMemoria(),
  alCerrar: alCerrar,
  reloj: () => ahoraPrueba,
);

/// API simulada que responde según la ruta, con los datos de ejemplo.
Future<http.Response> Function(http.Request) apiFalsa({
  Map<String, dynamic> riesgo = jsonRiesgo,
  Duration demoraLogin = Duration.zero,
}) => (solicitud) async {
  switch (solicitud.url.path) {
    case '/auth/login':
      if (demoraLogin > Duration.zero) await Future.delayed(demoraLogin);
      return respuestaJson(jsonLogin);
    case '/auth/yo':
      return respuestaJson(jsonLogin['usuario']);
    case '/riesgo':
      return respuestaJson(riesgo);
    case '/productos/20999998':
      return respuestaJson(jsonDetalleFefo);
    case '/productos/20999999':
      return respuestaJson(jsonDetalleControl);
    case '/productos/20999998/historial':
    case '/productos/20999999/historial':
      return respuestaJson(jsonHistorial);
  }
  return respuestaJson({'detail': 'No existe'}, 404);
};

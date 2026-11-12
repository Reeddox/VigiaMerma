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
}) => Sesion(
  api: ClienteApi(
    cliente: MockClient((s) {
      solicitudes?.add(s);
      return responder(s);
    }),
    urlBase: 'https://api.prueba',
  ),
  almacen: almacen ?? AlmacenSesionEnMemoria(),
  reloj: () => ahoraPrueba,
);

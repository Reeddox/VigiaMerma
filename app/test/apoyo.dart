// Utilidades compartidas por las pruebas de sesión y de pantallas.

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vigiamerma/estado/sesion.dart';
import 'package:vigiamerma/modelos/usuario.dart';
import 'package:vigiamerma/servicios/almacen_sesion.dart';
import 'package:vigiamerma/servicios/cliente_api.dart';
import 'package:vigiamerma/servicios/notificaciones.dart';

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

/// Usuario de [jsonLogin]: Oscar Acevedo, administrador.
final usuarioPrueba = Usuario.desdeJson(
  jsonLogin['usuario'] as Map<String, dynamic>,
);

/// El [Usuario] de un JSON de ejemplo.
Usuario usuarioDe(Map<String, dynamic> json) => Usuario.desdeJson(json);

/// Una sesión guardada de [usuario] (por defecto, [usuarioPrueba]) que vence
/// en [vigencia] desde [ahoraPrueba].
SesionGuardada sesionGuardada({
  String token = 'guardado',
  Duration vigencia = const Duration(hours: 4),
  Map<String, dynamic>? usuario,
}) => SesionGuardada(
  token: token,
  usuario: usuario == null ? usuarioPrueba : Usuario.desdeJson(usuario),
  expiraEn: ahoraPrueba.add(vigencia),
);

/// Crea una [Sesion] cuya API es un MockClient que responde con [responder].
Sesion sesionDePrueba(
  Future<http.Response> Function(http.Request) responder, {
  AlmacenSesion? almacen,
  List<http.Request>? solicitudes,
  Future<void> Function()? alCerrar,
  ServicioNotificaciones? notificaciones,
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
  notificaciones: notificaciones,
  reloj: () => ahoraPrueba,
);

/// Notificaciones push simuladas (RF-40): nunca llaman a Firebase. Guardan
/// los temas suscritos y permiten simular notificaciones recibidas o tocadas.
class NotificacionesFalsas extends ServicioNotificaciones {
  NotificacionesFalsas({this.aperturaInicial, AlmacenTemas? almacen})
    : super(almacen: almacen ?? AlmacenTemasEnMemoria());

  /// Temas suscritos en "Firebase".
  final Set<String> suscritos = {};

  /// Cada llamada, en orden: `+area_carnes` o `-area_carnes`.
  final List<String> llamadas = [];

  /// Si es `true`, suscribir y desuscribir fallan (como sin conexión).
  bool falla = false;
  int permisosPedidos = 0;
  AvisoPush? aperturaInicial;

  final _recibidas = StreamController<AvisoPush>.broadcast();
  final _abiertas = StreamController<AvisoPush>.broadcast();

  /// Simula una notificación que llega con la app abierta.
  void recibir(AvisoPush aviso) => _recibidas.add(aviso);

  /// Simula que el usuario toca una notificación.
  void tocar(AvisoPush aviso) => _abiertas.add(aviso);

  @override
  Future<void> suscribir(String tema) async {
    if (falla) throw StateError('sin conexión');
    llamadas.add('+$tema');
    suscritos.add(tema);
  }

  @override
  Future<void> desuscribir(String tema) async {
    if (falla) throw StateError('sin conexión');
    llamadas.add('-$tema');
    suscritos.remove(tema);
  }

  @override
  Future<void> pedirPermiso() async => permisosPedidos++;

  @override
  Stream<AvisoPush> get recibidas => _recibidas.stream;

  @override
  Stream<AvisoPush> get abiertas => _abiertas.stream;

  @override
  AvisoPush? tomarAperturaInicial() {
    final aviso = aperturaInicial;
    aperturaInicial = null;
    return aviso;
  }
}

/// Detalles de producto que conoce la API falsa, por SKU.
const Map<String, Map<String, dynamic>> _detalles = {
  '20999998': jsonDetalleFefo,
  '20999999': jsonDetalleControl,
};

/// API simulada que responde según la ruta, con los datos de ejemplo.
///
/// [usuario] es quien responde `/auth/yo` (por defecto, el de [jsonLogin]).
/// Imita las reglas de la API real que la app debe respetar: el PATCH a
/// "atendida" sin acción responde 422, y `PUT .../areas` con un código
/// inexistente también.
Future<http.Response> Function(http.Request) apiFalsa({
  Map<String, dynamic> riesgo = jsonRiesgo,
  List<Map<String, dynamic>> alertas = const [jsonAlerta, jsonAlertaRevisada],
  Map<String, dynamic>? usuario,
  Duration demoraLogin = Duration.zero,
}) => (solicitud) async {
  final ruta = solicitud.url.path;
  final metodo = solicitud.method;

  // PATCH /alertas/{id}: devuelve la alerta con el estado y la atención.
  if (metodo == 'PATCH' && ruta.startsWith('/alertas/')) {
    final id = int.parse(ruta.substring('/alertas/'.length));
    final cuerpo = jsonDecode(solicitud.body) as Map<String, dynamic>;
    final atendida = cuerpo['estado'] == 'atendida';
    if (atendida && cuerpo['accion'] == null) {
      return respuestaJson({'detail': 'Indique la acción realizada'}, 422);
    }
    for (final a in alertas) {
      if (a['alerta_id'] == id) {
        return respuestaJson({
          ...a,
          'estado': cuerpo['estado'],
          'atendida_por': 'Oscar Acevedo',
          'actualizada_en': '2026-11-12T10:15:00-03:00',
          'accion': atendida ? cuerpo['accion'] : null,
          'unidades_accion': atendida ? cuerpo['unidades'] : null,
          'comentario_atencion': atendida ? cuerpo['comentario'] : null,
        });
      }
    }
    return respuestaJson({'detail': 'No existe la alerta $id'}, 404);
  }

  // POST /alertas: la alerta nueva de la jefatura (RF-39).
  if (metodo == 'POST' && ruta == '/alertas') {
    final cuerpo = jsonDecode(solicitud.body) as Map<String, dynamic>;
    final producto = _detalles[cuerpo['sku']];
    if (producto == null) {
      return respuestaJson({'detail': 'No existe el producto'}, 404);
    }
    final lote = cuerpo['lote'];
    final lotes = (producto['lotes'] as List).map((l) => (l as Map)['lote']);
    if (lote != null && !lotes.contains(lote)) {
      return respuestaJson({
        'detail': 'No existe el lote $lote para este producto',
      }, 422);
    }
    return respuestaJson({
      ...jsonAlertaJefatura,
      'alerta_id': 50,
      'sku': producto['sku'],
      'descripcion': producto['descripcion'],
      'categoria': producto['categoria'],
      'instruccion': cuerpo['instruccion'],
      'comentario': cuerpo['comentario'],
      'lote': lote,
    });
  }

  // PUT /usuarios/{id}/areas (RF-37).
  if (metodo == 'PUT' && ruta.startsWith('/usuarios/')) {
    final id = int.parse(ruta.split('/')[2]);
    final codigos = ((jsonDecode(solicitud.body) as Map)['areas'] as List)
        .cast<String>();
    final conocidas = {for (final a in jsonAreas) a['codigo']: a};
    final faltantes = codigos.where((c) => !conocidas.containsKey(c));
    if (faltantes.isNotEmpty) {
      return respuestaJson({
        'detail': 'No existe el área: ${faltantes.join(', ')}',
      }, 422);
    }
    final u = jsonUsuarios.where((u) => u['usuario_id'] == id).firstOrNull;
    if (u == null) return respuestaJson({'detail': 'No existe el usuario'}, 404);
    return respuestaJson({
      ...u,
      'areas': [for (final c in codigos) conocidas[c]],
    });
  }

  switch (ruta) {
    case '/alertas':
      return respuestaJson(alertas);
    case '/areas':
      return respuestaJson(jsonAreas);
    case '/usuarios':
      return respuestaJson(jsonUsuarios);
    case '/auth/login':
      if (demoraLogin > Duration.zero) await Future.delayed(demoraLogin);
      return respuestaJson(jsonLogin);
    case '/auth/yo':
      return respuestaJson(usuario ?? jsonLogin['usuario']);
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

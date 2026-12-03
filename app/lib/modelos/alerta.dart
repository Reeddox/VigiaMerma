import 'json.dart';

/// Estado de una alerta.
enum EstadoAlerta {
  pendiente,
  revisada,
  atendida;

  static EstadoAlerta desdeJson(Object? valor) {
    for (final estado in values) {
      if (estado.name == valor) return estado;
    }
    throw FormatException('Estado de alerta desconocido: $valor');
  }
}

/// Quién creó la alerta: el ETL por riesgo alto o la jefatura (RF-39).
enum OrigenAlerta {
  automatica,
  jefatura;

  static OrigenAlerta desdeJson(Object? valor) {
    for (final origen in values) {
      if (origen.name == valor) return origen;
    }
    throw FormatException('Origen de alerta desconocido: $valor');
  }
}

/// Instrucción que envía la jefatura (RF-39).
enum Instruccion {
  retirar('Retirar'),
  rebajar('Rebajar'),
  reubicar('Reubicar'),
  revisar('Revisar');

  const Instruccion(this.etiqueta);

  final String etiqueta;

  /// Valor que usa la API.
  String get json => name;

  static Instruccion? desdeJsonONulo(Object? valor) {
    if (valor == null) return null;
    for (final i in values) {
      if (i.json == valor) return i;
    }
    throw FormatException('Instrucción desconocida: $valor');
  }
}

/// Acción que registra el trabajador al marcar una alerta como atendida
/// (RF-39).
enum AccionAlerta {
  retiro('retiro', 'Retiro'),
  rebaja('rebaja', 'Rebaja'),
  reubicacion('reubicacion', 'Reubicación'),
  sinAccion('sin_accion', 'Sin acción');

  const AccionAlerta(this.json, this.etiqueta);

  /// Valor que usa la API.
  final String json;
  final String etiqueta;

  static AccionAlerta? desdeJsonONulo(Object? valor) {
    if (valor == null) return null;
    for (final a in values) {
      if (a.json == valor) return a;
    }
    throw FormatException('Acción desconocida: $valor');
  }
}

/// Alerta de un producto (`GET /alertas`): automática por riesgo alto (RF-36)
/// o enviada por la jefatura con una instrucción (RF-39).
class Alerta {
  const Alerta({
    required this.alertaId,
    required this.fecha,
    required this.sku,
    required this.descripcion,
    required this.categoria,
    required this.area,
    required this.unidadMedida,
    required this.indiceRiesgo,
    required this.unidadesRiesgo,
    required this.estado,
    required this.origen,
    required this.atendidaPor,
    required this.actualizadaEn,
    this.instruccion,
    this.comentario,
    this.lote,
    this.enviadaPor,
    this.enviadaEn,
    this.accion,
    this.unidadesAccion,
    this.comentarioAtencion,
  });

  final int alertaId;
  final DateTime fecha;
  final String sku;
  final String descripcion;

  /// Nombre de la categoría, que es el área (por ejemplo, `Lácteos`).
  final String categoria;

  /// Código del área (por ejemplo, `lacteos`).
  final String area;
  final String unidadMedida;
  final double indiceRiesgo;
  final double unidadesRiesgo;
  final EstadoAlerta estado;
  final OrigenAlerta origen;

  /// Nombre del usuario que la marcó como revisada o atendida.
  final String? atendidaPor;
  final DateTime actualizadaEn;

  /// Última instrucción de la jefatura, con su comentario y su lote.
  final Instruccion? instruccion;
  final String? comentario;
  final String? lote;

  /// Nombre de quien envió la instrucción, y cuándo.
  final String? enviadaPor;
  final DateTime? enviadaEn;

  /// Lo que se registró al atenderla.
  final AccionAlerta? accion;
  final double? unidadesAccion;
  final String? comentarioAtencion;

  factory Alerta.desdeJson(Map<String, dynamic> json) => Alerta(
    alertaId: json['alerta_id'] as int,
    fecha: leerFecha(json['fecha']),
    sku: json['sku'] as String,
    descripcion: json['descripcion'] as String,
    categoria: json['categoria'] as String,
    area: json['area'] as String,
    unidadMedida: json['unidad_medida'] as String,
    indiceRiesgo: leerDouble(json['indice_riesgo']),
    unidadesRiesgo: leerDouble(json['unidades_riesgo']),
    estado: EstadoAlerta.desdeJson(json['estado']),
    origen: OrigenAlerta.desdeJson(json['origen']),
    atendidaPor: json['atendida_por'] as String?,
    actualizadaEn: leerFechaHora(json['actualizada_en']),
    instruccion: Instruccion.desdeJsonONulo(json['instruccion']),
    comentario: json['comentario'] as String?,
    lote: json['lote'] as String?,
    enviadaPor: json['enviada_por'] as String?,
    enviadaEn: leerFechaHoraONula(json['enviada_en']),
    accion: AccionAlerta.desdeJsonONulo(json['accion']),
    unidadesAccion: leerDoubleONulo(json['unidades_accion']),
    comentarioAtencion: json['comentario_atencion'] as String?,
  );
}

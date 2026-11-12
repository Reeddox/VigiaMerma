import 'json.dart';

/// Estado de una alerta de riesgo alto.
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

/// Alerta de riesgo alto (`GET /alertas`).
class Alerta {
  const Alerta({
    required this.alertaId,
    required this.fecha,
    required this.sku,
    required this.descripcion,
    required this.categoria,
    required this.indiceRiesgo,
    required this.unidadesRiesgo,
    required this.estado,
    required this.atendidaPor,
    required this.actualizadaEn,
  });

  final int alertaId;
  final DateTime fecha;
  final String sku;
  final String descripcion;
  final String categoria;
  final double indiceRiesgo;
  final double unidadesRiesgo;
  final EstadoAlerta estado;

  /// Nombre del usuario que la marcó como revisada o atendida.
  final String? atendidaPor;
  final DateTime actualizadaEn;

  factory Alerta.desdeJson(Map<String, dynamic> json) => Alerta(
    alertaId: json['alerta_id'] as int,
    fecha: leerFecha(json['fecha']),
    sku: json['sku'] as String,
    descripcion: json['descripcion'] as String,
    categoria: json['categoria'] as String,
    indiceRiesgo: leerDouble(json['indice_riesgo']),
    unidadesRiesgo: leerDouble(json['unidades_riesgo']),
    estado: EstadoAlerta.desdeJson(json['estado']),
    atendidaPor: json['atendida_por'] as String?,
    actualizadaEn: leerFechaHora(json['actualizada_en']),
  );
}

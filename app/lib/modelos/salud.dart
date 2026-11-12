import 'json.dart';

/// Respuesta de `GET /salud` (no requiere sesión).
class Salud {
  const Salud({
    required this.estado,
    required this.baseDatos,
    required this.ultimaCarga,
  });

  final String estado;
  final String baseDatos;
  final DateTime? ultimaCarga;

  bool get ok => estado == 'ok' && baseDatos == 'ok';

  factory Salud.desdeJson(Map<String, dynamic> json) => Salud(
    estado: json['estado'] as String,
    baseDatos: json['base_datos'] as String,
    ultimaCarga: leerFechaHoraONula(json['ultima_carga']),
  );
}

import 'json.dart';

/// Un día del historial de un producto.
class DiaHistorial {
  const DiaHistorial({
    required this.fecha,
    required this.stock,
    required this.ventas,
    required this.merma,
  });

  final DateTime fecha;

  /// `null` si ese día no se cargó stock.
  final double? stock;
  final double ventas;
  final double merma;

  factory DiaHistorial.desdeJson(Map<String, dynamic> json) => DiaHistorial(
    fecha: leerFecha(json['fecha']),
    stock: leerDoubleONulo(json['stock']),
    ventas: leerDouble(json['ventas']),
    merma: leerDouble(json['merma']),
  );
}

/// Respuesta de `GET /productos/{sku}/historial`.
class Historial {
  const Historial({
    required this.sku,
    required this.desde,
    required this.hasta,
    required this.dias,
  });

  final String sku;
  final DateTime desde;
  final DateTime hasta;
  final List<DiaHistorial> dias;

  factory Historial.desdeJson(Map<String, dynamic> json) => Historial(
    sku: json['sku'] as String,
    desde: leerFecha(json['desde']),
    hasta: leerFecha(json['hasta']),
    dias: leerLista(json['dias'], DiaHistorial.desdeJson),
  );
}

import 'estado_calculo.dart';
import 'json.dart';
import 'nivel_riesgo.dart';

/// Un producto del listado priorizado (`GET /riesgo`).
class ProductoRiesgo {
  const ProductoRiesgo({
    required this.sku,
    required this.descripcion,
    required this.categoria,
    required this.unidadMedida,
    required this.stock,
    required this.lotes,
    required this.fechaVencimiento,
    required this.dhr,
    required this.ur,
    required this.ir,
    required this.nivel,
    this.estadoCalculo = EstadoCalculo.completo,
    this.diasHistorial,
  });

  final String sku;
  final String descripcion;
  final String categoria;

  /// `UN` (unidades) o `KG` (kilos).
  final String unidadMedida;
  final double stock;

  /// Cantidad de lotes con stock.
  final int lotes;

  /// Vencimiento del lote que vence primero; `null` si no hay stock.
  final DateTime? fechaVencimiento;

  /// Días hasta el retiro del lote que vence primero; `null` si no hay stock.
  /// Negativo si el retiro está atrasado.
  final int? dhr;

  /// Unidades en riesgo (suma de los lotes).
  final double ur;

  /// Índice de riesgo, entre 0 y 1.
  final double ir;
  final NivelRiesgo nivel;

  /// Completo o parcial (los productos sin historial no vienen en el listado).
  /// Si la API no lo manda, se asume completo.
  final EstadoCalculo estadoCalculo;

  /// Días con inventario dentro de la ventana de la VPD; `null` si la API no lo manda.
  final int? diasHistorial;

  /// La VPD se calculó con menos días que los de la ventana.
  bool get esParcial => estadoCalculo == EstadoCalculo.parcial;

  factory ProductoRiesgo.desdeJson(Map<String, dynamic> json) => ProductoRiesgo(
    sku: json['sku'] as String,
    descripcion: json['descripcion'] as String,
    categoria: json['categoria'] as String,
    unidadMedida: json['unidad_medida'] as String,
    stock: leerDouble(json['stock']),
    lotes: json['lotes'] as int,
    fechaVencimiento: leerFechaONula(json['fecha_vencimiento']),
    dhr: json['dhr'] as int?,
    ur: leerDouble(json['ur']),
    ir: leerDouble(json['ir']),
    nivel: NivelRiesgo.desdeJson(json['nivel']),
    estadoCalculo:
        EstadoCalculo.desdeJsonONulo(json['estado_calculo']) ??
        EstadoCalculo.completo,
    diasHistorial: json['dias_historial'] as int?,
  );

  Map<String, dynamic> aJson() => {
    'sku': sku,
    'descripcion': descripcion,
    'categoria': categoria,
    'unidad_medida': unidadMedida,
    'stock': stock,
    'lotes': lotes,
    'fecha_vencimiento': fechaVencimiento == null
        ? null
        : escribirFecha(fechaVencimiento!),
    'dhr': dhr,
    'ur': ur,
    'ir': ir,
    'nivel': nivel.name,
    'estado_calculo': estadoCalculo.json,
    'dias_historial': diasHistorial,
  };
}

/// Conteo de productos por nivel.
class ResumenNiveles {
  const ResumenNiveles({
    this.alto = 0,
    this.medio = 0,
    this.bajo = 0,
    this.sinHistorial = 0,
  });

  final int alto;
  final int medio;
  final int bajo;

  /// Productos sin historial: no tienen índice y no vienen en el listado.
  final int sinHistorial;

  int de(NivelRiesgo nivel) => switch (nivel) {
    NivelRiesgo.alto => alto,
    NivelRiesgo.medio => medio,
    NivelRiesgo.bajo => bajo,
  };

  factory ResumenNiveles.desdeJson(Map<String, dynamic> json) => ResumenNiveles(
    alto: json['alto'] as int? ?? 0,
    medio: json['medio'] as int? ?? 0,
    bajo: json['bajo'] as int? ?? 0,
    sinHistorial: json['sin_historial'] as int? ?? 0,
  );

  Map<String, dynamic> aJson() => {
    'alto': alto,
    'medio': medio,
    'bajo': bajo,
    'sin_historial': sinHistorial,
  };
}

/// Respuesta de `GET /riesgo`: el listado priorizado del último cálculo.
///
/// Tiene [aJson] porque es lo que se guarda como copia local.
class ListadoRiesgo {
  const ListadoRiesgo({
    required this.fechaCalculo,
    required this.actualizadoEn,
    required this.total,
    required this.resumen,
    required this.productos,
  });

  /// Día del cálculo. `null` si todavía no hay ningún cálculo cargado.
  final DateTime? fechaCalculo;

  /// Hora del cálculo (en UTC; usar `toLocal()` para mostrarla).
  final DateTime? actualizadoEn;
  final int total;
  final ResumenNiveles resumen;

  /// Ya vienen ordenados de mayor a menor IR.
  final List<ProductoRiesgo> productos;

  factory ListadoRiesgo.desdeJson(Map<String, dynamic> json) => ListadoRiesgo(
    fechaCalculo: leerFechaONula(json['fecha_calculo']),
    actualizadoEn: leerFechaHoraONula(json['actualizado_en']),
    total: json['total'] as int,
    resumen: ResumenNiveles.desdeJson(json['resumen'] as Map<String, dynamic>),
    productos: leerLista(json['productos'], ProductoRiesgo.desdeJson),
  );

  Map<String, dynamic> aJson() => {
    'fecha_calculo': fechaCalculo == null ? null : escribirFecha(fechaCalculo!),
    'actualizado_en': actualizadoEn?.toIso8601String(),
    'total': total,
    'resumen': resumen.aJson(),
    'productos': [for (final p in productos) p.aJson()],
  };
}

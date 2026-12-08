import 'estado_calculo.dart';
import 'json.dart';
import 'nivel_riesgo.dart';

/// Resultado de la búsqueda `GET /productos?q=...`.
class ProductoBusqueda {
  const ProductoBusqueda({
    required this.sku,
    required this.descripcion,
    required this.categoria,
    required this.marca,
    required this.unidadMedida,
    required this.stock,
    required this.nivel,
  });

  final String sku;
  final String descripcion;
  final String categoria;
  final String? marca;
  final String unidadMedida;

  /// Stock del último cierre cargado.
  final double? stock;

  /// `null` si el producto no tiene cálculo de riesgo.
  final NivelRiesgo? nivel;

  factory ProductoBusqueda.desdeJson(Map<String, dynamic> json) =>
      ProductoBusqueda(
        sku: json['sku'] as String,
        descripcion: json['descripcion'] as String,
        categoria: json['categoria'] as String,
        marca: json['marca'] as String?,
        unidadMedida: json['unidad_medida'] as String,
        stock: leerDoubleONulo(json['stock']),
        nivel: NivelRiesgo.desdeJsonONulo(json['nivel']),
      );
}

/// Un lote del producto, con su salida FEFO: cuántas unidades alcanzan a
/// venderse antes del retiro y cuántas habría que retirar.
class Lote {
  const Lote({
    required this.lote,
    required this.fechaVencimiento,
    required this.fechaRetiro,
    required this.dhr,
    required this.stock,
    required this.unidadesVendibles,
    required this.ur,
  });

  final String lote;
  final DateTime fechaVencimiento;
  final DateTime fechaRetiro;

  /// Días hasta el retiro del lote.
  final int dhr;
  final double stock;
  final double unidadesVendibles;

  /// Unidades del lote que habrá que retirar si no se actúa.
  final double ur;

  factory Lote.desdeJson(Map<String, dynamic> json) => Lote(
    lote: json['lote'] as String,
    fechaVencimiento: leerFecha(json['fecha_vencimiento']),
    fechaRetiro: leerFecha(json['fecha_retiro']),
    dhr: json['dhr'] as int,
    stock: leerDouble(json['stock']),
    unidadesVendibles: leerDouble(json['unidades_vendibles']),
    ur: leerDouble(json['ur']),
  );
}

/// Respuesta de `GET /productos/{sku}`.
///
/// Los indicadores son `null` si el producto no tiene cálculo; [dc] también es
/// `null` si la VPD es 0.
class DetalleProducto {
  const DetalleProducto({
    required this.sku,
    required this.descripcion,
    required this.categoria,
    required this.marca,
    required this.unidadMedida,
    required this.costoUnitario,
    required this.fechaCalculo,
    required this.stock,
    required this.fechaVencimiento,
    required this.diasHastaVencimiento,
    required this.diasAnticipacion,
    required this.fechaRetiro,
    required this.dhr,
    required this.vpd,
    required this.diasVpd,
    required this.dc,
    required this.ur,
    required this.ir,
    required this.nivel,
    required this.umbralMedio,
    required this.umbralAlto,
    required this.merma30Dias,
    required this.merma30DiasCosto,
    required this.lotes,
    this.estadoCalculo,
    this.diasHistorial,
    this.ean,
    this.tipoRetiro,
    this.origenDias,
    this.origen,
  });

  final String sku;
  final String descripcion;
  final String categoria;
  final String? marca;
  final String unidadMedida;
  final double? costoUnitario;
  final DateTime? fechaCalculo;
  final double? stock;

  /// Vencimiento del lote que vence primero.
  final DateTime? fechaVencimiento;

  /// Días de vida útil restantes.
  final int? diasHastaVencimiento;

  /// Días antes del vencimiento en que se retira el producto: los suyos si
  /// los tiene; si no, los de su categoría.
  final int diasAnticipacion;
  final DateTime? fechaRetiro;

  /// DHR: días hasta retiro.
  final int? dhr;

  /// VPD: venta promedio diaria.
  final double? vpd;

  /// Cantidad de días usados para calcular la VPD.
  final int diasVpd;

  /// DC: días de cobertura.
  final double? dc;

  /// UR: unidades en riesgo.
  final double? ur;

  /// IR: índice de riesgo, entre 0 y 1.
  final double? ir;
  final NivelRiesgo? nivel;
  final double? umbralMedio;
  final double? umbralAlto;

  /// Unidades mermadas en los últimos 30 días.
  final double merma30Dias;

  /// Costo de la merma de los últimos 30 días, en pesos.
  final double merma30DiasCosto;

  /// Lotes con stock, del que vence primero al último.
  final List<Lote> lotes;

  /// `null` si el producto no tiene cálculo o la API no lo manda.
  final EstadoCalculo? estadoCalculo;

  /// Días con inventario dentro de la ventana de la VPD.
  final int? diasHistorial;

  /// Código de barras, con sus ceros iniciales.
  final String? ean;

  /// Fila de la tabla de retiro que define los días de anticipación.
  final String? tipoRetiro;

  /// De dónde salen los días de anticipación.
  final OrigenDias? origenDias;

  /// `real` (producto de la sucursal) o `simulado`.
  final String? origen;

  bool get sinHistorial => estadoCalculo == EstadoCalculo.sinHistorial;

  bool get esParcial => estadoCalculo == EstadoCalculo.parcial;

  factory DetalleProducto.desdeJson(Map<String, dynamic> json) =>
      DetalleProducto(
        sku: json['sku'] as String,
        descripcion: json['descripcion'] as String,
        categoria: json['categoria'] as String,
        marca: json['marca'] as String?,
        unidadMedida: json['unidad_medida'] as String,
        costoUnitario: leerDoubleONulo(json['costo_unitario']),
        fechaCalculo: leerFechaONula(json['fecha_calculo']),
        stock: leerDoubleONulo(json['stock']),
        fechaVencimiento: leerFechaONula(json['fecha_vencimiento']),
        diasHastaVencimiento: json['dias_hasta_vencimiento'] as int?,
        diasAnticipacion: json['dias_anticipacion'] as int,
        fechaRetiro: leerFechaONula(json['fecha_retiro']),
        dhr: json['dhr'] as int?,
        vpd: leerDoubleONulo(json['vpd']),
        diasVpd: json['dias_vpd'] as int,
        dc: leerDoubleONulo(json['dc']),
        ur: leerDoubleONulo(json['ur']),
        ir: leerDoubleONulo(json['ir']),
        nivel: NivelRiesgo.desdeJsonONulo(json['nivel']),
        umbralMedio: leerDoubleONulo(json['umbral_medio']),
        umbralAlto: leerDoubleONulo(json['umbral_alto']),
        merma30Dias: leerDouble(json['merma_30_dias']),
        merma30DiasCosto: leerDouble(json['merma_30_dias_costo']),
        lotes: json['lotes'] == null
            ? const []
            : leerLista(json['lotes'], Lote.desdeJson),
        estadoCalculo: EstadoCalculo.desdeJsonONulo(json['estado_calculo']),
        diasHistorial: json['dias_historial'] as int?,
        ean: json['ean'] as String?,
        tipoRetiro: json['tipo_retiro'] as String?,
        origenDias: OrigenDias.desdeJsonONulo(json['origen_dias']),
        origen: json['origen'] as String?,
      );
}

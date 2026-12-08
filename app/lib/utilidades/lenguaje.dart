/// Textos en lenguaje simple para el personal de sala: qué hacer, con cuántas
/// unidades y para cuándo, sin siglas (VPD, DHR, DC, UR e IR solo aparecen en
/// la sección "¿Cómo se calcula?" del detalle).
library;

import '../modelos/estado_calculo.dart';
import '../modelos/listado_riesgo.dart';
import '../modelos/nivel_riesgo.dart';
import 'formato.dart';

/// Cuándo hay que actuar con un producto, según los días que faltan para su
/// retiro.
enum Urgencia {
  atrasados('Atrasados'),
  hoy('Hoy'),
  manana('Mañana'),
  semana('Esta semana'),
  masAdelante('Más adelante'),
  sinStock('Sin stock');

  const Urgencia(this.titulo);

  final String titulo;
}

/// Urgencia según los días hasta el retiro: menos de 0 → atrasados; 0 → hoy;
/// 1 → mañana; 2 a 6 → esta semana; 7 o más → más adelante. Sin fecha de
/// retiro o sin stock → sin stock.
Urgencia urgenciaDe(int? dhr, {double? stock}) {
  if (dhr == null || (stock != null && stock <= 0)) return Urgencia.sinStock;
  if (dhr < 0) return Urgencia.atrasados;
  if (dhr == 0) return Urgencia.hoy;
  if (dhr == 1) return Urgencia.manana;
  if (dhr <= 6) return Urgencia.semana;
  return Urgencia.masAdelante;
}

/// Una sección del listado con sus productos.
class SeccionUrgencia {
  const SeccionUrgencia(this.urgencia, this.productos);

  final Urgencia urgencia;
  final List<ProductoRiesgo> productos;
}

/// Agrupa los productos por urgencia, en el orden de [Urgencia]. Dentro de
/// cada sección, primero los de más unidades en riesgo; con igual cantidad,
/// el de mayor parte del stock en riesgo y, al final, por SKU. Las secciones
/// vacías no se incluyen.
List<SeccionUrgencia> agruparPorUrgencia(Iterable<ProductoRiesgo> productos) {
  final grupos = {for (final u in Urgencia.values) u: <ProductoRiesgo>[]};
  for (final p in productos) {
    grupos[urgenciaDe(p.dhr, stock: p.stock)]!.add(p);
  }
  return [
    for (final MapEntry(key: urgencia, value: lista) in grupos.entries)
      if (lista.isNotEmpty)
        SeccionUrgencia(
          urgencia,
          lista..sort((a, b) {
            final porUr = b.ur.compareTo(a.ur);
            if (porUr != 0) return porUr;
            final porIr = b.ir.compareTo(a.ir);
            if (porIr != 0) return porIr;
            return a.sku.compareTo(b.sku);
          }),
        ),
  ];
}

/// Fecha de retiro a partir de la fecha del cálculo y los días que faltan.
DateTime? fechaRetiroDe(DateTime? fechaCalculo, int? dhr) {
  if (fechaCalculo == null || dhr == null) return null;
  return DateTime(fechaCalculo.year, fechaCalculo.month, fechaCalculo.day + dhr);
}

/// `Riesgo alto`, `Riesgo medio`, `Riesgo bajo`.
String textoNivel(NivelRiesgo nivel) => switch (nivel) {
  NivelRiesgo.alto => 'Riesgo alto',
  NivelRiesgo.medio => 'Riesgo medio',
  NivelRiesgo.bajo => 'Riesgo bajo',
};

/// `no se venderían` o, para una sola unidad, `no se vendería`.
String _noSeVenderian(double cantidad, String unidadMedida) =>
    !esKilos(unidadMedida) && cantidad.round() == 1
    ? 'no se vendería'
    : 'no se venderían';

/// Qué hacer con un producto, en una frase:
/// - `Retirar 22 u. hoy`
/// - `Retirar 8 u. hoy (debió ser el 11-11)`
/// - `45 u. no se venderían antes del retiro (14-11)`
/// - `Se vendería todo antes del retiro (25-11)`
/// - `Sin stock`
///
/// Sin [fechaRetiro], la fecha se reemplaza por los días que faltan.
String fraseAccion({
  required double ur,
  required String unidadMedida,
  required int? dhr,
  DateTime? fechaRetiro,
  double? stock,
}) {
  if (urgenciaDe(dhr, stock: stock) == Urgencia.sinStock) return 'Sin stock';
  final dias = dhr!;
  final cantidad = formatearCantidad(ur, unidadMedida);
  final fecha = fechaRetiro == null ? null : formatearDiaMes(fechaRetiro);
  if (dias < 0) {
    final cuando = fecha == null
        ? 'atrasado ${textoDias(-dias)}'
        : 'debió ser el $fecha';
    return ur > 0
        ? 'Retirar $cantidad hoy ($cuando)'
        : 'Revisar el retiro ($cuando)';
  }
  if (dias == 0) {
    return ur > 0 ? 'Retirar $cantidad hoy' : 'Se vende todo antes del retiro';
  }
  final cuando = fecha ?? 'en ${textoDias(dias)}';
  return ur > 0
      ? '$cantidad ${_noSeVenderian(ur, unidadMedida)} antes del retiro ($cuando)'
      : 'Se vendería todo antes del retiro ($cuando)';
}

/// Frase de [fraseAccion] para un producto del listado.
String fraseProducto(ProductoRiesgo p, DateTime? fechaCalculo) => fraseAccion(
  ur: p.ur,
  unidadMedida: p.unidadMedida,
  dhr: p.dhr,
  fechaRetiro: fechaRetiroDe(fechaCalculo, p.dhr),
  stock: p.stock,
);

/// Parte del stock en riesgo, como dato secundario: `38 % del stock`.
String textoParteDelStock(double ir) => '${formatearPorcentaje(ir)} del stock';

// --------------------------------------------------- indicadores del detalle

/// Venta diaria: `Se venden unas 20 u. al día`, `Se venden unos 3,5 kg al día`.
String textoVenta(double? vpd, String unidadMedida, {required int diasVpd}) {
  if (vpd == null) return 'Todavía no hay datos de venta';
  if (vpd <= 0) return 'No se ha vendido en los últimos ${textoDias(diasVpd)}';
  final unas = esKilos(unidadMedida) ? 'unos' : 'unas';
  return 'Se venden $unas ${formatearCantidad(vpd, unidadMedida)} al día';
}

/// Días para retirarlo: `Quedan 5 días para retirarlo (17-11)`.
String textoDiasParaRetiro(int? dhr, DateTime? fechaRetiro) {
  if (dhr == null) return 'Sin stock: no hay fecha de retiro';
  final fecha = fechaRetiro == null ? '' : ' (${formatearDiaMes(fechaRetiro)})';
  if (dhr < 0) {
    return 'El retiro está atrasado ${textoDias(-dhr)}$fecha';
  }
  if (dhr == 0) return 'Hay que retirarlo hoy$fecha';
  return '${dhr == 1 ? 'Queda' : 'Quedan'} ${textoDias(dhr)} para '
      'retirarlo$fecha';
}

/// Para cuántos días alcanza el stock: `El stock alcanza para 4,5 días`.
String textoCobertura(double? dc, double? vpd) {
  if (dc == null) {
    return vpd == 0
        ? 'Sin ventas recientes: no se sabe para cuántos días alcanza'
        : 'No se sabe para cuántos días alcanza el stock';
  }
  final numero = formatearNumero(dc, decimales: dc == dc.roundToDouble() ? 0 : 1);
  return 'El stock alcanza para $numero ${dc == 1 ? 'día' : 'días'}';
}

/// Unidades en riesgo: `45 u. no alcanzarían a venderse`.
String textoUnidadesEnRiesgo(double? ur, String unidadMedida) {
  if (ur == null) return 'Todavía no se sabe cuánto no alcanzaría a venderse';
  if (ur <= 0) return 'Todo alcanzaría a venderse antes del retiro';
  final verbo = !esKilos(unidadMedida) && ur.round() == 1
      ? 'no alcanzaría'
      : 'no alcanzarían';
  return '${formatearCantidad(ur, unidadMedida)} $verbo a venderse';
}

/// Criterio de retiro con su origen, para "¿Cómo se calcula?":
/// - `Yogurt, leche cultivada: 10 días (tabla de retiro de Tottus)`
/// - `Pan de molde variedades y especiales: 2 días (respaldo del área)`
/// - `Lácteos: 10 días (respaldo del área)`, si el producto no tiene fila propia.
///
/// De [tipoRetiro] se quita el departamento (`Lácteos: Yogurt…` → `Yogurt…`).
/// Sin origen conocido no se agrega el paréntesis.
String textoCriterioRetiro({
  required String? tipoRetiro,
  required int dias,
  required OrigenDias? origen,
  required String categoria,
}) {
  final fila = (tipoRetiro ?? '').trim();
  final separador = fila.indexOf(': ');
  final nombre = fila.isEmpty
      ? categoria
      : (separador >= 0 ? fila.substring(separador + 2) : fila);
  final de = switch (origen) {
    OrigenDias.tabla => ' (tabla de retiro de Tottus)',
    OrigenDias.respaldo || OrigenDias.area => ' (respaldo del área)',
    null => '',
  };
  return '$nombre: ${textoDias(dias)}$de';
}

/// Nota del cálculo parcial: `Historial de 3 días`.
String textoHistorial(int dias) => 'Historial de ${textoDias(dias)}';

/// Aviso del listado: cuántos productos quedaron fuera por no tener historial.
String textoAvisoSinHistorial(int cantidad) => cantidad == 1
    ? '1 producto sin historial no aparece en la lista: todavía no tiene '
          'días de venta para calcular su riesgo.'
    : '$cantidad productos sin historial no aparecen en la lista: todavía no '
          'tienen días de venta para calcular su riesgo.';

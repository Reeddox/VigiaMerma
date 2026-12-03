import 'package:flutter_test/flutter_test.dart';
import 'package:vigiamerma/modelos/listado_riesgo.dart';
import 'package:vigiamerma/modelos/nivel_riesgo.dart';
import 'package:vigiamerma/utilidades/lenguaje.dart';

/// Producto del listado con lo justo para agrupar y ordenar.
ProductoRiesgo _producto(
  String sku, {
  int? dhr,
  double ur = 0,
  double ir = 0,
  double stock = 10,
}) => ProductoRiesgo.desdeJson({
  'sku': sku,
  'descripcion': 'Producto $sku',
  'categoria': 'Lácteos',
  'unidad_medida': 'UN',
  'stock': stock,
  'lotes': stock > 0 ? 1 : 0,
  'fecha_vencimiento': null,
  'dhr': dhr,
  'ur': ur,
  'ir': ir,
  'nivel': 'bajo',
});

void main() {
  group('Urgencia por días hasta el retiro', () {
    test('RF-29: cada rango cae en su sección', () {
      expect(urgenciaDe(-3), Urgencia.atrasados);
      expect(urgenciaDe(-1), Urgencia.atrasados);
      expect(urgenciaDe(0), Urgencia.hoy);
      expect(urgenciaDe(1), Urgencia.manana);
      expect(urgenciaDe(2), Urgencia.semana);
      expect(urgenciaDe(6), Urgencia.semana);
      expect(urgenciaDe(7), Urgencia.masAdelante);
      expect(urgenciaDe(30), Urgencia.masAdelante);
      expect(urgenciaDe(null), Urgencia.sinStock);
      expect(urgenciaDe(3, stock: 0), Urgencia.sinStock);
    });

    test('RF-29: agrupa en orden de urgencia y, dentro de cada sección, '
        'primero los de más unidades en riesgo', () {
      final secciones = agruparPorUrgencia([
        _producto('mas_adelante', dhr: 9, ur: 50),
        _producto('hoy_poco', dhr: 0, ur: 3, ir: 0.9),
        _producto('sin_stock', dhr: null, stock: 0),
        _producto('semana', dhr: 4, ur: 20),
        _producto('hoy_mucho', dhr: 0, ur: 30, ir: 0.2),
        _producto('atrasado', dhr: -2, ur: 5),
        _producto('manana', dhr: 1, ur: 1),
        // Igual UR que hoy_poco: desempata la mayor parte del stock.
        _producto('hoy_poco_ir', dhr: 0, ur: 3, ir: 0.95),
      ]);

      expect(secciones.map((s) => s.urgencia), [
        Urgencia.atrasados,
        Urgencia.hoy,
        Urgencia.manana,
        Urgencia.semana,
        Urgencia.masAdelante,
        Urgencia.sinStock,
      ]);
      expect(secciones[1].productos.map((p) => p.sku), [
        'hoy_mucho',
        'hoy_poco_ir',
        'hoy_poco',
      ]);
      expect(secciones.map((s) => s.urgencia.titulo), [
        'Atrasados',
        'Hoy',
        'Mañana',
        'Esta semana',
        'Más adelante',
        'Sin stock',
      ]);
    });

    test('RF-29: no incluye secciones vacías', () {
      final secciones = agruparPorUrgencia([_producto('a', dhr: 0, ur: 1)]);
      expect(secciones.single.urgencia, Urgencia.hoy);
      expect(agruparPorUrgencia(const []), isEmpty);
    });
  });

  group('Frase de acción', () {
    final retiro = DateTime(2026, 11, 13);

    test('RF-29: dice qué hacer, cuántas unidades y para cuándo', () {
      String frase(int? dhr, double ur, {String um = 'UN', DateTime? fecha}) =>
          fraseAccion(ur: ur, unidadMedida: um, dhr: dhr, fechaRetiro: fecha);

      expect(frase(0, 10, fecha: retiro), 'Retirar 10 u. hoy');
      expect(frase(-2, 8, fecha: retiro), 'Retirar 8 u. hoy (debió ser el 13-11)');
      expect(frase(-2, 8), 'Retirar 8 u. hoy (atrasado 2 días)');
      expect(
        frase(1, 45, fecha: retiro),
        '45 u. no se venderían antes del retiro (13-11)',
      );
      expect(
        frase(1, 1, fecha: retiro),
        '1 u. no se vendería antes del retiro (13-11)',
      );
      expect(
        frase(3, 2.5, um: 'KG', fecha: retiro),
        '2,5 kg no se venderían antes del retiro (13-11)',
      );
      expect(frase(4, 45), '45 u. no se venderían antes del retiro (en 4 días)');
      expect(
        frase(12, 0, fecha: retiro),
        'Se vendería todo antes del retiro (13-11)',
      );
      expect(frase(0, 0), 'Se vende todo antes del retiro');
      expect(frase(null, 0), 'Sin stock');
    });

    test('la fecha de retiro es la del cálculo más los días', () {
      expect(fechaRetiroDe(DateTime(2026, 11, 12), 2), DateTime(2026, 11, 14));
      expect(fechaRetiroDe(DateTime(2026, 11, 30), 1), DateTime(2026, 12, 1));
      expect(fechaRetiroDe(DateTime(2026, 11, 12), -1), DateTime(2026, 11, 11));
      expect(fechaRetiroDe(null, 2), isNull);
      expect(fechaRetiroDe(DateTime(2026, 11, 12), null), isNull);
    });
  });

  group('Indicadores sin siglas', () {
    test('RF-27: venta diaria, días para el retiro, cobertura y unidades', () {
      expect(
        textoVenta(15, 'UN', diasVpd: 7),
        'Se venden unas 15 u. al día',
      );
      expect(
        textoVenta(3.5, 'KG', diasVpd: 7),
        'Se venden unos 3,5 kg al día',
      );
      expect(
        textoVenta(0, 'UN', diasVpd: 7),
        'No se ha vendido en los últimos 7 días',
      );

      final fecha = DateTime(2026, 11, 17);
      expect(
        textoDiasParaRetiro(5, fecha),
        'Quedan 5 días para retirarlo (17-11)',
      );
      expect(textoDiasParaRetiro(1, null), 'Queda 1 día para retirarlo');
      expect(textoDiasParaRetiro(0, fecha), 'Hay que retirarlo hoy (17-11)');
      expect(
        textoDiasParaRetiro(-1, fecha),
        'El retiro está atrasado 1 día (17-11)',
      );

      expect(textoCobertura(8, 15), 'El stock alcanza para 8 días');
      expect(textoCobertura(4.5, 20), 'El stock alcanza para 4,5 días');
      expect(textoCobertura(1, 20), 'El stock alcanza para 1 día');
      expect(
        textoCobertura(null, 0),
        'Sin ventas recientes: no se sabe para cuántos días alcanza',
      );

      expect(textoUnidadesEnRiesgo(45, 'UN'), '45 u. no alcanzarían a venderse');
      expect(textoUnidadesEnRiesgo(1, 'UN'), '1 u. no alcanzaría a venderse');
      expect(
        textoUnidadesEnRiesgo(0, 'UN'),
        'Todo alcanzaría a venderse antes del retiro',
      );
      expect(textoParteDelStock(0.375), '38 % del stock');
    });

    test('el nivel siempre lleva la palabra', () {
      expect(textoNivel(NivelRiesgo.alto), 'Riesgo alto');
      expect(textoNivel(NivelRiesgo.medio), 'Riesgo medio');
      expect(textoNivel(NivelRiesgo.bajo), 'Riesgo bajo');
    });
  });
}

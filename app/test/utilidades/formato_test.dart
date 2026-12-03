import 'package:flutter_test/flutter_test.dart';
import 'package:vigiamerma/utilidades/formato.dart';

void main() {
  test('fechas y horas en formato chileno', () {
    final f = DateTime(2026, 3, 5, 9, 7);
    expect(formatearFecha(f), '05-03-2026');
    expect(formatearHora(f), '09:07');
    expect(formatearFechaHora(f), '05-03-2026 09:07');
  });

  test('números con punto de miles y coma decimal', () {
    expect(formatearNumero(0), '0');
    expect(formatearNumero(999), '999');
    expect(formatearNumero(1000), '1.000');
    expect(formatearNumero(1234567), '1.234.567');
    expect(formatearNumero(1234.56, decimales: 1), '1.234,6');
    expect(formatearNumero(-1500), '-1.500');
    expect(formatearNumero(-0.04, decimales: 1), '0,0');
  });

  test('cantidades: KG con 1 decimal y kg, UN entero y u.', () {
    expect(formatearCantidad(22.0, 'UN'), '22 u.');
    expect(formatearCantidad(1250, 'UN'), '1.250 u.');
    expect(formatearCantidad(3.25, 'KG'), '3,3 kg');
    expect(formatearCantidad(0, 'kg'), '0,0 kg');
  });

  test('IR en porcentaje', () {
    expect(formatearPorcentaje(1.0), '100 %');
    expect(formatearPorcentaje(0.375), '38 %');
    expect(formatearPorcentaje(0.1111), '11 %');
    expect(formatearPorcentaje(0), '0 %');
  });

  test('RF-29: texto de retiro según DHR', () {
    expect(textoRetiro(0), 'Retirar hoy');
    expect(textoRetiro(1), 'Retirar mañana');
    expect(textoRetiro(2), 'Retiro en 2 días');
    expect(textoRetiro(-1), 'Retiro atrasado 1 día');
    expect(textoRetiro(-3), 'Retiro atrasado 3 días');
    expect(textoRetiro(null), 'Sin stock');
  });

  test('RF-02: normaliza sin tildes ni mayúsculas', () {
    expect(normalizarTexto('Plátano'), 'platano');
    expect(normalizarTexto('LÁCTEOS'), 'lacteos');
    expect(normalizarTexto('Piña'), 'pina');
    expect(normalizarTexto('Pingüino'), 'pinguino');
  });

  test('pesos chilenos sin decimales', () {
    expect(formatearPesos(0), r'$0');
    expect(formatearPesos(1250), r'$1.250');
    expect(formatearPesos(3000.4), r'$3.000');
    expect(formatearPesos(-500), r'-$500');
  });

  test('días en singular y plural', () {
    expect(textoDias(1), '1 día');
    expect(textoDias(4), '4 días');
    expect(textoDias(0), '0 días');
    expect(textoDias(-1), '-1 día');
  });

  test('fecha corta y cantidad para escribir en un campo', () {
    expect(formatearDiaMes(DateTime(2026, 3, 5)), '05-03');
    expect(cantidadParaCampo(45, 'UN'), '45');
    expect(cantidadParaCampo(1234, 'UN'), '1234'); // sin punto de miles
    expect(cantidadParaCampo(2.5, 'KG'), '2,5');
    expect(cantidadParaCampo(3, 'KG'), '3');
    expect(leerNumero(cantidadParaCampo(1234.5, 'KG')), 1234.5);
  });

  test('RF-39: lee números con coma decimal y punto de miles', () {
    expect(leerNumero('2,5'), 2.5);
    expect(leerNumero(' 10 '), 10);
    expect(leerNumero('1.234,5'), 1234.5);
    expect(leerNumero('12.345.678'), 12345678);
    expect(leerNumero(',5'), 0.5);
    expect(leerNumero('2,'), 2);
    expect(leerNumero(''), isNull);
    expect(leerNumero(','), isNull);
    expect(leerNumero('2,5,1'), isNull);
    expect(leerNumero('2.5'), isNull); // el punto es de miles, no decimal
    expect(leerNumero('abc'), isNull);
    expect(leerNumero('-3'), isNull);
    // Lo que se escribe es lo que se muestra.
    expect(leerNumero(formatearNumero(1234.5, decimales: 1)), 1234.5);
  });
}

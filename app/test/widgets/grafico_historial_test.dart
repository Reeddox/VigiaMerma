import 'package:flutter_test/flutter_test.dart';
import 'package:vigiamerma/widgets/grafico_historial.dart';

void main() {
  test('RF-05: la escala del eje se redondea a un número redondo', () {
    expect(escalaMaxima(0), 1);
    expect(escalaMaxima(20), 20);
    expect(escalaMaxima(23), 25);
    expect(escalaMaxima(37.5), 50);
    expect(escalaMaxima(60), 100);
    expect(escalaMaxima(100), 100);
    expect(escalaMaxima(0.3), closeTo(0.5, 1e-12));
    expect(escalaMaxima(1234), 2000);
  });

  test('RF-05: decimales de los números del eje', () {
    expect(decimalesEje(0), 0);
    expect(decimalesEje(25), 0);
    expect(decimalesEje(12.5), 1);
    expect(decimalesEje(1.25), 2);
  });

  test('RF-05: el toque se traduce al día correcto', () {
    // Área de 100 px desde x = 36, con 4 días (25 px cada uno).
    int? dia(double x) => indiceDia(x, inicio: 36, ancho: 100, cantidad: 4);
    expect(dia(36), 0);
    expect(dia(60), 0);
    expect(dia(61), 1);
    expect(dia(135.9), 3);
    expect(dia(136), 3);
    expect(dia(20), isNull); // sobre los números del eje
    expect(dia(140), isNull);
    expect(indiceDia(50, inicio: 36, ancho: 100, cantidad: 0), isNull);
  });

  test(
    'RF-05: fechas del eje sin superponerse, con la primera y la última',
    () {
      expect(indicesConFecha(0), isEmpty);
      expect(indicesConFecha(1), [0]);
      expect(indicesConFecha(2), [0, 1]);
      expect(indicesConFecha(7), [0, 2, 4, 6]);
      expect(indicesConFecha(30), [0, 5, 10, 15, 20, 25, 29]);
      expect(indicesConFecha(31), [0, 6, 12, 18, 24, 30]);
    },
  );
}

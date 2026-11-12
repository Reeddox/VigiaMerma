import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vigiamerma/modelos/listado_riesgo.dart';
import 'package:vigiamerma/modelos/nivel_riesgo.dart';
import 'package:vigiamerma/servicios/copia_local.dart';

import '../apoyo.dart';
import '../respuestas_api.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('sin copia, leer devuelve null', () async {
    expect(await CopiaLocalListado().leer(), isNull);
  });

  test('guarda el listado con su hora y lo vuelve a leer igual', () async {
    final copia = CopiaLocalListado(reloj: () => ahoraPrueba);

    await copia.guardar(ListadoRiesgo.desdeJson(jsonRiesgo));
    final leida = await copia.leer();

    expect(leida!.guardadoEn, ahoraPrueba);
    expect(leida.listado.fechaCalculo, DateTime(2026, 11, 12));
    expect(leida.listado.productos.length, 3);
    expect(leida.listado.productos[1].categoria, 'Lácteos');
    expect(leida.listado.productos[1].nivel, NivelRiesgo.medio);
  });

  test('guardar reemplaza la copia anterior', () async {
    final copia = CopiaLocalListado(reloj: () => ahoraPrueba);
    await copia.guardar(ListadoRiesgo.desdeJson(jsonRiesgo));
    await copia.guardar(
      ListadoRiesgo.desdeJson({...jsonRiesgo, 'total': 0, 'productos': []}),
    );

    expect((await copia.leer())!.listado.productos, isEmpty);
  });

  test('borrar elimina la copia', () async {
    final copia = CopiaLocalListado();
    await copia.guardar(ListadoRiesgo.desdeJson(jsonRiesgo));

    await copia.borrar();

    expect(await copia.leer(), isNull);
  });

  test('una copia dañada se descarta', () async {
    SharedPreferences.setMockInitialValues({
      CopiaLocalListado.clave: '{no es json',
    });

    expect(await CopiaLocalListado().leer(), isNull);
    final preferencias = await SharedPreferences.getInstance();
    expect(preferencias.getString(CopiaLocalListado.clave), isNull);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:vigiamerma/modelos/alerta.dart';
import 'package:vigiamerma/modelos/historial.dart';
import 'package:vigiamerma/modelos/listado_riesgo.dart';
import 'package:vigiamerma/modelos/nivel_riesgo.dart';
import 'package:vigiamerma/modelos/producto.dart';
import 'package:vigiamerma/modelos/usuario.dart';

import '../respuestas_api.dart';

void main() {
  group('RespuestaLogin', () {
    test('RF-01: lee el token, la expiración y el usuario', () {
      final r = RespuestaLogin.desdeJson(jsonLogin);
      expect(r.token, 'eyJ.prueba');
      expect(r.expiraEn, const Duration(hours: 8));
      expect(r.usuario.nombre, 'Oscar Acevedo');
      expect(r.usuario.rol, 'administrador');
      expect(r.usuario.email, isNull);
    });
  });

  group('ListadoRiesgo', () {
    test('RF-29: lee el listado con nivel, DHR, UR e IR', () {
      final l = ListadoRiesgo.desdeJson(jsonRiesgo);
      expect(l.fechaCalculo, DateTime(2026, 11, 12));
      expect(l.actualizadoEn, DateTime.utc(2026, 11, 12, 5, 5, 10, 123, 456));
      expect(l.total, 3);
      expect(l.resumen.de(NivelRiesgo.alto), 1);
      expect(l.productos.map((p) => p.sku), [
        '20080004',
        '20999999',
        '20500001',
      ]);

      final yogur = l.productos[1];
      expect(yogur.categoria, 'Lácteos');
      expect(yogur.stock, 120.0); // venía como entero
      expect(yogur.ur, 45.0);
      expect(yogur.ir, 0.375);
      expect(yogur.nivel, NivelRiesgo.medio);
      expect(yogur.dhr, 2);
    });

    test('admite producto sin stock (dhr y vencimiento en null)', () {
      final p = ListadoRiesgo.desdeJson(jsonRiesgo).productos.last;
      expect(p.dhr, isNull);
      expect(p.fechaVencimiento, isNull);
      expect(p.lotes, 0);
    });

    test('admite un listado sin cálculo cargado', () {
      final l = ListadoRiesgo.desdeJson({
        'fecha_calculo': null,
        'actualizado_en': null,
        'total': 0,
        'resumen': {'alto': 0, 'medio': 0, 'bajo': 0},
        'productos': [],
      });
      expect(l.fechaCalculo, isNull);
      expect(l.productos, isEmpty);
    });

    test('aJson y desdeJson dan el mismo listado (copia local)', () {
      final original = ListadoRiesgo.desdeJson(jsonRiesgo);
      final copia = ListadoRiesgo.desdeJson(original.aJson());
      expect(copia.fechaCalculo, original.fechaCalculo);
      expect(copia.actualizadoEn, original.actualizadoEn);
      expect(copia.resumen.medio, 1);
      expect(copia.productos.length, 3);
      expect(copia.productos[0].fechaVencimiento, DateTime(2026, 11, 13));
      expect(copia.productos[1].ir, 0.375);
      expect(copia.productos[2].dhr, isNull);
    });

    test('rechaza un nivel desconocido', () {
      final json = Map<String, dynamic>.from(
        (jsonRiesgo['productos'] as List).first as Map,
      )..['nivel'] = 'critico';
      expect(() => ProductoRiesgo.desdeJson(json), throwsFormatException);
    });
  });

  group('DetalleProducto', () {
    test(
      'RF-03, RF-04, RF-27, RF-34: lee indicadores y lotes del 20999998',
      () {
        final d = DetalleProducto.desdeJson(jsonDetalleFefo);
        expect(d.stock, 90);
        expect(d.fechaVencimiento, DateTime(2026, 11, 16));
        expect(d.diasHastaVencimiento, 4);
        expect(d.fechaRetiro, DateTime(2026, 11, 13));
        expect(d.vpd, 20);
        expect(d.dhr, 1);
        expect(d.dc, 4.5);
        expect(d.ur, 10);
        expect(d.ir, 0.1111);
        expect(d.nivel, NivelRiesgo.bajo);
        expect(d.costoUnitario, 300);

        expect(d.lotes.map((l) => l.lote), ['LC-A', 'LC-B']);
        expect(d.lotes[0].unidadesVendibles, 20);
        expect(d.lotes[0].ur, 10);
        expect(d.lotes[1].ur, 0);
        expect(d.lotes[1].fechaRetiro, DateTime(2026, 11, 16));
      },
    );

    test('admite un producto sin cálculo (indicadores en null)', () {
      final d = DetalleProducto.desdeJson(jsonDetalleSinCalculo);
      expect(d.stock, isNull);
      expect(d.vpd, isNull);
      expect(d.dc, isNull);
      expect(d.ir, isNull);
      expect(d.nivel, isNull);
      expect(d.marca, isNull);
      expect(d.lotes, isEmpty);
    });
  });

  test('RF-02: ProductoBusqueda lee el resultado de la búsqueda', () {
    final p = ProductoBusqueda.desdeJson(jsonBusqueda.first);
    expect(p.sku, '20999999');
    expect(p.marca, 'Control');
    expect(p.nivel, NivelRiesgo.medio);
  });

  test('RF-05: Historial lee los días, con stock en null', () {
    final h = Historial.desdeJson(jsonHistorial);
    expect(h.desde, DateTime(2026, 10, 13));
    expect(h.dias.length, 2);
    expect(h.dias[0].ventas, 20);
    expect(h.dias[1].stock, isNull);
    expect(h.dias[1].merma, 2.5);
  });

  test('RF-36: Alerta lee su estado', () {
    final a = Alerta.desdeJson(jsonAlerta);
    expect(a.alertaId, 7);
    expect(a.estado, EstadoAlerta.pendiente);
    expect(a.unidadesRiesgo, 22);
    expect(a.atendidaPor, isNull);
    expect(a.actualizadaEn, DateTime.utc(2026, 11, 12, 5, 5, 10, 500));
    expect(a.area, 'frutas_verduras');
    expect(a.unidadMedida, 'UN');
    expect(a.origen, OrigenAlerta.automatica);
    expect(a.instruccion, isNull);
    expect(a.accion, isNull);
  });

  group('Áreas y alertas de la jefatura', () {
    test('RF-37: el usuario trae sus áreas y las conserva en aJson', () {
      final u = Usuario.desdeJson(jsonUsuarioCarnes);
      expect(u.areas.single.codigo, 'carnes');
      expect(u.areas.single.nombre, 'Carnes');
      expect(u.esOperativo, isTrue);
      expect(u.sinAreas, isFalse);
      expect(u.puedeGestionar, isFalse);

      final copia = Usuario.desdeJson(u.aJson());
      expect(copia.areas.map((a) => a.nombre), ['Carnes']);
    });

    test('RF-37: una sesión guardada antes de las áreas se lee sin áreas', () {
      final antiguo = Map<String, dynamic>.from(jsonUsuarioCarnes)
        ..remove('areas');
      expect(Usuario.desdeJson(antiguo).areas, isEmpty);
    });

    test('RF-37, RF-38: texto de las áreas según el rol', () {
      expect(Usuario.desdeJson(jsonUsuarioCarnes).textoAreas(), 'Carnes');
      expect(
        Usuario.desdeJson(jsonUsuarioSinAreas).textoAreas(),
        'Sin áreas asignadas',
      );
      expect(Usuario.desdeJson(jsonUsuarioSinAreas).sinAreas, isTrue);
      expect(
        Usuario.desdeJson(jsonUsuarioJefa).textoAreas(),
        'Ve todas las áreas',
      );
      expect(Usuario.desdeJson(jsonUsuarioJefa).puedeGestionar, isTrue);
      final todas = Usuario.desdeJson({
        ...jsonUsuarioCarnes,
        'areas': jsonAreas,
      });
      expect(todas.textoAreas(totalAreas: 3), 'Todas las áreas');
      expect(todas.textoAreas(), 'Carnes, Frutas y verduras, Lácteos');
    });

    test('RF-39: Alerta lee la instrucción de la jefatura', () {
      final a = Alerta.desdeJson(jsonAlertaJefatura);
      expect(a.origen, OrigenAlerta.jefatura);
      expect(a.instruccion, Instruccion.retirar);
      expect(a.comentario, 'Retirar antes de abrir');
      expect(a.lote, 'LC-1');
      expect(a.enviadaPor, 'Jefa de Departamento');
      expect(a.enviadaEn, DateTime.utc(2026, 11, 12, 11, 15));
    });

    test('RF-39: Alerta lee la acción registrada al atenderla', () {
      final a = Alerta.desdeJson(jsonAlertaAtendida);
      expect(a.estado, EstadoAlerta.atendida);
      expect(a.accion, AccionAlerta.rebaja);
      expect(a.unidadesAccion, 2.5);
      expect(a.comentarioAtencion, 'Rebajado al 50 %');
      expect(a.unidadMedida, 'KG');
    });

    test('RF-39: "sin_accion" de la API es AccionAlerta.sinAccion', () {
      final a = Alerta.desdeJson({
        ...jsonAlertaAtendida,
        'accion': 'sin_accion',
        'unidades_accion': null,
      });
      expect(a.accion, AccionAlerta.sinAccion);
      expect(AccionAlerta.sinAccion.json, 'sin_accion');
      expect(AccionAlerta.sinAccion.etiqueta, 'Sin acción');
    });

    test('rechaza origen, instrucción o acción desconocidos', () {
      expect(
        () => Alerta.desdeJson({...jsonAlerta, 'origen': 'manual'}),
        throwsFormatException,
      );
      expect(
        () => Alerta.desdeJson({...jsonAlerta, 'instruccion': 'tirar'}),
        throwsFormatException,
      );
      expect(
        () => Alerta.desdeJson({...jsonAlerta, 'accion': 'botar'}),
        throwsFormatException,
      );
    });
  });
}

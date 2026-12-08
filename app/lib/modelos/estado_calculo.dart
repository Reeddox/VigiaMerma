/// Estado del cálculo del índice de un producto (campo `estado_calculo` de la API).
///
/// - [completo]: la VPD usa los n días de la ventana.
/// - [parcial]: la VPD usa menos días (producto nuevo o con días sin inventario).
/// - [sinHistorial]: ningún día con inventario en la ventana; el producto no
///   tiene índice (VPD, UR, IR y nivel vienen en `null`).
enum EstadoCalculo {
  completo('completo'),
  parcial('parcial'),
  sinHistorial('sin_historial');

  const EstadoCalculo(this.json);

  /// Valor que usa la API.
  final String json;

  /// `null` si el valor falta (API anterior al cambio) o no se reconoce.
  static EstadoCalculo? desdeJsonONulo(Object? valor) {
    for (final e in values) {
      if (e.json == valor) return e;
    }
    return null;
  }
}

/// De dónde salen los días de anticipación del producto (campo `origen_dias`).
enum OrigenDias {
  /// Fila de la tabla de retiro de la tienda.
  tabla('tabla'),

  /// Valor de respaldo del área (el producto no tiene una fila clara en la tabla).
  respaldo('respaldo'),

  /// El producto no tiene días propios: usa el calendario de su categoría.
  area('area');

  const OrigenDias(this.json);

  final String json;

  static OrigenDias? desdeJsonONulo(Object? valor) {
    for (final o in values) {
      if (o.json == valor) return o;
    }
    return null;
  }
}

/// Nivel de riesgo de merma de un producto, según su índice de riesgo (IR).
enum NivelRiesgo {
  bajo,
  medio,
  alto;

  /// Convierte el texto de la API (`"bajo"`, `"medio"` o `"alto"`).
  static NivelRiesgo desdeJson(Object? valor) {
    for (final nivel in values) {
      if (nivel.name == valor) return nivel;
    }
    throw FormatException('Nivel de riesgo desconocido: $valor');
  }

  /// Igual que [desdeJson], pero admite `null` (producto sin cálculo).
  static NivelRiesgo? desdeJsonONulo(Object? valor) =>
      valor == null ? null : desdeJson(valor);
}

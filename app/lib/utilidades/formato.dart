/// Formatos chilenos para mostrar datos: fechas `dd-mm-aaaa`, punto de miles y
/// coma decimal. Sin `intl`, porque bastan unas pocas funciones.
library;

String _dos(int n) => n.toString().padLeft(2, '0');

/// `12-11-2026`.
String formatearFecha(DateTime fecha) =>
    '${_dos(fecha.day)}-${_dos(fecha.month)}-${fecha.year}';

/// Fecha corta, sin el año, para las frases: `13-11`.
String formatearDiaMes(DateTime fecha) =>
    '${_dos(fecha.day)}-${_dos(fecha.month)}';

/// `02:05`.
String formatearHora(DateTime fecha) =>
    '${_dos(fecha.hour)}:${_dos(fecha.minute)}';

/// `12-11-2026 02:05`.
String formatearFechaHora(DateTime fecha) =>
    '${formatearFecha(fecha)} ${formatearHora(fecha)}';

/// Número con punto de miles y coma decimal: `1.234,5`.
String formatearNumero(num valor, {int decimales = 0}) {
  final texto = valor.abs().toStringAsFixed(decimales);
  final partes = texto.split('.');
  final entero = partes[0];

  final conMiles = StringBuffer();
  for (var i = 0; i < entero.length; i++) {
    if (i > 0 && (entero.length - i) % 3 == 0) conMiles.write('.');
    conMiles.write(entero[i]);
  }
  final resultado = decimales > 0
      ? '$conMiles,${partes[1]}'
      : conMiles.toString();
  // Evita "-0" cuando el redondeo deja el número en cero.
  final esNegativo = valor < 0 && double.parse(texto) != 0;
  return esNegativo ? '-$resultado' : resultado;
}

/// Lee un número escrito al estilo chileno, el inverso de [formatearNumero]:
/// `2,5` → 2.5 y `1.234,5` → 1234.5. Devuelve `null` si el texto está vacío
/// o no es un número.
double? leerNumero(String texto) {
  final limpio = texto.trim().replaceAll(' ', '');
  if (limpio.isEmpty) return null;
  final partes = limpio.split(',');
  if (partes.length > 2) return null;
  // El punto solo se acepta como separador de miles: 1.234 o 12.345.678.
  final entero = partes[0];
  if (entero.contains('.') &&
      !RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(entero)) {
    return null;
  }
  final normalizado =
      entero.replaceAll('.', '') + (partes.length == 2 ? '.${partes[1]}' : '');
  if (!RegExp(r'^\d*(\.\d*)?$').hasMatch(normalizado) ||
      !RegExp(r'\d').hasMatch(normalizado)) {
    return null;
  }
  return double.tryParse(normalizado);
}

bool esKilos(String unidadMedida) => unidadMedida.toUpperCase() == 'KG';

/// Cantidad para escribirla en un campo de texto: sin punto de miles (el
/// campo lo convertiría en coma decimal) y sin `,0` de sobra. Por unidad,
/// entera: `45`; por kilo, con un decimal: `2,5`.
String cantidadParaCampo(double valor, String unidadMedida) {
  if (!esKilos(unidadMedida)) return valor.round().toString();
  final texto = valor.toStringAsFixed(1);
  return texto.endsWith('.0')
      ? texto.substring(0, texto.length - 2)
      : texto.replaceAll('.', ',');
}

/// Cantidad con su unidad: `KG` con 1 decimal y `kg`; `UN` entero y `u.`.
String formatearCantidad(num valor, String unidadMedida) =>
    esKilos(unidadMedida)
    ? '${formatearNumero(valor, decimales: 1)} kg'
    : '${formatearNumero(valor)} u.';

/// Índice entre 0 y 1 como porcentaje entero: `0.375` → `38 %`.
String formatearPorcentaje(double fraccion) =>
    '${formatearNumero(fraccion * 100)} %';

/// Texto de retiro según los días hasta el retiro (DHR).
String textoRetiro(int? dhr) {
  if (dhr == null) return 'Sin stock';
  if (dhr < 0) {
    final atraso = -dhr;
    return 'Retiro atrasado $atraso ${atraso == 1 ? 'día' : 'días'}';
  }
  return switch (dhr) {
    0 => 'Retirar hoy',
    1 => 'Retirar mañana',
    _ => 'Retiro en $dhr días',
  };
}

const _sinTildes = {
  'á': 'a',
  'à': 'a',
  'ä': 'a',
  'â': 'a',
  'é': 'e',
  'è': 'e',
  'ë': 'e',
  'ê': 'e',
  'í': 'i',
  'ì': 'i',
  'ï': 'i',
  'î': 'i',
  'ó': 'o',
  'ò': 'o',
  'ö': 'o',
  'ô': 'o',
  'ú': 'u',
  'ù': 'u',
  'ü': 'u',
  'û': 'u',
  'ñ': 'n',
};

/// Minúsculas y sin tildes, para buscar sin distinguir unas ni otras:
/// `"Plátano"` → `"platano"`.
String normalizarTexto(String texto) {
  final minusculas = texto.toLowerCase();
  final resultado = StringBuffer();
  for (final letra in minusculas.split('')) {
    resultado.write(_sinTildes[letra] ?? letra);
  }
  return resultado.toString();
}

/// Pesos chilenos, sin decimales: `$1.250`.
String formatearPesos(num valor) {
  final texto = formatearNumero(valor);
  return texto.startsWith('-') ? '-\$${texto.substring(1)}' : '\$$texto';
}

/// Cantidad de días: `1 día`, `4 días`.
String textoDias(int dias) => '$dias ${dias.abs() == 1 ? 'día' : 'días'}';

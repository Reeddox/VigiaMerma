/// Funciones de apoyo para leer y escribir el JSON de la API.
///
/// La API manda los números a veces como entero (`90`) y a veces con decimal
/// (`90.0`), y las fechas como texto `AAAA-MM-DD`. Estas funciones lo
/// normalizan para que los modelos no repitan esa lógica.
library;

/// Convierte un número JSON (entero o decimal) a `double`.
double leerDouble(Object? valor) => (valor as num).toDouble();

/// Igual que [leerDouble], pero admite `null`.
double? leerDoubleONulo(Object? valor) => (valor as num?)?.toDouble();

/// Lee una fecha `AAAA-MM-DD` como medianoche en hora local.
DateTime leerFecha(Object? valor) => DateTime.parse(valor as String);

/// Igual que [leerFecha], pero admite `null`.
DateTime? leerFechaONula(Object? valor) =>
    valor == null ? null : leerFecha(valor);

/// Lee una fecha con hora y zona horaria (por ejemplo,
/// `2026-11-12T02:05:10.123456-03:00`). Dart la deja en UTC; para mostrarla se
/// usa `toLocal()`.
DateTime leerFechaHora(Object? valor) => DateTime.parse(valor as String);

/// Igual que [leerFechaHora], pero admite `null`.
DateTime? leerFechaHoraONula(Object? valor) =>
    valor == null ? null : leerFechaHora(valor);

/// Escribe una fecha como `AAAA-MM-DD`, el formato que usa la API.
String escribirFecha(DateTime fecha) {
  final mes = fecha.month.toString().padLeft(2, '0');
  final dia = fecha.day.toString().padLeft(2, '0');
  return '${fecha.year.toString().padLeft(4, '0')}-$mes-$dia';
}

/// Lee una lista JSON y convierte cada elemento con [convertir].
List<T> leerLista<T>(
  Object? valor,
  T Function(Map<String, dynamic>) convertir,
) => (valor as List).map((e) => convertir(e as Map<String, dynamic>)).toList();

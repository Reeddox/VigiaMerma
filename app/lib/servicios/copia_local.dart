import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../modelos/listado_riesgo.dart';

/// Un listado guardado y el momento en que se guardó.
class ListadoGuardado {
  const ListadoGuardado({required this.listado, required this.guardadoEn});

  final ListadoRiesgo listado;
  final DateTime guardadoEn;
}

/// Copia local del último listado priorizado, para mostrarlo sin conexión.
///
/// Se guarda como un solo texto JSON en `shared_preferences`:
/// `{"guardado_en": "...", "listado": {...la respuesta de /riesgo...}}`.
class CopiaLocalListado {
  CopiaLocalListado({DateTime Function()? reloj})
    : _reloj = reloj ?? DateTime.now;

  static const clave = 'copia_listado_riesgo';

  final DateTime Function() _reloj;

  /// Reemplaza la copia por [listado], con la hora actual.
  Future<void> guardar(ListadoRiesgo listado) async {
    try {
      final preferencias = await SharedPreferences.getInstance();
      await preferencias.setString(
        clave,
        jsonEncode({
          'guardado_en': _reloj().toUtc().toIso8601String(),
          'listado': listado.aJson(),
        }),
      );
    } catch (_) {
      // Si no se puede guardar, la app sigue funcionando con conexión.
    }
  }

  /// Devuelve la copia, o `null` si no hay o está dañada.
  Future<ListadoGuardado?> leer() async {
    try {
      final preferencias = await SharedPreferences.getInstance();
      final texto = preferencias.getString(clave);
      if (texto == null) return null;
      final json = jsonDecode(texto) as Map<String, dynamic>;
      return ListadoGuardado(
        listado: ListadoRiesgo.desdeJson(
          json['listado'] as Map<String, dynamic>,
        ),
        guardadoEn: DateTime.parse(json['guardado_en'] as String).toLocal(),
      );
    } catch (_) {
      await borrar();
      return null;
    }
  }

  /// Borra la copia (al cerrar sesión).
  Future<void> borrar() async {
    try {
      final preferencias = await SharedPreferences.getInstance();
      await preferencias.remove(clave);
    } catch (_) {
      // Nada más que hacer.
    }
  }
}

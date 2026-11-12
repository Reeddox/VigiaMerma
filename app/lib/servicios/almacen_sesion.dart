import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../modelos/usuario.dart';

/// Datos de una sesión guardada en el teléfono.
class SesionGuardada {
  const SesionGuardada({
    required this.token,
    required this.usuario,
    required this.expiraEn,
  });

  final String token;
  final Usuario usuario;

  /// Momento en que el token deja de ser válido.
  final DateTime expiraEn;
}

/// Dónde se guarda la sesión entre una apertura de la app y la siguiente.
///
/// Es una interfaz para que las pruebas usen una versión en memoria.
abstract interface class AlmacenSesion {
  /// Devuelve la sesión guardada, o `null` si no hay ninguna o está dañada.
  Future<SesionGuardada?> leer();

  Future<void> guardar(SesionGuardada sesion);

  Future<void> borrar();
}

/// Guarda la sesión con `flutter_secure_storage`, que en Android cifra los
/// datos con una clave del Android Keystore.
class AlmacenSesionSeguro implements AlmacenSesion {
  AlmacenSesionSeguro([FlutterSecureStorage? almacen])
    : _almacen = almacen ?? const FlutterSecureStorage();

  final FlutterSecureStorage _almacen;

  static const _claveToken = 'token';
  static const _claveUsuario = 'usuario';
  static const _claveExpira = 'expira_en';

  @override
  Future<SesionGuardada?> leer() async {
    try {
      final token = await _almacen.read(key: _claveToken);
      final usuario = await _almacen.read(key: _claveUsuario);
      final expira = await _almacen.read(key: _claveExpira);
      if (token == null || usuario == null || expira == null) return null;
      return SesionGuardada(
        token: token,
        usuario: Usuario.desdeJson(jsonDecode(usuario) as Map<String, dynamic>),
        expiraEn: DateTime.parse(expira).toLocal(),
      );
    } catch (_) {
      // Datos dañados o que no se pueden descifrar (por ejemplo, tras
      // restaurar un respaldo): se descartan y se pide iniciar sesión.
      await borrar();
      return null;
    }
  }

  @override
  Future<void> guardar(SesionGuardada sesion) async {
    await _almacen.write(key: _claveToken, value: sesion.token);
    await _almacen.write(
      key: _claveUsuario,
      value: jsonEncode(sesion.usuario.aJson()),
    );
    await _almacen.write(
      key: _claveExpira,
      value: sesion.expiraEn.toUtc().toIso8601String(),
    );
  }

  @override
  Future<void> borrar() async {
    try {
      await _almacen.delete(key: _claveToken);
      await _almacen.delete(key: _claveUsuario);
      await _almacen.delete(key: _claveExpira);
    } catch (_) {
      // Si no se puede borrar, el token igual se descarta en memoria.
    }
  }
}

import 'package:flutter/foundation.dart';

import '../modelos/alerta.dart';
import '../servicios/cliente_api.dart';
import '../servicios/errores_api.dart';

/// Estado de la pantalla de alertas (RF-36): la lista del último cálculo y
/// las alertas que se están marcando en este momento.
class EstadoAlertas extends ChangeNotifier {
  EstadoAlertas({required this.api});

  final ClienteApi api;

  List<Alerta>? _alertas;
  bool _cargando = false;
  String? _error;
  bool _desechado = false;
  final Set<int> _enProceso = {};

  /// Alertas mostradas; `null` si todavía no se han cargado.
  List<Alerta>? get alertas => _alertas;
  bool get cargando => _cargando;

  /// Error de la última carga.
  String? get error => _error;

  /// `true` mientras se envía el cambio de estado de [alertaId].
  bool enProceso(int alertaId) => _enProceso.contains(alertaId);

  /// Pide la lista a la API (al abrir la pantalla y al deslizar hacia abajo).
  Future<void> cargar() async {
    if (_cargando) return;
    _cargando = true;
    _error = null;
    notifyListeners();
    try {
      final alertas = await api.obtenerAlertas();
      if (_desechado) return;
      _alertas = alertas;
    } on ErrorNoAutorizado {
      // La Sesion ya se está cerrando y esta pantalla se va a desmontar.
    } on ErrorApi catch (e) {
      if (!_desechado) _error = e.mensaje;
    } finally {
      _cargando = false;
      if (!_desechado) notifyListeners();
    }
  }

  /// Marca la alerta como revisada o atendida con `PATCH /alertas/{id}` y
  /// reemplaza solo esa alerta por la que devuelve la API, sin recargar la
  /// lista.
  ///
  /// Devuelve `null` si funcionó, o el mensaje de error para mostrarlo.
  Future<String?> cambiarEstado(Alerta alerta, EstadoAlerta estado) async {
    final id = alerta.alertaId;
    if (_enProceso.contains(id)) return null;
    _enProceso.add(id);
    notifyListeners();
    try {
      final actualizada = await api.cambiarEstadoAlerta(id, estado);
      if (_desechado) return null;
      final alertas = _alertas;
      if (alertas != null) {
        _alertas = [
          for (final a in alertas) a.alertaId == id ? actualizada : a,
        ];
      }
      return null;
    } on ErrorNoAutorizado {
      return null;
    } on ErrorApi catch (e) {
      return e.mensaje;
    } finally {
      _enProceso.remove(id);
      if (!_desechado) notifyListeners();
    }
  }

  @override
  void dispose() {
    _desechado = true;
    super.dispose();
  }
}

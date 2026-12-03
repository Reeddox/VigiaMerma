import 'package:flutter/foundation.dart';

import '../modelos/alerta.dart';
import '../modelos/area.dart';
import '../modelos/listado_riesgo.dart';
import '../servicios/cliente_api.dart';
import '../servicios/errores_api.dart';
import '../utilidades/formato.dart';

/// Estado de las alertas (RF-36, RF-39): la lista, las secciones "Por hacer"
/// y "Hechas", el filtro por área, el número de la barra inferior y las
/// alertas que se están marcando en este momento.
///
/// Lo crea la pantalla principal al abrir la app, para que el número de la
/// barra inferior esté desde el inicio.
///
/// El filtro por área se aplica en el teléfono sobre la lista ya cargada,
/// igual que los filtros del listado: es inmediato y no vuelve a llamar a la
/// API. La API ya entrega al rol operativo solo las alertas de sus áreas.
class EstadoAlertas extends ChangeNotifier {
  EstadoAlertas({required this.api, this.buscarProducto});

  final ClienteApi api;

  /// Busca el producto de una alerta en el listado de riesgo, que trae los
  /// datos actuales: unidades en riesgo, nivel y días para el retiro. Si no
  /// está (o el listado no cargó), se usan los datos de la alerta.
  final ProductoRiesgo? Function(String sku)? buscarProducto;

  ProductoRiesgo? producto(Alerta alerta) => buscarProducto?.call(alerta.sku);

  /// Alertas sin atender (pendientes y vistas), de todas las áreas: el
  /// número de la barra inferior.
  int get sinAtender =>
      _alertas?.where((a) => a.estado != EstadoAlerta.atendida).length ?? 0;

  /// "Por hacer": primero las de la jefatura (la más reciente arriba) y
  /// después las automáticas por días para el retiro (atrasadas primero) y,
  /// con los mismos días, las de más unidades en riesgo.
  List<Alerta> get porHacer {
    final lista = (visibles ?? const <Alerta>[])
        .where((a) => a.estado != EstadoAlerta.atendida)
        .toList();
    int dhr(Alerta a) => producto(a)?.dhr ?? 1 << 30;
    double ur(Alerta a) => producto(a)?.ur ?? a.unidadesRiesgo;
    lista.sort((a, b) {
      final jefaturaA = a.origen == OrigenAlerta.jefatura;
      final jefaturaB = b.origen == OrigenAlerta.jefatura;
      if (jefaturaA != jefaturaB) return jefaturaA ? -1 : 1;
      if (jefaturaA) {
        return (b.enviadaEn ?? b.actualizadaEn).compareTo(
          a.enviadaEn ?? a.actualizadaEn,
        );
      }
      final porDias = dhr(a).compareTo(dhr(b));
      if (porDias != 0) return porDias;
      final porUr = ur(b).compareTo(ur(a));
      if (porUr != 0) return porUr;
      return a.alertaId.compareTo(b.alertaId);
    });
    return lista;
  }

  /// "Hechas": las atendidas, la más reciente arriba.
  List<Alerta> get hechas =>
      (visibles ?? const <Alerta>[])
          .where((a) => a.estado == EstadoAlerta.atendida)
          .toList()
        ..sort((a, b) => b.actualizadaEn.compareTo(a.actualizadaEn));

  List<Alerta>? _alertas;
  bool _cargando = false;
  String? _error;
  bool _desechado = false;
  String? _area;
  final Set<int> _enProceso = {};

  /// Todas las alertas recibidas; `null` si todavía no se han cargado.
  List<Alerta>? get alertas => _alertas;

  /// Alertas que cumplen el filtro por área.
  List<Alerta>? get visibles {
    final alertas = _alertas;
    if (alertas == null || _area == null) return alertas;
    return alertas.where((a) => a.area == _area).toList();
  }

  bool get cargando => _cargando;

  /// Error de la última carga.
  String? get error => _error;

  /// Código del área elegida en el filtro; `null` muestra todas.
  String? get area => _area;

  /// Áreas que tienen alertas en la lista, ordenadas por nombre.
  List<Area> get areas {
    final unicas = <String, Area>{
      for (final a in _alertas ?? const <Alerta>[])
        a.area: Area(codigo: a.area, nombre: a.categoria),
    }.values.toList();
    unicas.sort(
      (a, b) => normalizarTexto(a.nombre).compareTo(normalizarTexto(b.nombre)),
    );
    return unicas;
  }

  /// `true` mientras se envía el cambio de estado de [alertaId].
  bool enProceso(int alertaId) => _enProceso.contains(alertaId);

  void elegirArea(String? codigo) {
    _area = codigo;
    notifyListeners();
  }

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
      // Si el área elegida ya no tiene alertas, se quita el filtro.
      if (_area != null && !alertas.any((a) => a.area == _area)) _area = null;
    } on ErrorNoAutorizado {
      // La Sesion ya se está cerrando y esta pantalla se va a desmontar.
    } on ErrorApi catch (e) {
      if (!_desechado) _error = e.mensaje;
    } finally {
      _cargando = false;
      if (!_desechado) notifyListeners();
    }
  }

  /// Marca como vista (revisada, RF-36) una alerta pendiente. Se hace sola al
  /// abrir el detalle desde la alerta; si falla, no se avisa, porque el
  /// trabajador no la pidió.
  Future<void> marcarVista(Alerta alerta) async {
    if (alerta.estado != EstadoAlerta.pendiente) return;
    await _cambiar(alerta, () => api.marcarRevisada(alerta.alertaId));
  }

  /// Marca la alerta como atendida con la acción realizada (RF-39).
  ///
  /// Devuelve `null` si funcionó, o el mensaje de error para mostrarlo.
  Future<String?> atender(
    Alerta alerta, {
    required AccionAlerta accion,
    double? unidades,
    String? comentario,
  }) => _cambiar(
    alerta,
    () => api.marcarAtendida(
      alerta.alertaId,
      accion: accion,
      unidades: unidades,
      comentario: comentario,
    ),
  );

  /// Envía el cambio y reemplaza solo esa alerta por la que devuelve la API,
  /// sin recargar la lista.
  Future<String?> _cambiar(
    Alerta alerta,
    Future<Alerta> Function() solicitud,
  ) async {
    final id = alerta.alertaId;
    if (_enProceso.contains(id)) return null;
    _enProceso.add(id);
    notifyListeners();
    try {
      final actualizada = await solicitud();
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

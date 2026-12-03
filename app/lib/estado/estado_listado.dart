import 'package:flutter/foundation.dart';

import '../modelos/listado_riesgo.dart';
import '../modelos/nivel_riesgo.dart';
import '../servicios/cliente_api.dart';
import '../servicios/copia_local.dart';
import '../servicios/errores_api.dart';
import '../utilidades/formato.dart';
import '../utilidades/lenguaje.dart';

/// Estado de la pantalla del listado priorizado: los datos, de dónde vienen
/// (API o copia local) y los filtros elegidos.
///
/// Se pide el listado completo una vez y se filtra en el teléfono. Así los
/// filtros son inmediatos y funcionan igual sin conexión.
class EstadoListado extends ChangeNotifier {
  EstadoListado({required this.api, required this.copia});

  /// Máximo que admite la API.
  static const limite = 1000;

  final ClienteApi api;
  final CopiaLocalListado copia;

  ListadoRiesgo? _listado;
  List<ProductoRiesgo> _ordenados = const [];
  DateTime? _guardadoEn;
  bool _cargando = false;
  String? _error;
  bool _desechado = false;

  final Set<NivelRiesgo> _niveles = {};
  String? _categoria;
  String _busqueda = '';

  /// Listado mostrado; `null` si todavía no hay ninguno.
  ListadoRiesgo? get listado => _listado;

  /// Si no es `null`, el listado viene de la copia local guardada a esa hora.
  DateTime? get guardadoEn => _guardadoEn;
  bool get sinConexion => _guardadoEn != null;
  bool get cargando => _cargando;

  /// Error de la última carga.
  String? get error => _error;

  Set<NivelRiesgo> get niveles => Set.unmodifiable(_niveles);
  String? get categoria => _categoria;
  String get busqueda => _busqueda;
  bool get hayFiltros =>
      _niveles.isNotEmpty || _categoria != null || _busqueda.isNotEmpty;

  /// Categorías presentes en el listado, en orden alfabético.
  List<String> get categorias {
    final unicas = {for (final p in _ordenados) p.categoria}.toList();
    unicas.sort((a, b) => normalizarTexto(a).compareTo(normalizarTexto(b)));
    return unicas;
  }

  /// Productos que cumplen la categoría y la búsqueda (sin mirar el nivel).
  Iterable<ProductoRiesgo> get _segunCategoriaYBusqueda {
    final texto = normalizarTexto(_busqueda.trim());
    return _ordenados.where(
      (p) =>
          (_categoria == null || p.categoria == _categoria) &&
          (texto.isEmpty ||
              p.sku.contains(texto) ||
              normalizarTexto(p.descripcion).contains(texto)),
    );
  }

  /// Conteo de un nivel, con los demás filtros aplicados.
  int conteo(NivelRiesgo nivel) =>
      _segunCategoriaYBusqueda.where((p) => p.nivel == nivel).length;

  /// Productos a mostrar, de mayor a menor IR.
  List<ProductoRiesgo> get productos => _segunCategoriaYBusqueda
      .where((p) => _niveles.isEmpty || _niveles.contains(p.nivel))
      .toList();

  /// Los productos a mostrar, agrupados por cuándo hay que actuar.
  List<SeccionUrgencia> get secciones => agruparPorUrgencia(productos);

  /// Producto del listado completo (sin filtros) con ese SKU, o `null`. Las
  /// alertas lo usan para mostrar las unidades, el nivel y la fecha de
  /// retiro actuales.
  ProductoRiesgo? producto(String sku) => _porSku[sku];
  Map<String, ProductoRiesgo> _porSku = const {};

  /// Fecha de retiro de [p], según la fecha del cálculo.
  DateTime? fechaRetiro(ProductoRiesgo p) =>
      fechaRetiroDe(_listado?.fechaCalculo, p.dhr);

  void alternarNivel(NivelRiesgo nivel) {
    if (!_niveles.remove(nivel)) _niveles.add(nivel);
    notifyListeners();
  }

  void elegirCategoria(String? categoria) {
    _categoria = categoria;
    notifyListeners();
  }

  void buscar(String texto) {
    _busqueda = texto;
    notifyListeners();
  }

  void limpiarFiltros() {
    _niveles.clear();
    _categoria = null;
    _busqueda = '';
    notifyListeners();
  }

  /// Pide el listado a la API. Si no hay conexión, muestra la copia local.
  Future<void> cargar() async {
    if (_cargando) return;
    _cargando = true;
    notifyListeners();

    // Si la sesión se cierra mientras se espera, la respuesta se descarta para
    // no volver a guardar una copia que el cierre de sesión ya borró.
    final token = api.token;
    bool descartar() => _desechado || api.token != token;

    try {
      final nuevo = await api.obtenerRiesgo(limite: limite);
      if (descartar()) return;
      _mostrar(nuevo, guardadoEn: null);
      await copia.guardar(nuevo);
    } on ErrorSinConexion catch (e) {
      final guardado = await copia.leer();
      if (descartar()) return;
      if (guardado != null) {
        _mostrar(guardado.listado, guardadoEn: guardado.guardadoEn);
      } else {
        _error = e.mensaje;
      }
    } on ErrorNoAutorizado {
      // La Sesion ya se está cerrando y esta pantalla se va a desmontar.
    } on ErrorServidor catch (e) {
      if (!descartar()) _error = e.mensaje;
    } finally {
      _cargando = false;
      if (!_desechado) notifyListeners();
    }
  }

  void _mostrar(ListadoRiesgo nuevo, {required DateTime? guardadoEn}) {
    _listado = nuevo;
    _ordenados = ordenarPorRiesgo(nuevo.productos);
    _porSku = {for (final p in nuevo.productos) p.sku: p};
    _guardadoEn = guardadoEn;
    _error = null;
    // Si la categoría elegida ya no existe, se quita el filtro.
    if (_categoria != null &&
        !_ordenados.any((p) => p.categoria == _categoria)) {
      _categoria = null;
    }
  }

  @override
  void dispose() {
    _desechado = true;
    super.dispose();
  }
}

/// Ordena de mayor a menor IR. Con igual IR, primero el que hay que retirar
/// antes y, si no, el de más unidades en riesgo. La API ya los manda
/// ordenados por IR; esto lo garantiza también para la copia local.
List<ProductoRiesgo> ordenarPorRiesgo(List<ProductoRiesgo> productos) {
  final copia = [...productos];
  copia.sort((a, b) {
    final porIr = b.ir.compareTo(a.ir);
    if (porIr != 0) return porIr;
    final porDhr = (a.dhr ?? 1 << 30).compareTo(b.dhr ?? 1 << 30);
    if (porDhr != 0) return porDhr;
    final porUr = b.ur.compareTo(a.ur);
    if (porUr != 0) return porUr;
    return a.sku.compareTo(b.sku);
  });
  return copia;
}

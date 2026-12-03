/// Un área de la tienda: una categoría de productos (RF-37).
class Area {
  const Area({required this.codigo, required this.nombre});

  /// Código de la categoría, por ejemplo `lacteos`.
  final String codigo;

  /// Nombre para mostrar, por ejemplo `Lácteos`.
  final String nombre;

  factory Area.desdeJson(Map<String, dynamic> json) =>
      Area(codigo: json['codigo'] as String, nombre: json['nombre'] as String);

  Map<String, dynamic> aJson() => {'codigo': codigo, 'nombre': nombre};

  @override
  bool operator ==(Object other) => other is Area && other.codigo == codigo;

  @override
  int get hashCode => codigo.hashCode;

  @override
  String toString() => 'Area($codigo)';
}

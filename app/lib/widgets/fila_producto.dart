import 'package:flutter/material.dart';

import '../modelos/listado_riesgo.dart';
import '../utilidades/lenguaje.dart';
import 'nivel.dart';

/// Una tarjeta del listado (RF-29): el nombre y la acción en grande ("Retirar
/// 22 u. hoy"), y debajo el nivel en color y palabra, el área y la parte del
/// stock en riesgo.
class FilaProducto extends StatelessWidget {
  const FilaProducto({
    super.key,
    required this.producto,
    required this.fechaRetiro,
    this.alTocar,
  });

  final ProductoRiesgo producto;

  /// Fecha de retiro del producto, para la frase; `null` si no se conoce.
  final DateTime? fechaRetiro;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final p = producto;
    final secundario = tema.textTheme.bodyMedium?.copyWith(
      color: tema.colorScheme.onSurfaceVariant,
    );
    final frase = fraseAccion(
      ur: p.ur,
      unidadMedida: p.unidadMedida,
      dhr: p.dhr,
      fechaRetiro: fechaRetiro,
      stock: p.stock,
    );

    return Card(
      key: ValueKey('producto_${p.sku}'),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alTocar,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: colorNivel(p.nivel), width: 6),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                p.descripcion,
                style: tema.textTheme.titleMedium,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                frase,
                key: ValueKey('accion_${p.sku}'),
                style: tema.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  MarcaNivel(p.nivel),
                  Text('· ${p.categoria}', style: secundario),
                  if (p.ur > 0)
                    Text('· ${textoParteDelStock(p.ir)}', style: secundario),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

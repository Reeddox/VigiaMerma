import 'package:flutter/material.dart';

import '../modelos/listado_riesgo.dart';
import '../utilidades/formato.dart';
import 'nivel.dart';

/// Una fila del listado priorizado: nombre, SKU, nivel, retiro, unidades en
/// riesgo, lotes e IR.
class FilaProducto extends StatelessWidget {
  const FilaProducto({super.key, required this.producto, this.alTocar});

  final ProductoRiesgo producto;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final p = producto;
    final retiroUrgente = p.dhr != null && p.dhr! <= 0;

    return Card(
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
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.descripcion,
                          style: tema.textTheme.titleMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'SKU ${p.sku} · ${p.categoria}',
                          style: tema.textTheme.bodySmall?.copyWith(
                            color: tema.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      // "100 % en riesgo": el número destacado y el texto
                      // más chico. La leyenda sobre el listado lo explica.
                      Text.rich(
                        TextSpan(
                          text: formatearPorcentaje(p.ir),
                          style: tema.textTheme.titleLarge?.copyWith(
                            color: colorTextoNivel(p.nivel),
                            fontWeight: FontWeight.bold,
                          ),
                          children: [
                            TextSpan(
                              text: ' en riesgo',
                              style: tema.textTheme.bodySmall?.copyWith(
                                color: colorTextoNivel(p.nivel),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      EtiquetaNivel(p.nivel),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 16,
                runSpacing: 4,
                children: [
                  _Dato(
                    icono: Icons.event_outlined,
                    texto: textoRetiro(p.dhr),
                    color: retiroUrgente ? tema.colorScheme.error : null,
                    destacado: retiroUrgente,
                  ),
                  _Dato(
                    icono: Icons.warning_amber_outlined,
                    texto:
                        '${formatearCantidad(p.ur, p.unidadMedida)} en riesgo',
                  ),
                  _Dato(
                    icono: Icons.layers_outlined,
                    texto: '${p.lotes} ${p.lotes == 1 ? 'lote' : 'lotes'}',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Dato extends StatelessWidget {
  const _Dato({
    required this.icono,
    required this.texto,
    this.color,
    this.destacado = false,
  });

  final IconData icono;
  final String texto;
  final Color? color;
  final bool destacado;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final colorFinal = color ?? tema.colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icono, size: 16, color: colorFinal),
        const SizedBox(width: 4),
        Text(
          texto,
          style: tema.textTheme.bodyMedium?.copyWith(
            color: colorFinal,
            fontWeight: destacado ? FontWeight.w600 : null,
          ),
        ),
      ],
    );
  }
}

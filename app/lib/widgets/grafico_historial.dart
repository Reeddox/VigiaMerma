import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../modelos/historial.dart';
import '../utilidades/formato.dart';
import 'nivel.dart';
import '../modelos/nivel_riesgo.dart';

/// Gráfico de barras de ventas y merma por día (RF-05), dibujado a mano con
/// `CustomPaint`, sin librerías de gráficos.
///
/// Cada día es un grupo de dos barras: ventas (color de la app) y merma
/// (rojo). Al tocar un día se resalta y se muestran sus valores exactos
/// sobre el gráfico.
class GraficoHistorial extends StatefulWidget {
  const GraficoHistorial({
    super.key,
    required this.dias,
    required this.unidadMedida,
    this.alto = 200,
  });

  /// Días en orden cronológico (el más antiguo a la izquierda).
  final List<DiaHistorial> dias;
  final String unidadMedida;
  final double alto;

  @override
  State<GraficoHistorial> createState() => _GraficoHistorialState();
}

class _GraficoHistorialState extends State<GraficoHistorial> {
  int? _seleccionado;

  @override
  void didUpdateWidget(GraficoHistorial anterior) {
    super.didUpdateWidget(anterior);
    if (_seleccionado != null && _seleccionado! >= widget.dias.length) {
      _seleccionado = null;
    }
  }

  void _alTocar(Offset posicion, Size tamano) {
    final area = PintorHistorial.areaDeBarras(tamano);
    final indice = indiceDia(
      posicion.dx,
      inicio: area.left,
      ancho: area.width,
      cantidad: widget.dias.length,
    );
    if (indice == null) return;
    setState(() => _seleccionado = indice == _seleccionado ? null : indice);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final colorVentas = esquema.primary;
    final colorMerma = colorNivel(NivelRiesgo.alto);
    final dias = widget.dias;
    final um = widget.unidadMedida;

    final totalVentas = dias.fold<double>(0, (s, d) => s + d.ventas);
    final totalMerma = dias.fold<double>(0, (s, d) => s + d.merma);

    final seleccionado = _seleccionado == null ? null : dias[_seleccionado!];
    final textoSeleccion = seleccionado == null
        ? 'Toca un día del gráfico para ver sus valores.'
        : '${formatearFecha(seleccionado.fecha)} · '
              'Ventas ${formatearCantidad(seleccionado.ventas, um)} · '
              'Merma ${formatearCantidad(seleccionado.merma, um)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _Leyenda(color: colorVentas, texto: 'Ventas'),
            const SizedBox(width: 16),
            _Leyenda(color: colorMerma, texto: 'Merma'),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          textoSeleccion,
          key: const ValueKey('valores_dia_grafico'),
          style: tema.textTheme.bodySmall?.copyWith(
            color: esquema.onSurfaceVariant,
            fontWeight: seleccionado == null ? null : FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: widget.alto,
          width: double.infinity,
          child: LayoutBuilder(
            builder: (context, restricciones) {
              final tamano = restricciones.biggest;
              return Semantics(
                label:
                    'Gráfico de ventas y merma de ${dias.length} días. '
                    'Ventas totales ${formatearCantidad(totalVentas, um)}, '
                    'merma total ${formatearCantidad(totalMerma, um)}.',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => _alTocar(d.localPosition, tamano),
                  child: CustomPaint(
                    key: const ValueKey('grafico_historial'),
                    size: tamano,
                    painter: PintorHistorial(
                      dias: dias,
                      seleccionado: _seleccionado,
                      colorVentas: colorVentas,
                      colorMerma: colorMerma,
                      colorGuias: esquema.outlineVariant,
                      colorSeleccion: esquema.onSurface.withValues(alpha: 0.08),
                      estiloTexto: TextStyle(
                        fontSize: 10,
                        color: esquema.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _Leyenda extends StatelessWidget {
  const _Leyenda({required this.color, required this.texto});

  final Color color;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(texto, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

/// Dibuja el gráfico sobre el `Canvas`.
///
/// El área se divide así:
/// - a la izquierda, [margenIzquierdo] píxeles para los números del eje Y;
/// - abajo, [margenInferior] píxeles para las fechas;
/// - el resto es el área de barras, repartida en un "grupo" igual de ancho por
///   día; dentro de cada grupo van las dos barras, una al lado de la otra.
///
/// La altura de cada barra es `valor / escala × alto del área`, donde la
/// escala es el máximo del período redondeado hacia arriba a un número
/// "redondo" ([escalaMaxima]).
class PintorHistorial extends CustomPainter {
  PintorHistorial({
    required this.dias,
    required this.seleccionado,
    required this.colorVentas,
    required this.colorMerma,
    required this.colorGuias,
    required this.colorSeleccion,
    required this.estiloTexto,
  });

  final List<DiaHistorial> dias;
  final int? seleccionado;
  final Color colorVentas;
  final Color colorMerma;
  final Color colorGuias;
  final Color colorSeleccion;
  final TextStyle estiloTexto;

  static const margenIzquierdo = 36.0;
  static const margenInferior = 18.0;
  static const margenSuperior = 6.0;

  /// Rectángulo donde van las barras, dentro de un lienzo de [tamano].
  static Rect areaDeBarras(Size tamano) => Rect.fromLTRB(
    margenIzquierdo,
    margenSuperior,
    math.max(margenIzquierdo, tamano.width),
    math.max(margenSuperior, tamano.height - margenInferior),
  );

  @override
  void paint(Canvas canvas, Size size) {
    final area = areaDeBarras(size);
    if (area.width <= 0 || area.height <= 0) return;

    var maximo = 0.0;
    for (final d in dias) {
      maximo = math.max(maximo, math.max(d.ventas, d.merma));
    }
    final escala = escalaMaxima(maximo);

    _dibujarGuias(canvas, area, escala);
    if (dias.isEmpty) return;

    final anchoGrupo = area.width / dias.length;
    // Dos barras por grupo, con un espacio libre a los lados del grupo.
    final anchoBarra = math.min(14.0, anchoGrupo * 0.38);
    final separacion = math.min(2.0, anchoGrupo * 0.06);

    if (seleccionado != null) {
      canvas.drawRect(
        Rect.fromLTWH(
          area.left + seleccionado! * anchoGrupo,
          area.top,
          anchoGrupo,
          area.height,
        ),
        Paint()..color = colorSeleccion,
      );
    }

    final pinturaVentas = Paint()..color = colorVentas;
    final pinturaMerma = Paint()..color = colorMerma;
    for (var i = 0; i < dias.length; i++) {
      final centro = area.left + (i + 0.5) * anchoGrupo;
      final xVentas = centro - separacion / 2 - anchoBarra;
      final xMerma = centro + separacion / 2;
      _dibujarBarra(
        canvas,
        area,
        xVentas,
        anchoBarra,
        dias[i].ventas / escala,
        pinturaVentas,
      );
      _dibujarBarra(
        canvas,
        area,
        xMerma,
        anchoBarra,
        dias[i].merma / escala,
        pinturaMerma,
      );
    }

    _dibujarFechas(canvas, area, anchoGrupo, size);
  }

  /// Líneas horizontales en 0, la mitad y el máximo de la escala, con su
  /// número a la izquierda.
  void _dibujarGuias(Canvas canvas, Rect area, double escala) {
    final pintura = Paint()
      ..color = colorGuias
      ..strokeWidth = 1;
    for (final fraccion in const [0.0, 0.5, 1.0]) {
      final y = area.bottom - fraccion * area.height;
      canvas.drawLine(Offset(area.left, y), Offset(area.right, y), pintura);
      final valor = escala * fraccion;
      _escribir(
        canvas,
        formatearNumero(valor, decimales: decimalesEje(valor)),
        // Alineado a la derecha, justo antes del área de barras.
        derecha: area.left - 4,
        centroY: y,
      );
    }
  }

  /// Una barra que crece desde la base del área. [fraccion] va de 0 a 1.
  void _dibujarBarra(
    Canvas canvas,
    Rect area,
    double x,
    double ancho,
    double fraccion,
    Paint pintura,
  ) {
    if (fraccion <= 0) return;
    // Mínimo 2 px, para que una merma pequeña no desaparezca.
    final alto = math.max(2.0, fraccion * area.height);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(x, area.bottom - alto, ancho, alto),
        topLeft: const Radius.circular(2),
        topRight: const Radius.circular(2),
      ),
      pintura,
    );
  }

  /// Fechas `dd-mm` bajo algunos grupos, para que no se superpongan.
  void _dibujarFechas(Canvas canvas, Rect area, double anchoGrupo, Size size) {
    for (final i in indicesConFecha(dias.length)) {
      final fecha = dias[i].fecha;
      final texto =
          '${fecha.day.toString().padLeft(2, '0')}-'
          '${fecha.month.toString().padLeft(2, '0')}';
      _escribir(
        canvas,
        texto,
        centroX: area.left + (i + 0.5) * anchoGrupo,
        arriba: area.bottom + 3,
        anchoLienzo: size.width,
      );
    }
  }

  /// Escribe [texto] con [estiloTexto]. Se ubica con [derecha] y [centroY]
  /// (números del eje) o con [centroX] y [arriba] (fechas).
  void _escribir(
    Canvas canvas,
    String texto, {
    double? derecha,
    double? centroY,
    double? centroX,
    double? arriba,
    double? anchoLienzo,
  }) {
    final pintor = TextPainter(
      text: TextSpan(text: texto, style: estiloTexto),
      textDirection: TextDirection.ltr,
    )..layout();
    double x;
    double y;
    if (derecha != null) {
      x = derecha - pintor.width;
      y = centroY! - pintor.height / 2;
    } else {
      x = centroX! - pintor.width / 2;
      // Que la primera y la última fecha no se salgan del lienzo.
      x = x.clamp(0, math.max(0, anchoLienzo! - pintor.width)).toDouble();
      y = arriba!;
    }
    pintor.paint(canvas, Offset(x, y));
    pintor.dispose();
  }

  @override
  bool shouldRepaint(PintorHistorial anterior) =>
      anterior.dias != dias ||
      anterior.seleccionado != seleccionado ||
      anterior.colorVentas != colorVentas ||
      anterior.colorMerma != colorMerma ||
      anterior.colorGuias != colorGuias ||
      anterior.estiloTexto != estiloTexto;
}

/// Redondea [maximo] hacia arriba a 1; 2; 2,5 o 5 por una potencia de 10
/// (por ejemplo, 23 → 25 y 60 → 100), para que el eje tenga números
/// redondos. Si todo es 0, la escala es 1.
double escalaMaxima(double maximo) {
  if (maximo <= 0) return 1;
  final potencia = math
      .pow(10, (math.log(maximo) / math.ln10).floor())
      .toDouble();
  for (final factor in const [1.0, 2.0, 2.5, 5.0, 10.0]) {
    // La tolerancia evita que 20 pase a 25 por errores de redondeo.
    if (factor * potencia >= maximo * (1 - 1e-9)) return factor * potencia;
  }
  return 10 * potencia;
}

/// Decimales necesarios para escribir un valor del eje (0, 1 o 2).
int decimalesEje(double valor) {
  for (var d = 0; d < 2; d++) {
    final escalado = valor * math.pow(10, d);
    if ((escalado - escalado.roundToDouble()).abs() < 1e-9) return d;
  }
  return 2;
}

/// Día que corresponde a la posición horizontal [x], o `null` si cae fuera
/// del área de barras.
int? indiceDia(
  double x, {
  required double inicio,
  required double ancho,
  required int cantidad,
}) {
  if (cantidad == 0 || ancho <= 0 || x < inicio || x > inicio + ancho) {
    return null;
  }
  return ((x - inicio) / (ancho / cantidad)).floor().clamp(0, cantidad - 1);
}

/// Índices de los días que llevan fecha bajo el eje: unas 6 fechas como
/// máximo, siempre el primero y el último.
List<int> indicesConFecha(int cantidad) {
  if (cantidad == 0) return const [];
  final paso = math.max(1, (cantidad / 6).ceil());
  final indices = [
    for (var i = 0; i < cantidad; i += paso)
      // Se omite la que quedaría pegada a la última.
      if (i == 0 || cantidad - 1 - i >= paso / 2) i,
  ];
  if (indices.last != cantidad - 1) indices.add(cantidad - 1);
  return indices;
}

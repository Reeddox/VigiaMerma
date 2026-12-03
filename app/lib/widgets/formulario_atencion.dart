import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../modelos/alerta.dart';
import '../utilidades/formato.dart';

/// Lo que el trabajador registra al marcar una alerta como atendida (RF-39).
class Atencion {
  const Atencion({required this.accion, this.unidades, this.comentario});

  final AccionAlerta accion;
  final double? unidades;
  final String? comentario;
}

/// Lo que el formulario trae marcado de antemano, para que casi siempre
/// baste con confirmar.
class Prellenado {
  const Prellenado({this.accion, this.unidades});

  final AccionAlerta? accion;
  final double? unidades;
}

/// Calcula el prellenado de la alerta [a]:
///
/// - Con instrucción de la jefatura, la acción que corresponde (Retirar →
///   Retiro, Rebajar → Rebaja, Reubicar → Reubicación) y las unidades a
///   retirar del lote indicado ([urLote]) o, si no se conocen, las del
///   producto. "Revisar" no marca acción ni unidades.
/// - Automática: "Retiro" solo si el retiro está atrasado o es hoy ([dhr] ≤
///   0); si quedan días no se marca acción (puede convenir rebajar), pero sí
///   las unidades.
///
/// Las unidades del producto son las del listado actual ([urProducto]) o, si
/// no está, las de la alerta. Cero unidades no se prellenan.
Prellenado prellenarAtencion(
  Alerta a, {
  int? dhr,
  double? urProducto,
  double? urLote,
}) {
  double? positivo(double? v) => v != null && v > 0 ? v : null;
  final delProducto = positivo(urProducto ?? a.unidadesRiesgo);
  final instruccion = a.instruccion;
  if (instruccion == Instruccion.revisar) return const Prellenado();
  if (instruccion != null) {
    return Prellenado(
      accion: switch (instruccion) {
        Instruccion.retirar => AccionAlerta.retiro,
        Instruccion.rebajar => AccionAlerta.rebaja,
        Instruccion.reubicar => AccionAlerta.reubicacion,
        Instruccion.revisar => null,
      },
      unidades: a.lote != null && urLote != null
          ? positivo(urLote)
          : delProducto,
    );
  }
  return Prellenado(
    accion: dhr != null && dhr <= 0 ? AccionAlerta.retiro : null,
    unidades: delProducto,
  );
}

/// Deja escribir solo dígitos y una coma decimal (`2,5`). El punto se
/// convierte en coma, porque en muchos teléfonos el teclado numérico solo
/// trae punto. Si el cambio no es válido, se mantiene el texto anterior.
class FormatoDecimalConComa extends TextInputFormatter {
  const FormatoDecimalConComa();

  static final _valido = RegExp(r'^\d*,?\d*$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue anterior,
    TextEditingValue nuevo,
  ) {
    final texto = nuevo.text.replaceAll('.', ',');
    if (!_valido.hasMatch(texto)) return anterior;
    return nuevo.copyWith(text: texto);
  }
}

/// Abre el formulario de atención de [alerta], con [prellenado] y la frase
/// de qué había que hacer ([queHacer]). Devuelve `null` si se cancela.
Future<Atencion?> pedirAtencion(
  BuildContext context,
  Alerta alerta, {
  Prellenado prellenado = const Prellenado(),
  String? queHacer,
}) => showDialog<Atencion>(
  context: context,
  builder: (_) => FormularioAtencion(
    alerta: alerta,
    prellenado: prellenado,
    queHacer: queHacer,
  ),
);

/// Formulario del botón *Listo*: la acción realizada (obligatoria), las
/// unidades (opcional; se oculta con *Sin acción*) y un comentario. Llega
/// prellenado según la instrucción o el riesgo (ver [prellenarAtencion]).
///
/// En productos por kilo, las unidades aceptan decimales con coma (`2,5`),
/// como el resto de la app; en productos por unidad, solo enteros.
class FormularioAtencion extends StatefulWidget {
  const FormularioAtencion({
    super.key,
    required this.alerta,
    this.prellenado = const Prellenado(),
    this.queHacer,
  });

  final Alerta alerta;
  final Prellenado prellenado;
  final String? queHacer;

  static const mensajeSinAccion = 'Indique la acción realizada';

  @override
  State<FormularioAtencion> createState() => _FormularioAtencionState();
}

class _FormularioAtencionState extends State<FormularioAtencion> {
  late final _unidades = TextEditingController(
    text: widget.prellenado.unidades == null
        ? ''
        : cantidadParaCampo(
            widget.prellenado.unidades!,
            widget.alerta.unidadMedida,
          ),
  );
  final _comentario = TextEditingController();
  late AccionAlerta? _accion = widget.prellenado.accion;
  String? _errorAccion;
  String? _errorUnidades;

  bool get _kilos => esKilos(widget.alerta.unidadMedida);

  @override
  void dispose() {
    _unidades.dispose();
    _comentario.dispose();
    super.dispose();
  }

  void _elegir(AccionAlerta accion) {
    setState(() {
      _accion = accion;
      _errorAccion = null;
      if (accion == AccionAlerta.sinAccion) {
        _unidades.clear();
        _errorUnidades = null;
      }
    });
  }

  void _confirmar() {
    final accion = _accion;
    double? unidades;
    String? errorUnidades;
    if (accion != AccionAlerta.sinAccion && _unidades.text.trim().isNotEmpty) {
      unidades = leerNumero(_unidades.text);
      if (unidades == null) {
        errorUnidades = _kilos
            ? 'Escribe un número, por ejemplo 2,5'
            : 'Escribe un número entero';
      }
    }
    setState(() {
      _errorAccion = accion == null ? FormularioAtencion.mensajeSinAccion : null;
      _errorUnidades = errorUnidades;
    });
    if (accion == null || errorUnidades != null) return;
    final comentario = _comentario.text.trim();
    Navigator.of(context).pop(
      Atencion(
        accion: accion,
        unidades: unidades,
        comentario: comentario.isEmpty ? null : comentario,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final a = widget.alerta;
    final sinAccion = _accion == AccionAlerta.sinAccion;

    return AlertDialog(
      key: const ValueKey('formulario_atencion'),
      title: Text('¿Qué hiciste con ${a.descripcion}?'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.queHacer != null)
            Text(
              widget.queHacer!,
              key: const ValueKey('que_hacer_atencion'),
              style: tema.textTheme.bodyLarge,
            ),
          if (a.comentario != null)
            Text(
              '“${a.comentario}”',
              style: tema.textTheme.bodyMedium?.copyWith(
                fontStyle: FontStyle.italic,
              ),
            ),
          const SizedBox(height: 16),
          Text('Qué hiciste', style: tema.textTheme.titleSmall),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final accion in AccionAlerta.values)
                ChoiceChip(
                  key: ValueKey('accion_${accion.json}'),
                  label: Text(accion.etiqueta),
                  labelStyle: tema.textTheme.bodyLarge,
                  // Alto mínimo de 48 dp, para tocarlo con una mano.
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 10,
                  ),
                  selected: _accion == accion,
                  onSelected: (_) => _elegir(accion),
                ),
            ],
          ),
          if (_errorAccion != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _errorAccion!,
                key: const ValueKey('error_accion'),
                style: tema.textTheme.bodyMedium?.copyWith(
                  color: tema.colorScheme.error,
                ),
              ),
            ),
          const SizedBox(height: 16),
          // Con "Sin acción" no se registran unidades (la API las rechaza):
          // el campo se oculta y se vacía.
          if (sinAccion)
            Text(
              'Sin acción: no se registran unidades.',
              key: const ValueKey('aviso_sin_unidades'),
              style: tema.textTheme.bodyMedium,
            )
          else
            TextField(
              key: const ValueKey('campo_unidades'),
              controller: _unidades,
              style: tema.textTheme.titleMedium,
              keyboardType: TextInputType.numberWithOptions(decimal: _kilos),
              inputFormatters: [
                _kilos
                    ? const FormatoDecimalConComa()
                    : FilteringTextInputFormatter.digitsOnly,
              ],
              decoration: InputDecoration(
                labelText: _kilos ? 'Kilos (opcional)' : 'Unidades (opcional)',
                helperText: _kilos
                    ? 'Usa coma para los decimales, por ejemplo 2,5.'
                    : null,
                suffixText: _kilos ? 'kg' : 'u.',
                errorText: _errorUnidades,
                border: const OutlineInputBorder(),
              ),
            ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('campo_comentario_atencion'),
            controller: _comentario,
            maxLength: 500,
            maxLines: 3,
            minLines: 1,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Comentario (opcional)',
              border: OutlineInputBorder(),
              counterText: '',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const ValueKey('confirmar_atencion'),
          onPressed: _confirmar,
          child: const Text('Confirmar'),
        ),
      ],
    );
  }
}

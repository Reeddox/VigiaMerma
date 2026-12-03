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

/// Abre el formulario de atención de [alerta]. Devuelve `null` si se cancela.
Future<Atencion?> pedirAtencion(BuildContext context, Alerta alerta) =>
    showDialog<Atencion>(
      context: context,
      builder: (_) => FormularioAtencion(alerta: alerta),
    );

/// Formulario del botón *Atendida*: la acción realizada (obligatoria), las
/// unidades (opcional; se desactiva con *Sin acción*) y un comentario.
///
/// En productos por kilo, las unidades aceptan decimales con coma (`2,5`),
/// como el resto de la app; en productos por unidad, solo enteros.
class FormularioAtencion extends StatefulWidget {
  const FormularioAtencion({super.key, required this.alerta});

  final Alerta alerta;

  static const mensajeSinAccion = 'Indique la acción realizada';

  @override
  State<FormularioAtencion> createState() => _FormularioAtencionState();
}

class _FormularioAtencionState extends State<FormularioAtencion> {
  final _unidades = TextEditingController();
  final _comentario = TextEditingController();
  AccionAlerta? _accion;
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
      title: const Text('Marcar como atendida'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(a.descripcion, style: tema.textTheme.titleSmall),
          Text(
            [
              '${formatearCantidad(a.unidadesRiesgo, a.unidadMedida)} en riesgo',
              if (a.instruccion != null) 'Instrucción: ${a.instruccion!.etiqueta}',
              if (a.lote != null) 'Lote ${a.lote}',
            ].join(' · '),
            style: tema.textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          Text('Acción realizada', style: tema.textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final accion in AccionAlerta.values)
                ChoiceChip(
                  key: ValueKey('accion_${accion.json}'),
                  label: Text(accion.etiqueta),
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
                style: tema.textTheme.bodySmall?.copyWith(
                  color: tema.colorScheme.error,
                ),
              ),
            ),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('campo_unidades'),
            controller: _unidades,
            enabled: !sinAccion,
            keyboardType: TextInputType.numberWithOptions(decimal: _kilos),
            inputFormatters: [
              _kilos
                  ? const FormatoDecimalConComa()
                  : FilteringTextInputFormatter.digitsOnly,
            ],
            decoration: InputDecoration(
              labelText: _kilos ? 'Kilos (opcional)' : 'Unidades (opcional)',
              helperText: sinAccion
                  ? 'Sin acción: no se registran unidades.'
                  : _kilos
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

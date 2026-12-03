import 'package:flutter/material.dart';

import '../modelos/alerta.dart';
import '../modelos/producto.dart';
import '../servicios/cliente_api.dart';
import '../servicios/errores_api.dart';
import '../utilidades/formato.dart';

/// Abre el formulario para enviar una alerta de [producto] a su área (RF-39).
/// Devuelve la alerta resultante, o `null` si se cancela.
Future<Alerta?> pedirEnvioAlerta(
  BuildContext context, {
  required ClienteApi api,
  required DetalleProducto producto,
}) => showDialog<Alerta>(
  context: context,
  builder: (_) => FormularioEnviarAlerta(api: api, producto: producto),
);

/// Formulario "Enviar alerta al área": la instrucción (obligatoria), el lote
/// (opcional, de los lotes del producto) y un comentario. Hace el
/// `POST /alertas` y, si falla, muestra el error sin cerrarse, para no perder
/// lo escrito.
class FormularioEnviarAlerta extends StatefulWidget {
  const FormularioEnviarAlerta({
    super.key,
    required this.api,
    required this.producto,
  });

  final ClienteApi api;
  final DetalleProducto producto;

  static const mensajeSinInstruccion = 'Elige una instrucción';

  @override
  State<FormularioEnviarAlerta> createState() => _FormularioEnviarAlertaState();
}

class _FormularioEnviarAlertaState extends State<FormularioEnviarAlerta> {
  final _comentario = TextEditingController();
  Instruccion? _instruccion;
  String? _lote;
  String? _error;
  bool _enviando = false;

  @override
  void dispose() {
    _comentario.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    final instruccion = _instruccion;
    if (instruccion == null) {
      setState(() => _error = FormularioEnviarAlerta.mensajeSinInstruccion);
      return;
    }
    setState(() {
      _enviando = true;
      _error = null;
    });
    try {
      final alerta = await widget.api.enviarAlerta(
        sku: widget.producto.sku,
        instruccion: instruccion,
        comentario: _comentario.text,
        lote: _lote,
      );
      if (mounted) Navigator.of(context).pop(alerta);
    } on ErrorNoAutorizado {
      // La sesión se cierra sola y esta pantalla se va a cerrar.
    } on ErrorApi catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final p = widget.producto;

    return AlertDialog(
      key: const ValueKey('formulario_enviar_alerta'),
      title: const Text('Enviar alerta al área'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(p.descripcion, style: tema.textTheme.titleSmall),
          Text(
            'SKU ${p.sku} · Área ${p.categoria}',
            style: tema.textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          Text('Instrucción', style: tema.textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final i in Instruccion.values)
                ChoiceChip(
                  key: ValueKey('instruccion_${i.json}'),
                  label: Text(i.etiqueta),
                  selected: _instruccion == i,
                  onSelected: _enviando
                      ? null
                      : (_) => setState(() {
                          _instruccion = i;
                          if (_error ==
                              FormularioEnviarAlerta.mensajeSinInstruccion) {
                            _error = null;
                          }
                        }),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Lote (opcional)', style: tema.textTheme.labelLarge),
          const SizedBox(height: 6),
          if (p.lotes.isEmpty)
            Text('El producto no tiene lotes con stock.',
                style: tema.textTheme.bodySmall)
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  key: const ValueKey('lote_ninguno'),
                  label: const Text('Todos los lotes'),
                  selected: _lote == null,
                  onSelected: _enviando
                      ? null
                      : (_) => setState(() => _lote = null),
                ),
                for (final l in p.lotes)
                  ChoiceChip(
                    key: ValueKey('lote_${l.lote}'),
                    label: Text(
                      '${l.lote} · vence ${formatearFecha(l.fechaVencimiento)}',
                    ),
                    selected: _lote == l.lote,
                    onSelected: _enviando
                        ? null
                        : (_) => setState(() => _lote = l.lote),
                  ),
              ],
            ),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('campo_comentario_alerta'),
            controller: _comentario,
            enabled: !_enviando,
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
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                key: const ValueKey('error_enviar_alerta'),
                style: tema.textTheme.bodySmall?.copyWith(
                  color: tema.colorScheme.error,
                ),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _enviando ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          key: const ValueKey('confirmar_enviar_alerta'),
          onPressed: _enviando ? null : _enviar,
          icon: _enviando
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.send),
          label: const Text('Enviar'),
        ),
      ],
    );
  }
}

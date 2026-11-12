import 'dart:async';

import 'package:flutter/material.dart';

import '../config.dart';
import '../estado/sesion.dart';
import '../servicios/errores_api.dart';

/// Pantalla de inicio de sesión (RF-01).
class PantallaLogin extends StatefulWidget {
  const PantallaLogin({
    super.key,
    required this.sesion,
    this.demoraAviso = avisoServidorDormido,
  });

  final Sesion sesion;

  /// Tiempo de espera tras el cual se avisa que el servidor se está activando.
  final Duration demoraAviso;

  static const avisoServidorLento =
      'El servidor se está activando; la primera vez puede tardar hasta un '
      'minuto';

  @override
  State<PantallaLogin> createState() => _PantallaLoginState();
}

class _PantallaLoginState extends State<PantallaLogin> {
  final _formulario = GlobalKey<FormState>();
  final _usuario = TextEditingController();
  final _contrasena = TextEditingController();

  bool _ocultarContrasena = true;
  bool _cargando = false;
  bool _servidorLento = false;
  String? _error;
  Timer? _temporizadorAviso;

  @override
  void dispose() {
    _temporizadorAviso?.cancel();
    _usuario.dispose();
    _contrasena.dispose();
    super.dispose();
  }

  Future<void> _ingresar() async {
    if (_cargando || !_formulario.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    widget.sesion.limpiarMensaje();
    setState(() {
      _cargando = true;
      _servidorLento = false;
      _error = null;
    });
    _temporizadorAviso = Timer(widget.demoraAviso, () {
      if (mounted) setState(() => _servidorLento = true);
    });

    try {
      await widget.sesion.iniciarSesion(_usuario.text.trim(), _contrasena.text);
    } on ErrorApi catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      _temporizadorAviso?.cancel();
      if (mounted) {
        setState(() {
          _cargando = false;
          _servidorLento = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final mensajeSesion = widget.sesion.mensaje;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: AutofillGroup(
                child: Form(
                  key: _formulario,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(
                        Icons.inventory_2_outlined,
                        size: 64,
                        color: tema.colorScheme.primary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'VigiaMerma',
                        textAlign: TextAlign.center,
                        style: tema.textTheme.headlineMedium,
                      ),
                      Text(
                        'Gestión preventiva de merma',
                        textAlign: TextAlign.center,
                        style: tema.textTheme.bodyMedium?.copyWith(
                          color: tema.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 32),
                      if (mensajeSesion != null) ...[
                        _Aviso(
                          icono: Icons.info_outline,
                          texto: mensajeSesion,
                          fondo: tema.colorScheme.secondaryContainer,
                          color: tema.colorScheme.onSecondaryContainer,
                        ),
                        const SizedBox(height: 16),
                      ],
                      TextFormField(
                        key: const ValueKey('campo_usuario'),
                        controller: _usuario,
                        enabled: !_cargando,
                        decoration: const InputDecoration(
                          labelText: 'Usuario',
                          prefixIcon: Icon(Icons.person_outline),
                          border: OutlineInputBorder(),
                        ),
                        autocorrect: false,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.username],
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Ingresa tu usuario'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const ValueKey('campo_contrasena'),
                        controller: _contrasena,
                        enabled: !_cargando,
                        obscureText: _ocultarContrasena,
                        decoration: InputDecoration(
                          labelText: 'Contraseña',
                          prefixIcon: const Icon(Icons.lock_outline),
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            tooltip: _ocultarContrasena
                                ? 'Mostrar contraseña'
                                : 'Ocultar contraseña',
                            icon: Icon(
                              _ocultarContrasena
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () => setState(
                              () => _ocultarContrasena = !_ocultarContrasena,
                            ),
                          ),
                        ),
                        autocorrect: false,
                        enableSuggestions: false,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.password],
                        onFieldSubmitted: (_) => _ingresar(),
                        validator: (v) => (v == null || v.isEmpty)
                            ? 'Ingresa tu contraseña'
                            : null,
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 16),
                        _Aviso(
                          icono: Icons.error_outline,
                          texto: _error!,
                          fondo: tema.colorScheme.errorContainer,
                          color: tema.colorScheme.onErrorContainer,
                        ),
                      ],
                      const SizedBox(height: 24),
                      FilledButton(
                        key: const ValueKey('boton_ingresar'),
                        onPressed: _cargando ? null : _ingresar,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                        child: _cargando
                            ? const SizedBox.square(
                                dimension: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                ),
                              )
                            : const Text('Ingresar'),
                      ),
                      if (_servidorLento) ...[
                        const SizedBox(height: 16),
                        Text(
                          PantallaLogin.avisoServidorLento,
                          textAlign: TextAlign.center,
                          style: tema.textTheme.bodyMedium?.copyWith(
                            color: tema.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Aviso extends StatelessWidget {
  const _Aviso({
    required this.icono,
    required this.texto,
    required this.fondo,
    required this.color,
  });

  final IconData icono;
  final String texto;
  final Color fondo;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icono, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Text(texto, style: TextStyle(color: color)),
          ),
        ],
      ),
    );
  }
}

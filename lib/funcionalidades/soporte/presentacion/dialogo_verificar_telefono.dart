import 'package:flutter/material.dart';

import '../../../nucleo/tema/colores_app.dart';
import '../datos/repositorio_soporte.dart';

/// Envía un código por SMS y lo comprueba.
/// Devuelve `true` si el teléfono quedó verificado.
Future<bool> mostrarDialogoVerificarTelefono(BuildContext context) async {
  final resultado = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _DialogoVerificarTelefono(),
  );
  return resultado == true;
}

class _DialogoVerificarTelefono extends StatefulWidget {
  const _DialogoVerificarTelefono();

  @override
  State<_DialogoVerificarTelefono> createState() =>
      _EstadoDialogoVerificarTelefono();
}

class _EstadoDialogoVerificarTelefono extends State<_DialogoVerificarTelefono> {
  final _repositorio = RepositorioSoporte();
  final _codigo = TextEditingController();

  bool _enviando = false;
  bool _comprobando = false;
  bool _enviado = false;
  String? _telefono;
  String? _error;
  bool _modoPrueba = false;

  @override
  void initState() {
    super.initState();
    _enviarCodigo();
  }

  @override
  void dispose() {
    _codigo.dispose();
    super.dispose();
  }

  Future<void> _enviarCodigo() async {
    setState(() {
      _enviando = true;
      _error = null;
    });

    try {
      final respuesta = await _repositorio.enviarCodigoTelefono();
      if (!mounted) return;
      setState(() {
        _enviado = true;
        _telefono = respuesta['telefono']?.toString();
        _modoPrueba = respuesta['modoPrueba'] == true;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _comprobar() async {
    final codigo = _codigo.text.trim();
    if (codigo.length < 4) {
      setState(() => _error = 'Escribe el código que te llegó por SMS.');
      return;
    }

    setState(() {
      _comprobando = true;
      _error = null;
    });

    try {
      await _repositorio.verificarCodigoTelefono(codigo);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _comprobando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Verificar teléfono'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_enviando && !_enviado)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (_enviado) ...[
              Text(
                'Te enviamos un código por SMS al ${_telefono ?? 'número de tu perfil'}.',
              ),
              if (_modoPrueba) ...[
                const SizedBox(height: 8),
                const Text(
                  'Modo de prueba: el código aparece en la terminal del servidor.',
                  style: TextStyle(fontSize: 12, color: ColoresApp.grisOscuro),
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                controller: _codigo,
                autofocus: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(
                  labelText: 'Código de 6 dígitos',
                  counterText: '',
                ),
                onSubmitted: (_) => _comprobar(),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: ColoresApp.coral)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _comprobando ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: (_enviando || _comprobando) ? null : _enviarCodigo,
          child: Text(_enviado ? 'Reenviar' : 'Enviar código'),
        ),
        if (_enviado)
          FilledButton(
            onPressed: _comprobando ? null : _comprobar,
            child: Text(_comprobando ? 'Comprobando…' : 'Verificar'),
          ),
      ],
    );
  }
}

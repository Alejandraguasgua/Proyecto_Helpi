import 'package:flutter/material.dart';

import '../../../nucleo/tema/colores_app.dart';
import '../datos/repositorio_soporte.dart';

/// Ayuda y soporte: preguntas frecuentes, escribir a soporte y ver respuestas.
class PantallaAyuda extends StatefulWidget {
  const PantallaAyuda({super.key});

  @override
  State<PantallaAyuda> createState() => _EstadoPantallaAyuda();
}

class _EstadoPantallaAyuda extends State<PantallaAyuda> {
  final _repositorio = RepositorioSoporte();
  final _formulario = GlobalKey<FormState>();
  final _asunto = TextEditingController();
  final _mensaje = TextEditingController();

  String _tema = 'cuenta';
  bool _enviando = false;
  bool _cargando = true;
  String? _error;
  List<Map<String, dynamic>> _mensajes = const [];

  static const _preguntas = <(String, String)>[
    (
      '¿Cómo pido un servicio?',
      'En Inicio pulsa "Pedir ayuda", elige la categoría, describe lo que '
          'necesitas, la ubicación y el presupuesto. Los prestadores cercanos '
          'verán tu solicitud y podrán aceptarla.',
    ),
    (
      '¿Cómo me hago proveedor?',
      'En Mi perfil pulsa "Quiero ser proveedor", sube las fotos de tu cédula '
          'y espera la revisión del administrador. Te avisaremos cuando tu '
          'solicitud sea aprobada.',
    ),
    (
      '¿Por qué necesito saldo para aceptar?',
      'Al aceptar una solicitud se retiene la comisión de Helpi de tu saldo. '
          'Si el servicio se completa, se cobra; si se cancela, vuelve a tu '
          'saldo disponible. Puedes recargar desde "Mi saldo".',
    ),
    (
      '¿Cómo cancelo un servicio?',
      'Abre el servicio en "Mis servicios" y pulsa Cancelar. Elige el motivo; '
          'la otra persona recibirá un aviso.',
    ),
    (
      '¿Dónde veo mis comprobantes?',
      'En "Mi saldo" toca cualquier movimiento para ver su comprobante con el '
          'número de transacción y la autorización.',
    ),
    (
      '¿Para qué verifico mi teléfono?',
      'Un teléfono verificado da más confianza a las personas con las que '
          'trabajas. En Mi perfil pulsa "Verificar" junto a tu número y escribe '
          'el código que te llega por SMS.',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _asunto.dispose();
    _mensaje.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final lista = await _repositorio.misMensajes();
      if (mounted) setState(() => _mensajes = lista);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _enviar() async {
    if (!(_formulario.currentState?.validate() ?? false)) return;

    setState(() => _enviando = true);
    try {
      await _repositorio.enviarMensaje(
        tema: _tema,
        asunto: _asunto.text.trim(),
        mensaje: _mensaje.text.trim(),
      );
      _asunto.clear();
      _mensaje.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Mensaje enviado. Te responderemos en tus alertas.'),
        ),
      );
      await _cargar();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  String _fecha(Object? iso) {
    final fecha = DateTime.tryParse('${iso ?? ''}')?.toLocal();
    if (fecha == null) return '';
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dos(fecha.day)}/${dos(fecha.month)}/${fecha.year} '
        '${dos(fecha.hour)}:${dos(fecha.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ayuda y soporte')),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Preguntas frecuentes',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  for (final (pregunta, respuesta) in _preguntas)
                    ExpansionTile(
                      leading: const Icon(
                        Icons.help_outline,
                        color: ColoresApp.verdeAzulado,
                      ),
                      title: Text(
                        pregunta,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      childrenPadding: const EdgeInsets.fromLTRB(
                        16,
                        0,
                        16,
                        16,
                      ),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      children: [Text(respuesta)],
                    ),
                ],
              ),
            ),

            const SizedBox(height: 24),
            Text(
              'Escríbenos',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formulario,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: _tema,
                        decoration: const InputDecoration(labelText: 'Tema'),
                        items: [
                          for (final entrada in RepositorioSoporte.temas.entries)
                            DropdownMenuItem(
                              value: entrada.key,
                              child: Text(entrada.value),
                            ),
                        ],
                        onChanged: (valor) =>
                            setState(() => _tema = valor ?? 'otro'),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _asunto,
                        maxLength: 80,
                        decoration: const InputDecoration(labelText: 'Asunto'),
                        validator: (valor) => (valor ?? '').trim().length < 3
                            ? 'Escribe un asunto (mínimo 3 letras).'
                            : null,
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _mensaje,
                        maxLength: 1000,
                        minLines: 4,
                        maxLines: 8,
                        decoration: const InputDecoration(
                          labelText: 'Cuéntanos qué pasó',
                          alignLabelWithHint: true,
                        ),
                        validator: (valor) => (valor ?? '').trim().length < 10
                            ? 'Describe el problema (mínimo 10 letras).'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _enviando ? null : _enviar,
                        icon: const Icon(Icons.send_outlined),
                        label: Text(_enviando ? 'Enviando…' : 'Enviar mensaje'),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: 24),
            Text(
              'Mis mensajes',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            if (_cargando)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_error != null)
              Text(_error!, style: const TextStyle(color: ColoresApp.coral))
            else if (_mensajes.isEmpty)
              const Text('Aún no has escrito a soporte.')
            else
              for (final m in _mensajes) _tarjetaMensaje(m),
          ],
        ),
      ),
    );
  }

  Widget _tarjetaMensaje(Map<String, dynamic> m) {
    final atendido = m['estado'] == 'atendido';
    final tema = RepositorioSoporte.temas[m['tema']] ?? 'Otro tema';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${m['asunto'] ?? ''}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Chip(
                  label: Text(atendido ? 'Respondido' : 'Pendiente'),
                  backgroundColor: atendido
                      ? ColoresApp.verdeMenta
                      : const Color(0xFFFFF4E5),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            Text(
              '$tema · ${_fecha(m['creada'])}',
              style: const TextStyle(fontSize: 12, color: ColoresApp.grisOscuro),
            ),
            const SizedBox(height: 8),
            Text('${m['mensaje'] ?? ''}'),
            if (atendido && m['respuesta'] != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: ColoresApp.verdeMenta,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Respuesta de Helpi',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: ColoresApp.verdeAzulado,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('${m['respuesta']}'),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

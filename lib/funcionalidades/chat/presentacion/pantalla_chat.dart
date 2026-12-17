import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../nucleo/tema/colores_app.dart';
import '../datos/repositorio_chat.dart';

/// Conversación entre el solicitante y el prestador de un servicio.
///
/// Mientras está abierta, pide los mensajes nuevos cada 4 segundos.
class PantallaChat extends StatefulWidget {
  const PantallaChat({
    super.key,
    required this.solicitudId,
    this.tituloServicio,
    this.nombreContraparte,
    this.repositorio,
    this.uidActualPrueba,
  });

  final String solicitudId;
  final String? tituloServicio;
  final String? nombreContraparte;
  final RepositorioChat? repositorio;
  final String? uidActualPrueba;

  @override
  State<PantallaChat> createState() => _EstadoPantallaChat();
}

class _EstadoPantallaChat extends State<PantallaChat> {
  static const _intervalo = Duration(seconds: 4);

  late final RepositorioChat _repositorio;
  final _texto = TextEditingController();
  final _desplazamiento = ScrollController();

  final List<Map<String, dynamic>> _mensajes = [];
  final Set<String> _ids = {};

  Timer? _temporizador;
  bool _cargando = true;
  bool _enviando = false;
  bool _consultando = false;
  bool _puedeEscribir = true;
  String? _error;
  String? _nombreContraparte;
  String? _tituloServicio;
  String _estado = '';

  @override
  void initState() {
    super.initState();
    _repositorio = widget.repositorio ?? RepositorioChat();
    _nombreContraparte = widget.nombreContraparte;
    _tituloServicio = widget.tituloServicio;
    _cargarInicial();
  }

  @override
  void dispose() {
    _temporizador?.cancel();
    _texto.dispose();
    _desplazamiento.dispose();
    super.dispose();
  }

  String? get _uidActual {
    if (widget.uidActualPrueba != null) return widget.uidActualPrueba;
    try {
      return FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  String _mensajeError(Object error) =>
      error.toString().replaceFirst('Exception: ', '');

  Future<void> _cargarInicial() async {
    setState(() {
      _cargando = true;
      _error = null;
    });

    try {
      final datos = await _repositorio.obtener(widget.solicitudId);
      if (!mounted) return;
      _aplicar(datos, reemplazar: true);
      setState(() => _cargando = false);
      _bajarAlFinal(animado: false);
      unawaited(_repositorio.marcarLeido(widget.solicitudId).catchError((_) {}));

      _temporizador?.cancel();
      _temporizador = Timer.periodic(_intervalo, (_) => _consultarNuevos());
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = _mensajeError(error);
      });
    }
  }

  void _aplicar(Map<String, dynamic> datos, {bool reemplazar = false}) {
    if (reemplazar) {
      _mensajes.clear();
      _ids.clear();
    }

    final lista = datos['mensajes'];
    if (lista is List) {
      for (final m in lista.whereType<Map>()) {
        final mensaje = Map<String, dynamic>.from(m);
        final id = '${mensaje['id'] ?? ''}';
        if (id.isEmpty || _ids.add(id)) _mensajes.add(mensaje);
      }
      _mensajes.sort(
        (a, b) => '${a['creadoEn'] ?? ''}'.compareTo('${b['creadoEn'] ?? ''}'),
      );
    }

    _puedeEscribir = datos['puedeEscribir'] != false;
    _estado = '${datos['estado'] ?? _estado}';
    if (datos['otroNombre'] != null) _nombreContraparte = '${datos['otroNombre']}';
    if (datos['titulo'] != null) _tituloServicio = '${datos['titulo']}';
  }

  Future<void> _consultarNuevos() async {
    if (_consultando || !mounted) return;
    _consultando = true;

    try {
      final desde = _mensajes.isEmpty ? null : '${_mensajes.last['creadoEn']}';
      final antes = _mensajes.length;
      final datos = await _repositorio.obtener(
        widget.solicitudId,
        desde: desde,
        silenciosa: true,
      );
      if (!mounted) return;

      setState(() => _aplicar(datos));
      if (_mensajes.length > antes) {
        _bajarAlFinal();
        unawaited(_repositorio.marcarLeido(widget.solicitudId).catchError((_) {}));
      }
    } catch (_) {
      // Sin conexión: se vuelve a intentar en la siguiente vuelta.
    } finally {
      _consultando = false;
    }
  }

  Future<void> _enviar() async {
    final texto = _texto.text.trim();
    if (texto.isEmpty || _enviando) return;

    setState(() => _enviando = true);
    try {
      final mensaje = await _repositorio.enviar(widget.solicitudId, texto);
      if (!mounted) return;
      _texto.clear();
      setState(() => _aplicar({'mensajes': [mensaje], 'puedeEscribir': true}));
      _bajarAlFinal();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_mensajeError(error))),
      );
      // Si el chat se cerró mientras escribía, se actualiza el estado.
      unawaited(_consultarNuevos());
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  void _bajarAlFinal({bool animado = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_desplazamiento.hasClients) return;
      final destino = _desplazamiento.position.maxScrollExtent;
      if (animado) {
        _desplazamiento.animateTo(
          destino,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      } else {
        _desplazamiento.jumpTo(destino);
      }
    });
  }

  String _hora(Object? iso) {
    final fecha = DateTime.tryParse('${iso ?? ''}')?.toLocal();
    if (fecha == null) return '';
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dos(fecha.hour)}:${dos(fecha.minute)}';
  }

  String _dia(Object? iso) {
    final fecha = DateTime.tryParse('${iso ?? ''}')?.toLocal();
    if (fecha == null) return '';
    final hoy = DateTime.now();
    final esHoy = fecha.year == hoy.year && fecha.month == hoy.month && fecha.day == hoy.day;
    if (esHoy) return 'Hoy';
    final ayer = hoy.subtract(const Duration(days: 1));
    if (fecha.year == ayer.year && fecha.month == ayer.month && fecha.day == ayer.day) {
      return 'Ayer';
    }
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dos(fecha.day)}/${dos(fecha.month)}/${fecha.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ColoresApp.fondoGeneral,
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _nombreContraparte ?? 'Chat',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              overflow: TextOverflow.ellipsis,
            ),
            if ((_tituloServicio ?? '').isNotEmpty)
              Text(
                _tituloServicio!,
                style: const TextStyle(fontSize: 12, color: ColoresApp.grisOscuro),
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _vistaError()
          : Column(
              children: [
                Expanded(child: _listaMensajes()),
                _barraInferior(),
              ],
            ),
    );
  }

  Widget _vistaError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.chat_bubble_outline, size: 40, color: ColoresApp.grisOscuro),
            const SizedBox(height: 12),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: _cargarInicial, child: const Text('Reintentar')),
          ],
        ),
      ),
    );
  }

  Widget _listaMensajes() {
    if (_mensajes.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            _puedeEscribir
                ? 'Aún no hay mensajes. Escribe para coordinar el servicio: '
                      'hora de llegada, detalles del lugar o materiales.'
                : 'No hubo mensajes en este servicio.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: ColoresApp.grisOscuro),
          ),
        ),
      );
    }

    final uid = _uidActual;

    return ListView.builder(
      controller: _desplazamiento,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      itemCount: _mensajes.length,
      itemBuilder: (context, indice) {
        final m = _mensajes[indice];
        final mio = m['autorUid'] == uid;
        final dia = _dia(m['creadoEn']);
        final diaAnterior = indice == 0 ? null : _dia(_mensajes[indice - 1]['creadoEn']);

        return Column(
          children: [
            if (dia != diaAnterior)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: ColoresApp.bordeSuave,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(dia, style: const TextStyle(fontSize: 12, color: ColoresApp.grisOscuro)),
                ),
              ),
            Align(
              alignment: mio ? Alignment.centerRight : Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.75 > 520
                      ? 520
                      : MediaQuery.of(context).size.width * 0.75,
                ),
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 3),
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                  decoration: BoxDecoration(
                    color: mio ? ColoresApp.turquesaPrincipal : ColoresApp.blanco,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(16),
                      topRight: const Radius.circular(16),
                      bottomLeft: Radius.circular(mio ? 16 : 4),
                      bottomRight: Radius.circular(mio ? 4 : 16),
                    ),
                    border: mio ? null : Border.all(color: ColoresApp.bordeSuave),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      SelectableText(
                        '${m['texto'] ?? ''}',
                        style: TextStyle(
                          fontSize: 15,
                          color: mio ? ColoresApp.blanco : ColoresApp.textoPrincipal,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _hora(m['creadoEn']),
                        style: TextStyle(
                          fontSize: 11,
                          color: mio ? const Color(0xCCFFFFFF) : ColoresApp.grisOscuro,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _barraInferior() {
    if (!_puedeEscribir) {
      return Container(
        width: double.infinity,
        color: ColoresApp.blanco,
        padding: const EdgeInsets.all(16),
        child: SafeArea(
          top: false,
          child: Text(
            _estado == 'Cancelada'
                ? 'El chat está cerrado porque el servicio se canceló.'
                : 'El chat está cerrado porque el servicio ya terminó.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: ColoresApp.grisOscuro),
          ),
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        color: ColoresApp.blanco,
        border: Border(top: BorderSide(color: ColoresApp.bordeSuave)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                key: const Key('campo_mensaje_chat'),
                controller: _texto,
                minLines: 1,
                maxLines: 5,
                maxLength: 1000,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _enviar(),
                decoration: InputDecoration(
                  hintText: 'Escribe un mensaje',
                  counterText: '',
                  filled: true,
                  fillColor: ColoresApp.fondoGeneral,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton.filled(
              key: const Key('boton_enviar_chat'),
              tooltip: 'Enviar',
              onPressed: _enviando ? null : _enviar,
              icon: _enviando
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.send_rounded),
              style: IconButton.styleFrom(backgroundColor: ColoresApp.turquesaPrincipal),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../nucleo/tema/colores_app.dart';

/// Abre el panel inferior modal de calificación mutua voluntaria (estilo inDrive).
///
/// Devuelve los datos de la calificación registrada si se envió correctamente,
/// o `null` si el usuario eligió "Ahora no" o cerró el panel.
Future<Map<String, dynamic>?> mostrarPanelCalificacionMutua({
  required BuildContext context,
  required bool calificandoAPrestador,
  required String nombreContraparte,
  required String tituloServicio,
  required Future<Map<String, dynamic>> Function(
    int estrellas,
    String comentario,
  )
  alEnviar,
  dynamic fotoBase64,
  dynamic fotoUrl,
}) {
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: ColoresApp.blanco,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _PanelCalificacionMutua(
      calificandoAPrestador: calificandoAPrestador,
      nombreContraparte: nombreContraparte,
      tituloServicio: tituloServicio,
      fotoBase64: fotoBase64,
      fotoUrl: fotoUrl,
      alEnviar: alEnviar,
    ),
  );
}

class _PanelCalificacionMutua extends StatefulWidget {
  const _PanelCalificacionMutua({
    required this.calificandoAPrestador,
    required this.nombreContraparte,
    required this.tituloServicio,
    required this.alEnviar,
    this.fotoBase64,
    this.fotoUrl,
  });

  final bool calificandoAPrestador;
  final String nombreContraparte;
  final String tituloServicio;
  final dynamic fotoBase64;
  final dynamic fotoUrl;
  final Future<Map<String, dynamic>> Function(int estrellas, String comentario)
  alEnviar;

  @override
  State<_PanelCalificacionMutua> createState() =>
      _EstadoPanelCalificacionMutua();
}

class _EstadoPanelCalificacionMutua extends State<_PanelCalificacionMutua> {
  static const Map<int, String> _descripcionesEstrellas = <int, String>{
    1: 'Muy mala',
    2: 'Mala',
    3: 'Regular',
    4: 'Buena',
    5: 'Excelente',
  };

  final TextEditingController _controladorComentario = TextEditingController();

  int _estrellas = 0;
  bool _enviando = false;
  String? _error;

  @override
  void dispose() {
    _controladorComentario.dispose();
    super.dispose();
  }

  ImageProvider? _resolverFoto() {
    final base64 = widget.fotoBase64;
    if (base64 is Uint8List && base64.isNotEmpty) {
      return MemoryImage(base64);
    }
    if (base64 is String && base64.trim().isNotEmpty) {
      try {
        return MemoryImage(base64Decode(base64.trim()));
      } catch (_) {
        // Ignora imagen mal formada y usa inicial.
      }
    }
    final url = (widget.fotoUrl ?? '').toString().trim();
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return NetworkImage(url);
    }
    return null;
  }

  String _mensajeErrorAmigable(Object error) {
    final texto = error.toString().replaceFirst('Exception: ', '').trim();
    if (texto.isEmpty) {
      return 'No se pudo enviar la calificación. Revisa tu conexión e inténtalo nuevamente.';
    }
    if (texto.toLowerCase().contains('socketexception') ||
        texto.toLowerCase().contains('clientexception')) {
      return 'Revisa tu conexión e inténtalo nuevamente.';
    }
    return texto;
  }

  Future<void> _enviar() async {
    if (_enviando) return;
    if (_estrellas < 1 || _estrellas > 5) {
      setState(() => _error = 'Debes seleccionar una puntuación.');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _enviando = true;
      _error = null;
    });

    try {
      final resultado = await widget.alEnviar(
        _estrellas,
        _controladorComentario.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop<Map<String, dynamic>>(resultado);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _error = _mensajeErrorAmigable(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final paddingTeclado = MediaQuery.of(context).viewInsets.bottom;
    final nombre = widget.nombreContraparte.trim().isEmpty
        ? (widget.calificandoAPrestador ? 'Prestador' : 'Solicitante')
        : widget.nombreContraparte.trim();
    final etiquetaRol = widget.calificandoAPrestador
        ? 'Prestador'
        : 'Solicitante';
    final tituloPanel = widget.calificandoAPrestador
        ? 'Califica al prestador'
        : 'Califica al solicitante';
    final foto = _resolverFoto();

    return PopScope(
      canPop: !_enviando,
      child: Padding(
        padding: EdgeInsets.only(bottom: paddingTeclado),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.9,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Indicador superior de arrastre
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: ColoresApp.bordeSuave,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),

              // A. Encabezado
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 10, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        tituloPanel,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: ColoresApp.azulTitulo,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cerrar',
                      onPressed: _enviando
                          ? null
                          : () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: ColoresApp.grisOscuro,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: ColoresApp.bordeSuave),

              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // B. Identidad de la contraparte y servicio
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: ColoresApp.grisClaro,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: ColoresApp.bordeSuave),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 26,
                              backgroundColor: ColoresApp.verdeMenta,
                              backgroundImage: foto,
                              child: foto == null
                                  ? Text(
                                      nombre[0].toUpperCase(),
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                        color: ColoresApp.verdeAzulado,
                                      ),
                                    )
                                  : null,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: ColoresApp.verdeMenta,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      etiquetaRol,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: ColoresApp.turquesaOscuro,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    nombre,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                      color: ColoresApp.azulTitulo,
                                    ),
                                  ),
                                  if (widget.tituloServicio.trim().isNotEmpty)
                                    Text(
                                      widget.tituloServicio.trim(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: ColoresApp.grisDescripcion,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 18),

                      // C. Pregunta principal
                      const Text(
                        '¿Cómo fue tu experiencia?',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                          color: ColoresApp.azulTitulo,
                        ),
                      ),

                      const SizedBox(height: 10),

                      // D. Estrellas interactivas (inicialmente ninguna seleccionada)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(5, (indice) {
                            final valor = indice + 1;
                            final seleccionada = valor <= _estrellas;
                            return Semantics(
                              button: true,
                              selected: seleccionada,
                              label:
                                  '$valor ${valor == 1 ? 'estrella' : 'estrellas'}',
                              child: IconButton(
                                key: Key('estrella_calificacion_$valor'),
                                tooltip:
                                    '$valor ${_descripcionesEstrellas[valor]}',
                                iconSize: 40,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 4,
                                ),
                                constraints: const BoxConstraints(
                                  minWidth: 48,
                                  minHeight: 48,
                                ),
                                onPressed: _enviando
                                    ? null
                                    : () {
                                        setState(() {
                                          _estrellas = valor;
                                          _error = null;
                                        });
                                      },
                                icon: AnimatedScale(
                                  scale: seleccionada ? 1.1 : 1.0,
                                  duration: const Duration(milliseconds: 140),
                                  child: Icon(
                                    seleccionada
                                        ? Icons.star_rounded
                                        : Icons.star_border_rounded,
                                    color: seleccionada
                                        ? const Color(0xFFF59E0B)
                                        : const Color(0xFFCBD5E1),
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
                      ),

                      const SizedBox(height: 4),
                      Text(
                        _estrellas > 0
                            ? _descripcionesEstrellas[_estrellas]!
                            : 'Toca una estrella para puntuar',
                        key: const Key('texto_descripcion_estrellas'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: _estrellas > 0
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: _estrellas > 0
                              ? ColoresApp.azulTitulo
                              : ColoresApp.grisDescripcion,
                        ),
                      ),

                      const SizedBox(height: 16),

                      // E. Comentario opcional
                      TextField(
                        key: const Key('campo_comentario_calificacion'),
                        controller: _controladorComentario,
                        enabled: !_enviando,
                        maxLines: 3,
                        minLines: 2,
                        maxLength: 500,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText:
                              'Cuéntanos cómo fue tu experiencia (opcional)',
                          filled: true,
                          fillColor: ColoresApp.grisClaro,
                          contentPadding: const EdgeInsets.all(14),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: ColoresApp.bordeSuave,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: ColoresApp.bordeSuave,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: ColoresApp.verdeAzulado,
                              width: 1.6,
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 4),
                      const Row(
                        children: [
                          Icon(
                            Icons.public_outlined,
                            size: 15,
                            color: ColoresApp.grisOscuro,
                          ),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Tu comentario será visible en el perfil público.',
                              style: TextStyle(
                                fontSize: 12,
                                color: ColoresApp.grisDescripcion,
                              ),
                            ),
                          ),
                        ],
                      ),

                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF5F5),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFFECACA)),
                          ),
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: ColoresApp.coral,
                            ),
                          ),
                        ),
                      ],

                      const SizedBox(height: 18),

                      // F. Botones
                      FilledButton(
                        key: const Key('boton_enviar_calificacion'),
                        style: FilledButton.styleFrom(
                          backgroundColor: ColoresApp.verdeAzulado,
                          foregroundColor: ColoresApp.blanco,
                          minimumSize: const Size(double.infinity, 50),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: (_estrellas == 0 || _enviando)
                            ? null
                            : _enviar,
                        child: _enviando
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: ColoresApp.blanco,
                                ),
                              )
                            : const Text('Enviar calificación'),
                      ),

                      const SizedBox(height: 8),

                      TextButton(
                        key: const Key('boton_calificar_ahora_no'),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(double.infinity, 46),
                          foregroundColor: ColoresApp.grisOscuro,
                        ),
                        onPressed: _enviando
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: const Text('Ahora no'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

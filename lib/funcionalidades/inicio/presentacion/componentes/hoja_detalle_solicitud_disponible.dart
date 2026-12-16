import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../nucleo/tema/colores_app.dart';

/// Hoja inferior modal moderna para consultar previamente una solicitud
/// disponible desde el inicio del prestador.
///
/// Reutiliza exactamente los flujos existentes de aceptación, perfil público
/// y "Cómo llegar" sin duplicar lógica de negocio ni mostrar resúmenes
/// financieros que corresponden al diálogo de confirmación.
Future<void> mostrarDetalleSolicitudDisponible(
  BuildContext context, {
  required Map<String, dynamic> solicitud,
  required bool disponibleParaTrabajar,
  required bool bloqueada,
  required VoidCallback alAceptar,
  required VoidCallback alVerSolicitante,
  VoidCallback? alComoLlegar,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x73102847),
    builder: (hojaContext) => _HojaDetalleSolicitudDisponible(
      solicitud: solicitud,
      disponibleParaTrabajar: disponibleParaTrabajar,
      bloqueada: bloqueada,
      alAceptar: () {
        Navigator.of(hojaContext).pop();
        alAceptar();
      },
      alVerSolicitante: () {
        Navigator.of(hojaContext).pop();
        alVerSolicitante();
      },
      alComoLlegar: alComoLlegar == null
          ? null
          : () {
              Navigator.of(hojaContext).pop();
              alComoLlegar();
            },
    ),
  );
}

class _HojaDetalleSolicitudDisponible extends StatefulWidget {
  const _HojaDetalleSolicitudDisponible({
    required this.solicitud,
    required this.disponibleParaTrabajar,
    required this.bloqueada,
    required this.alAceptar,
    required this.alVerSolicitante,
    this.alComoLlegar,
  });

  final Map<String, dynamic> solicitud;
  final bool disponibleParaTrabajar;
  final bool bloqueada;
  final VoidCallback alAceptar;
  final VoidCallback alVerSolicitante;
  final VoidCallback? alComoLlegar;

  @override
  State<_HojaDetalleSolicitudDisponible> createState() =>
      _EstadoHojaDetalleSolicitudDisponible();
}

class _EstadoHojaDetalleSolicitudDisponible
    extends State<_HojaDetalleSolicitudDisponible> {
  static const List<String> _mesesCortos = <String>[
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sep',
    'oct',
    'nov',
    'dic',
  ];

  bool _descripcionExpandida = false;

  String _formatearPrecio(dynamic montoCentavos) {
    final centavos = (montoCentavos as num?) ?? 0;
    final texto = (centavos / 100).toStringAsFixed(2).replaceAll('.', ',');
    return '\$$texto';
  }

  String _formatearFechaCorta(dynamic valor) {
    final fecha = DateTime.tryParse('$valor')?.toLocal();
    if (fecha == null) return 'Sin fecha';
    return '${fecha.day} ${_mesesCortos[fecha.month - 1]}';
  }

  String _formatearDistancia(num distanciaKm) {
    return '${distanciaKm.toStringAsFixed(1).replaceAll('.', ',')} km';
  }

  List<_ImagenMiniatura> _extraerImagenes() {
    final resultado = <_ImagenMiniatura>[];
    final s = widget.solicitud;

    void agregar(dynamic elemento) {
      if (elemento == null) return;
      if (elemento is Uint8List && elemento.isNotEmpty) {
        resultado.add(_ImagenMiniatura.bytes(elemento));
        return;
      }
      if (elemento is String) {
        final limpio = elemento.trim();
        if (limpio.isEmpty) return;
        if (limpio.startsWith('http://') || limpio.startsWith('https://')) {
          resultado.add(_ImagenMiniatura.url(limpio));
          return;
        }
        try {
          final sinPrefijo = limpio.contains(',')
              ? limpio.split(',').last
              : limpio;
          final bytes = base64Decode(sinPrefijo);
          if (bytes.isNotEmpty) {
            resultado.add(_ImagenMiniatura.bytes(bytes));
          }
        } catch (_) {}
      } else if (elemento is Map) {
        agregar(elemento['url'] ?? elemento['base64'] ?? elemento['fotoUrl']);
      }
    }

    final fotos = s['fotos'] ?? s['imagenes'];
    if (fotos is List) {
      for (final item in fotos) {
        agregar(item);
      }
    }
    agregar(s['fotoUrl']);
    agregar(s['fotoBase64']);
    return resultado;
  }

  ImageProvider? _fotoSolicitante() {
    final raw =
        widget.solicitud['solicitanteFotoBase64'] ??
        widget.solicitud['solicitanteFotoUrl'];
    if (raw is Uint8List && raw.isNotEmpty) return MemoryImage(raw);
    if (raw is String) {
      final limpio = raw.trim();
      if (limpio.isEmpty) return null;
      if (limpio.startsWith('http://') || limpio.startsWith('https://')) {
        return NetworkImage(limpio);
      }
      try {
        final sinPrefijo = limpio.contains(',')
            ? limpio.split(',').last
            : limpio;
        return MemoryImage(base64Decode(sinPrefijo));
      } catch (_) {}
    }
    return null;
  }

  void _ampliarImagen(_ImagenMiniatura imagen) {
    showDialog<void>(
      context: context,
      builder: (dialogo) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(
                child: imagen.bytes != null
                    ? Image.memory(imagen.bytes!, fit: BoxFit.contain)
                    : Image.network(imagen.url!, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.of(dialogo).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.solicitud;
    final titulo = (s['titulo'] ?? '').toString().trim();
    final descripcion = (s['descripcion'] ?? '').toString().trim();
    final ciudad = (s['ciudad'] ?? '').toString().trim();
    final sector = (s['sector'] ?? '').toString().trim();
    final horario = (s['horario'] ?? '').toString().trim();
    final duracion = (s['duracionEstimada'] ?? s['duracion'] ?? '')
        .toString()
        .trim();
    final distancia = s['distanciaKm'];
    final solicitanteUid = (s['solicitanteUid'] ?? '').toString().trim();
    final solicitanteNombre = (s['solicitanteNombre'] ?? 'Ver solicitante')
        .toString()
        .trim();
    final calificacionRaw =
        s['solicitanteCalificacion'] ?? s['calificacionSolicitantePromedio'];
    final totalCalifRaw = s['solicitanteTotalCalificaciones'];
    final imagenes = _extraerImagenes();
    final fotoSol = _fotoSolicitante();

    final lugarTexto = <String>[
      if (sector.isNotEmpty) sector else if (ciudad.isNotEmpty) ciudad,
      if (distancia is num) _formatearDistancia(distancia),
    ].join(' · ');

    final agendaTexto = <String>[
      _formatearFechaCorta(s['fechaServicio']),
      if (horario.isNotEmpty) horario,
      if (duracion.isNotEmpty) duracion,
    ].join(' · ');

    final esDescripcionLarga =
        descripcion.length > 130 || '\n'.allMatches(descripcion).length >= 2;

    return Container(
      key: const Key('hoja_detalle_solicitud_disponible'),
      decoration: const BoxDecoration(
        color: ColoresApp.blanco,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.86,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Indicador de arrastre + botón cerrar discreto
                Row(
                  children: [
                    const SizedBox(width: 36),
                    Expanded(
                      child: Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: ColoresApp.bordeSuave,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 36,
                      height: 36,
                      child: IconButton(
                        key: const Key('boton_cerrar_detalle_modal'),
                        tooltip: 'Cerrar',
                        padding: EdgeInsets.zero,
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: ColoresApp.textoSecundario,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 8),

                // 1. Título y precio
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        titulo,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: ColoresApp.azulMarino,
                          height: 1.25,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      _formatearPrecio(s['montoCentavos']),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: ColoresApp.textoPrincipal,
                      ),
                    ),
                  ],
                ),

                // 2. Descripción + miniatura(s) opcionales
                if (descripcion.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    descripcion,
                    maxLines: _descripcionExpandida ? null : 3,
                    overflow: _descripcionExpandida
                        ? TextOverflow.visible
                        : TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      color: ColoresApp.textoSecundario,
                      height: 1.45,
                    ),
                  ),
                  if (esDescripcionLarga)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        key: const Key('boton_ver_mas_descripcion'),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 0,
                            vertical: 4,
                          ),
                          minimumSize: const Size(0, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          foregroundColor: ColoresApp.turquesaPrincipal,
                        ),
                        onPressed: () => setState(
                          () => _descripcionExpandida = !_descripcionExpandida,
                        ),
                        child: Text(
                          _descripcionExpandida ? 'Ver menos' : 'Ver más',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],

                if (imagenes.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 76,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: imagenes.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, index) {
                        final img = imagenes[index];
                        return InkWell(
                          key: Key('miniatura_foto_detalle_$index'),
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _ampliarImagen(img),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: img.bytes != null
                                ? Image.memory(
                                    img.bytes!,
                                    width: 76,
                                    height: 76,
                                    fit: BoxFit.cover,
                                  )
                                : Image.network(
                                    img.url!,
                                    width: 76,
                                    height: 76,
                                    fit: BoxFit.cover,
                                  ),
                          ),
                        );
                      },
                    ),
                  ),
                ],

                const SizedBox(height: 14),
                const Divider(height: 1, color: ColoresApp.bordeSuave),
                const SizedBox(height: 14),

                // 3. Ubicación, distancia, fecha, hora y duración
                if (lugarTexto.isNotEmpty)
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        size: 18,
                        color: ColoresApp.turquesaPrincipal,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          lugarTexto,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: ColoresApp.textoPrincipal,
                          ),
                        ),
                      ),
                      if (widget.alComoLlegar != null)
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(0, 32),
                            foregroundColor: ColoresApp.turquesaPrincipal,
                          ),
                          onPressed: widget.alComoLlegar,
                          child: const Text(
                            'Cómo llegar',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(
                      Icons.calendar_today_outlined,
                      size: 17,
                      color: ColoresApp.turquesaPrincipal,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        agendaTexto,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: ColoresApp.textoSecundario,
                        ),
                      ),
                    ),
                  ],
                ),

                // 4. Información compacta del solicitante
                if (solicitanteUid.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Material(
                    color: ColoresApp.fondoGeneral,
                    borderRadius: BorderRadius.circular(14),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: const Key('boton_ver_solicitante_modal'),
                      onTap: widget.alVerSolicitante,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 18,
                              backgroundColor: ColoresApp.verdeMenta,
                              backgroundImage: fotoSol,
                              child: fotoSol == null
                                  ? Text(
                                      solicitanteNombre.isEmpty
                                          ? '?'
                                          : solicitanteNombre
                                                .substring(0, 1)
                                                .toUpperCase(),
                                      style: const TextStyle(
                                        color: ColoresApp.turquesaPrincipal,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    )
                                  : null,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    solicitanteNombre,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: ColoresApp.azulMarino,
                                    ),
                                  ),
                                  Text(
                                    _textoCalificacion(
                                      calificacionRaw,
                                      totalCalifRaw,
                                    ),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: ColoresApp.textoSecundario,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: ColoresApp.textoSecundario,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 18),

                // 5. Botón principal de ancho completo
                FilledButton(
                  key: const Key('boton_aceptar_desde_detalle_modal'),
                  style: FilledButton.styleFrom(
                    backgroundColor: widget.disponibleParaTrabajar
                        ? ColoresApp.turquesaPrincipal
                        : const Color(0xFFE2E8F0),
                    foregroundColor: widget.disponibleParaTrabajar
                        ? ColoresApp.blanco
                        : ColoresApp.textoSecundario,
                    minimumSize: const Size(double.infinity, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: widget.bloqueada || !widget.disponibleParaTrabajar
                      ? null
                      : widget.alAceptar,
                  child: Text(
                    widget.disponibleParaTrabajar
                        ? 'Aceptar servicio'
                        : 'No disponible',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _textoCalificacion(dynamic promedio, dynamic total) {
    if (promedio is num && promedio > 0) {
      final textoProm = promedio.toStringAsFixed(1).replaceAll('.', ',');
      if (total is num && total > 0) {
        return '★ $textoProm (${total.toInt()}) · Ver perfil';
      }
      return '★ $textoProm · Ver perfil';
    }
    return 'Ver perfil público';
  }
}

class _ImagenMiniatura {
  const _ImagenMiniatura._({this.bytes, this.url});

  factory _ImagenMiniatura.bytes(Uint8List bytes) =>
      _ImagenMiniatura._(bytes: bytes);

  factory _ImagenMiniatura.url(String url) => _ImagenMiniatura._(url: url);

  final Uint8List? bytes;
  final String? url;
}

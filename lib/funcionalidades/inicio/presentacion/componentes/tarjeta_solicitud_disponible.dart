import 'package:flutter/material.dart';

import '../../../../nucleo/servicios/catalogo_categorias.dart';
import '../../../../nucleo/tema/colores_app.dart';

/// Tarjeta limpia y minimalista para cada solicitud disponible del prestador.
/// Muestra únicamente categoría, precio, título, metadatos compactos y acciones.
class TarjetaSolicitudDisponible extends StatelessWidget {
  const TarjetaSolicitudDisponible({
    super.key,
    required this.solicitud,
    required this.bloqueada,
    required this.disponibleParaTrabajar,
    required this.alVerDetalle,
    required this.alAceptar,
    required this.alVerSolicitante,
    required this.alOcultar,
    this.alComoLlegar,
  });

  final Map<String, dynamic> solicitud;
  final bool bloqueada;
  final bool disponibleParaTrabajar;
  final VoidCallback alVerDetalle;
  final VoidCallback alAceptar;
  final VoidCallback alVerSolicitante;
  final VoidCallback alOcultar;
  final VoidCallback? alComoLlegar;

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

  static IconData _iconoCategoria(String categoria) {
    final normalizada = categoria.trim().toLowerCase();
    if (normalizada.contains('limpieza')) {
      return Icons.cleaning_services_outlined;
    }
    if (normalizada.contains('jardiner')) {
      return Icons.local_florist_outlined;
    }
    if (normalizada.contains('electric')) {
      return Icons.bolt_rounded;
    }
    return CatalogoCategorias.icono(categoria);
  }

  static String _formatearPrecio(dynamic montoCentavos) {
    final centavos = (montoCentavos as num?) ?? 0;
    final texto = (centavos / 100).toStringAsFixed(2).replaceAll('.', ',');
    return '\$$texto';
  }

  static String _formatearFechaCorta(dynamic valor) {
    final fecha = DateTime.tryParse('$valor')?.toLocal();
    if (fecha == null) return 'Sin fecha';
    return '${fecha.day} ${_mesesCortos[fecha.month - 1]}';
  }

  static String _formatearDistancia(num distanciaKm) {
    return '${distanciaKm.toStringAsFixed(1).replaceAll('.', ',')} km';
  }

  @override
  Widget build(BuildContext context) {
    final categoria = (solicitud['categoria'] ?? 'General').toString().trim();
    final titulo = (solicitud['titulo'] ?? '').toString().trim();
    final ciudad = (solicitud['ciudad'] ?? '').toString().trim();
    final sector = (solicitud['sector'] ?? '').toString().trim();
    final horario = (solicitud['horario'] ?? '').toString().trim();
    final distancia = solicitud['distanciaKm'];

    final ubicacion = sector.isNotEmpty ? sector : ciudad;
    final textoUbicacion = <String>[
      if (ubicacion.isNotEmpty) ubicacion,
      if (distancia is num) _formatearDistancia(distancia),
    ].join(' · ');

    final textoFecha = <String>[
      _formatearFechaCorta(solicitud['fechaServicio']),
      if (horario.isNotEmpty) horario,
    ].join(' · ');

    return Container(
      decoration: BoxDecoration(
        color: ColoresApp.blanco,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ColoresApp.bordeSuave),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A102847),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // PRIMERA FILA: Categoría (izquierda) + Precio y menú (derecha)
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: ColoresApp.verdeMenta,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _iconoCategoria(categoria),
                              size: 14,
                              color: ColoresApp.turquesaPrincipal,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                categoria,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: ColoresApp.azulMarino,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _formatearPrecio(solicitud['montoCentavos']),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: ColoresApp.textoPrincipal,
                      height: 1.1,
                    ),
                  ),
                  SizedBox(
                    width: 30,
                    height: 32,
                    child: PopupMenuButton<String>(
                      tooltip: 'Más opciones',
                      padding: EdgeInsets.zero,
                      icon: const Icon(
                        Icons.more_vert_rounded,
                        color: ColoresApp.textoSecundario,
                        size: 19,
                      ),
                      enabled: !bloqueada,
                      onSelected: (opcion) {
                        switch (opcion) {
                          case 'solicitante':
                            alVerSolicitante();
                          case 'llegar':
                            alComoLlegar?.call();
                          case 'ocultar':
                            alOcultar();
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem<String>(
                          value: 'solicitante',
                          child: Row(
                            children: [
                              Icon(Icons.person_outline, size: 18),
                              SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  'Ver solicitante',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (alComoLlegar != null)
                          const PopupMenuItem<String>(
                            value: 'llegar',
                            child: Row(
                              children: [
                                Icon(Icons.directions_outlined, size: 18),
                                SizedBox(width: 10),
                                Flexible(
                                  child: Text(
                                    'Cómo llegar',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const PopupMenuItem<String>(
                          value: 'ocultar',
                          child: Row(
                            children: [
                              Icon(Icons.visibility_off_outlined, size: 18),
                              SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  'Ocultar solicitud',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),

              // SEGUNDA FILA: Título destacado
              Text(
                titulo,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: ColoresApp.azulMarino,
                  height: 1.25,
                ),
              ),

              const SizedBox(height: 8),

              // TERCERA FILA: Sector · distancia + fecha · hora (adaptable)
              Wrap(
                spacing: 12,
                runSpacing: 4,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (textoUbicacion.isNotEmpty)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 15,
                          color: ColoresApp.turquesaPrincipal,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            textoUbicacion,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: ColoresApp.textoSecundario,
                            ),
                          ),
                        ),
                      ],
                    ),
                  Text(
                    textoFecha,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: ColoresApp.textoSecundario,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // CUARTA FILA: Ver detalles + Aceptar servicio
              LayoutBuilder(
                builder: (_, espacioBotones) {
                  final apilados = espacioBotones.maxWidth < 250;
                  final botonDetalle = OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: ColoresApp.blanco,
                      foregroundColor: ColoresApp.azulMarino,
                      side: const BorderSide(color: ColoresApp.bordeSuave),
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: alVerDetalle,
                    child: const Text(
                      'Ver detalles',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );

                  final botonAceptar = FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: disponibleParaTrabajar
                          ? ColoresApp.turquesaPrincipal
                          : const Color(0xFFE2E8F0),
                      foregroundColor: disponibleParaTrabajar
                          ? ColoresApp.blanco
                          : ColoresApp.textoSecundario,
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: bloqueada || !disponibleParaTrabajar
                        ? null
                        : alAceptar,
                    child: Text(
                      disponibleParaTrabajar
                          ? 'Aceptar servicio'
                          : 'No disponible',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );

                  if (apilados) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        botonDetalle,
                        const SizedBox(height: 8),
                        botonAceptar,
                      ],
                    );
                  }

                  return Row(
                    children: [
                      Expanded(child: botonDetalle),
                      const SizedBox(width: 10),
                      Expanded(child: botonAceptar),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../../../nucleo/tema/colores_app.dart';

/// Tarjeta minimalista y responsive para la pantalla "Mis servicios".
class TarjetaMiServicio extends StatelessWidget {
  const TarjetaMiServicio({
    super.key,
    required this.servicio,
    required this.esPrestador,
    required this.alAbrirDetalle,
    this.alCalificar,
    this.deshabilitarAcciones = false,
  });

  final Map<String, dynamic> servicio;
  final bool esPrestador;
  final VoidCallback alAbrirDetalle;
  final VoidCallback? alCalificar;
  final bool deshabilitarAcciones;

  static const Color _azulMarino = Color(0xFF102847);
  static const Color _verdeInstitucional = Color(0xFF008577);
  static const Color _verdeOscuro = Color(0xFF006F64);
  static const Color _textoSecundario = Color(0xFF586575);
  static const Color _bordeSuave = Color(0xFFE2E8F0);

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

  static String formatearPrecio(dynamic centavos) {
    if (centavos is! num) return '\$—';
    final texto = (centavos / 100).toStringAsFixed(2).replaceAll('.', ',');
    return '\$$texto';
  }

  static String formatearFechaCompacta(dynamic valor) {
    final fecha = DateTime.tryParse(valor?.toString() ?? '')?.toLocal();
    if (fecha == null) return 'Sin fecha';
    final mes = _mesesCortos[(fecha.month - 1).clamp(0, 11)];
    final hora = fecha.hour.toString().padLeft(2, '0');
    final min = fecha.minute.toString().padLeft(2, '0');
    return '${fecha.day} $mes · $hora:$min';
  }

  static IconData iconoCategoria(String? categoria) {
    switch (categoria) {
      case 'Soporte técnico':
        return Icons.laptop_mac_outlined;
      case 'Tutorías':
        return Icons.menu_book_outlined;
      case 'Reparaciones':
        return Icons.handyman_outlined;
      case 'Hogar':
        return Icons.weekend_outlined;
      case 'Mascotas':
        return Icons.pets_outlined;
      case 'Mudanzas':
        return Icons.local_shipping_outlined;
      default:
        return Icons.handshake_outlined;
    }
  }

  static ({Color fondo, Color texto, IconData icono, String etiqueta})
  _estiloEstado(String estado) {
    switch (estado) {
      case 'Publicada':
        return (
          fondo: const Color(0xFFF1F5F9),
          texto: const Color(0xFF475569),
          icono: Icons.schedule_rounded,
          etiqueta: 'Disponible',
        );
      case 'Aceptada':
        return (
          fondo: const Color(0xFFE0F2F1),
          texto: const Color(0xFF00695C),
          icono: Icons.check_rounded,
          etiqueta: 'Aceptada',
        );
      case 'En Proceso':
        return (
          fondo: const Color(0xFFE0EFFF),
          texto: const Color(0xFF075EA8),
          icono: Icons.access_time_rounded,
          etiqueta: 'En proceso',
        );
      case 'Completada':
        return (
          fondo: const Color(0xFFE3F7EA),
          texto: const Color(0xFF087443),
          icono: Icons.check_rounded,
          etiqueta: 'Completada',
        );
      case 'Cancelada':
        return (
          fondo: const Color(0xFFFDECEC),
          texto: const Color(0xFFB42318),
          icono: Icons.close_rounded,
          etiqueta: 'Cancelada',
        );
      default:
        return (
          fondo: const Color(0xFFF1F5F9),
          texto: const Color(0xFF475569),
          icono: Icons.info_outline_rounded,
          etiqueta: estado,
        );
    }
  }

  String get _ubicacionBreve {
    final sector = (servicio['sector'] ?? '').toString().trim();
    if (sector.isNotEmpty) return sector;
    final direccion = (servicio['direccion'] ?? '').toString().trim();
    if (direccion.isNotEmpty) return direccion;
    final ciudad = (servicio['ciudad'] ?? '').toString().trim();
    return ciudad.isNotEmpty ? ciudad : 'Ubicación por confirmar';
  }

  bool get _puedeCalificar {
    final estado = (servicio['estado'] ?? '').toString();
    if (estado != 'Completada') return false;
    final yaCalifico = esPrestador
        ? servicio['calificadaPorPrestador'] == true
        : servicio['calificadaPorSolicitante'] == true;
    if (yaCalifico) return false;
    final contraparteUid = esPrestador
        ? (servicio['solicitanteUid'] ?? '').toString().trim()
        : (servicio['prestadorUid'] ?? '').toString().trim();
    return contraparteUid.isNotEmpty && alCalificar != null;
  }

  @override
  Widget build(BuildContext context) {
    final id = (servicio['id'] ?? '').toString();
    final categoria = (servicio['categoria'] ?? 'Servicio').toString().trim();
    final titulo = (servicio['titulo'] ?? 'Servicio').toString().trim();
    final estado = (servicio['estado'] ?? 'Publicada').toString();
    final finalizacionSolicitada = servicio['finalizacionSolicitada'] == true;
    final estilo = _estiloEstado(estado);
    final mostrarCalificar = _puedeCalificar;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: ColoresApp.blanco,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _bordeSuave),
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
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('tarjeta_mi_servicio_$id'),
          onTap: deshabilitarAcciones ? null : alAbrirDetalle,
          hoverColor: const Color(0x08008577),
          splashColor: const Color(0x12008577),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Primera fila: categoría a la izquierda, badge de estado a la derecha
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(
                      iconoCategoria(categoria),
                      size: 21,
                      color: _verdeInstitucional,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        categoria,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: _textoSecundario,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: estilo.fondo,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(estilo.icono, size: 13.5, color: estilo.texto),
                          const SizedBox(width: 4),
                          Text(
                            estilo.etiqueta,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: estilo.texto,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Segunda fila: título en azul marino + precio destacado
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        titulo,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: _azulMarino,
                          height: 1.2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      formatearPrecio(servicio['montoCentavos']),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _azulMarino,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Tercera fila: ubicación breve + fecha compacta + flecha derecha
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 14,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.location_on_outlined,
                                size: 16,
                                color: _verdeInstitucional,
                              ),
                              const SizedBox(width: 4),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 175,
                                ),
                                child: Text(
                                  _ubicacionBreve,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: _textoSecundario,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.calendar_today_outlined,
                                size: 14.5,
                                color: _verdeInstitucional,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                formatearFechaCompacta(
                                  servicio['fechaServicio'],
                                ),
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: _textoSecundario,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: _textoSecundario,
                    ),
                  ],
                ),

                // Aviso discreto para confirmación de finalización pendiente
                if (estado == 'En Proceso' && finalizacionSolicitada) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE0EFFF),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.check_circle_outline_rounded,
                          size: 15,
                          color: Color(0xFF075EA8),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            esPrestador
                                ? 'Esperando confirmación de finalización'
                                : 'Confirmar finalización pendiente',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF075EA8),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // Acción compacta únicamente cuando está Completada sin calificar
                if (mostrarCalificar) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      key: Key('boton_calificar_historial_$id'),
                      style: ButtonStyle(
                        backgroundColor: WidgetStateProperty.resolveWith((s) {
                          if (s.contains(WidgetState.disabled)) {
                            return _verdeInstitucional.withValues(alpha: 0.45);
                          }
                          if (s.contains(WidgetState.hovered) ||
                              s.contains(WidgetState.pressed)) {
                            return _verdeOscuro;
                          }
                          return _verdeInstitucional;
                        }),
                        foregroundColor: const WidgetStatePropertyAll(
                          ColoresApp.blanco,
                        ),
                        padding: const WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                        ),
                        minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
                        shape: WidgetStatePropertyAll(
                          RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        elevation: const WidgetStatePropertyAll(0),
                      ),
                      onPressed: deshabilitarAcciones ? null : alCalificar,
                      icon: const Icon(
                        Icons.star_border_rounded,
                        size: 18,
                        color: ColoresApp.blanco,
                      ),
                      label: const Text(
                        'Calificar',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../../../nucleo/tema/colores_app.dart';
import '../../datos/preferencias_prestador.dart';

/// Opción de ordenamiento soportada por el servidor.
class OpcionOrdenPrestador {
  const OpcionOrdenPrestador({
    required this.clave,
    required this.etiqueta,
    required this.icono,
    this.requierePunto = false,
  });

  final String clave;
  final String etiqueta;
  final IconData icono;
  final bool requierePunto;
}

/// Resultado devuelto al pulsar "Aplicar filtros" en el panel inferior.
class ResultadoFiltrosPrestador {
  const ResultadoFiltrosPrestador({
    required this.categoria,
    required this.radio,
    required this.orden,
    this.solicitarUbicacion = false,
    this.avisosCercanosHabilitados,
  });

  final String categoria;
  final int radio;
  final String orden;

  /// Si es true, el usuario solicitó abrir el selector de ubicación desde el panel.
  final bool solicitarUbicacion;

  /// Estado deseado de avisos de trabajos cercanos (cuando se muestra el interruptor).
  final bool? avisosCercanosHabilitados;
}

/// Abre el panel inferior modal con los filtros de categoría, radio y orden.
Future<ResultadoFiltrosPrestador?> mostrarPanelFiltrosPrestador({
  required BuildContext context,
  required List<String> categorias,
  required List<OpcionOrdenPrestador> opcionesOrden,
  required String categoriaInicial,
  required int radioInicial,
  required String ordenInicial,
  required bool tienePunto,
  bool? avisosCercanosInicial,
}) {
  return showModalBottomSheet<ResultadoFiltrosPrestador>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: ColoresApp.blanco,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _PanelFiltrosPrestador(
      categorias: categorias,
      opcionesOrden: opcionesOrden,
      categoriaInicial: categoriaInicial,
      radioInicial: radioInicial,
      ordenInicial: ordenInicial,
      tienePunto: tienePunto,
      avisosCercanosInicial: avisosCercanosInicial,
    ),
  );
}

class _PanelFiltrosPrestador extends StatefulWidget {
  const _PanelFiltrosPrestador({
    required this.categorias,
    required this.opcionesOrden,
    required this.categoriaInicial,
    required this.radioInicial,
    required this.ordenInicial,
    required this.tienePunto,
    this.avisosCercanosInicial,
  });

  final List<String> categorias;
  final List<OpcionOrdenPrestador> opcionesOrden;
  final String categoriaInicial;
  final int radioInicial;
  final String ordenInicial;
  final bool tienePunto;
  final bool? avisosCercanosInicial;

  @override
  State<_PanelFiltrosPrestador> createState() => _EstadoPanelFiltrosPrestador();
}

class _EstadoPanelFiltrosPrestador extends State<_PanelFiltrosPrestador> {
  late String _categoria;
  late int _radio;
  late String _orden;
  bool? _avisosCercanos;

  @override
  void initState() {
    super.initState();
    _categoria = widget.categorias.contains(widget.categoriaInicial)
        ? widget.categoriaInicial
        : 'Todas';
    _radio = widget.radioInicial;
    _orden = (!widget.tienePunto && widget.ordenInicial == 'cercanas')
        ? 'recientes'
        : widget.ordenInicial;
    _avisosCercanos = widget.avisosCercanosInicial;
  }

  void _limpiarTemporal() {
    setState(() {
      _categoria = 'Todas';
      _radio = PreferenciasPrestador.radioPorDefecto;
      _orden = 'recientes';
    });
  }

  @override
  Widget build(BuildContext context) {
    final paddingTeclado = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: paddingTeclado),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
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

            // Encabezado del panel
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Filtrar solicitudes',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: ColoresApp.azulTitulo,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: ColoresApp.grisOscuro,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: ColoresApp.bordeSuave),

            // Contenido desplazable
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // A. Categoría
                    const Text(
                      'Categoría',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: ColoresApp.azulTitulo,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: widget.categorias.map((categoria) {
                        final seleccionada = _categoria == categoria;
                        return ChoiceChip(
                          label: Text(
                            categoria,
                            style: TextStyle(
                              color: ColoresApp.negroDestacado,
                              fontWeight: seleccionada
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              fontSize: 13.5,
                            ),
                          ),
                          selected: seleccionada,
                          selectedColor: ColoresApp.verdeMenta,
                          backgroundColor: ColoresApp.grisClaro,
                          checkmarkColor: ColoresApp.verdeAzulado,
                          side: BorderSide(
                            color: seleccionada
                                ? ColoresApp.verdeAzulado
                                : ColoresApp.bordeSuave,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          onSelected: (_) {
                            setState(() => _categoria = categoria);
                          },
                        );
                      }).toList(),
                    ),

                    const SizedBox(height: 20),

                    // B. Radio de búsqueda
                    const Text(
                      'Radio de búsqueda',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: ColoresApp.azulTitulo,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: PreferenciasPrestador.radiosDisponibles.map((
                        radio,
                      ) {
                        final seleccionado = _radio == radio;
                        return ChoiceChip(
                          key: Key('chip_radio_${radio}_km'),
                          label: Text(
                            '$radio km',
                            style: TextStyle(
                              color: widget.tienePunto
                                  ? (seleccionado
                                        ? ColoresApp.turquesaOscuro
                                        : ColoresApp.azulTitulo)
                                  : ColoresApp.grisOscuro,
                              fontWeight: seleccionado
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              fontSize: 13.5,
                            ),
                          ),
                          selected: seleccionado && widget.tienePunto,
                          selectedColor: ColoresApp.verdeMenta,
                          backgroundColor: ColoresApp.grisClaro,
                          checkmarkColor: ColoresApp.verdeAzulado,
                          side: BorderSide(
                            color: seleccionado && widget.tienePunto
                                ? ColoresApp.verdeAzulado
                                : ColoresApp.bordeSuave,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          onSelected: widget.tienePunto
                              ? (_) => setState(() => _radio = radio)
                              : null,
                        );
                      }).toList(),
                    ),

                    if (!widget.tienePunto) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: ColoresApp.verdeMenta.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.location_off_outlined,
                              size: 18,
                              color: ColoresApp.verdeAzulado,
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'Selecciona tu ubicación para activar el filtro por distancia.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: ColoresApp.azulTitulo,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                Navigator.of(context).pop(
                                  ResultadoFiltrosPrestador(
                                    categoria: _categoria,
                                    radio: _radio,
                                    orden: _orden,
                                    solicitarUbicacion: true,
                                  ),
                                );
                              },
                              child: const Text('Ubicar'),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 20),

                    // C. Ordenar por
                    const Text(
                      'Ordenar por',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: ColoresApp.azulTitulo,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...widget.opcionesOrden.map((opcion) {
                      final habilitada =
                          !opcion.requierePunto || widget.tienePunto;
                      final seleccionada = _orden == opcion.clave;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Material(
                          color: seleccionada
                              ? ColoresApp.verdeMenta
                              : ColoresApp.grisClaro.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(12),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            key: Key('opcion_orden_${opcion.clave}'),
                            onTap: habilitada
                                ? () => setState(() => _orden = opcion.clave)
                                : null,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      opcion.icono,
                                      size: 20,
                                      color: !habilitada
                                          ? ColoresApp.grisOscuro.withValues(
                                              alpha: 0.5,
                                            )
                                          : seleccionada
                                          ? ColoresApp.verdeAzulado
                                          : ColoresApp.azulTitulo,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        opcion.etiqueta,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: seleccionada
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: habilitada
                                              ? ColoresApp.azulTitulo
                                              : ColoresApp.grisOscuro
                                                    .withValues(alpha: 0.55),
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      seleccionada
                                          ? Icons.radio_button_checked_rounded
                                          : Icons.radio_button_off_rounded,
                                      size: 20,
                                      color: !habilitada
                                          ? ColoresApp.grisOscuro.withValues(
                                              alpha: 0.4,
                                            )
                                          : seleccionada
                                          ? ColoresApp.verdeAzulado
                                          : ColoresApp.grisOscuro,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                    if (_avisosCercanos != null) ...[
                      const SizedBox(height: 16),
                      const Divider(height: 1, color: ColoresApp.bordeSuave),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: ColoresApp.grisClaro,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: ColoresApp.bordeSuave),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.notifications_active_outlined,
                              size: 20,
                              color: ColoresApp.verdeAzulado,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Avisos de trabajos cercanos',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: ColoresApp.azulTitulo,
                                    ),
                                  ),
                                  Text(
                                    widget.tienePunto
                                        ? 'Usa tu ubicación seleccionada y radio para avisarte.'
                                        : 'Configura tu ubicación para recibir avisos cercanos.',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: ColoresApp.grisOscuro,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch(
                              key: const Key('switch_avisos_cercanos_panel'),
                              value: _avisosCercanos == true && widget.tienePunto,
                              activeThumbColor: ColoresApp.verdeAzulado,
                              onChanged: widget.tienePunto
                                  ? (valor) =>
                                        setState(() => _avisosCercanos = valor)
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // D. Acciones inferiores
            const Divider(height: 1, color: ColoresApp.bordeSuave),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('boton_limpiar_panel_filtros'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        foregroundColor: ColoresApp.azulTitulo,
                        side: const BorderSide(color: ColoresApp.bordeSuave),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: _limpiarTemporal,
                      child: const Text('Limpiar filtros'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      key: const Key('boton_aplicar_panel_filtros'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        backgroundColor: ColoresApp.verdeAzulado,
                        foregroundColor: ColoresApp.blanco,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () {
                        Navigator.of(context).pop(
                          ResultadoFiltrosPrestador(
                            categoria: _categoria,
                            radio: _radio,
                            orden: _orden,
                            avisosCercanosHabilitados: _avisosCercanos,
                          ),
                        );
                      },
                      child: const Text('Aplicar filtros'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

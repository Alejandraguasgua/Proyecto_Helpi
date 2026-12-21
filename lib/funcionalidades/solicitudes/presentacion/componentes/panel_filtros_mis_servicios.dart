import 'package:flutter/material.dart';

import '../../../../nucleo/tema/colores_app.dart';

/// Selección resultante del panel de filtros de "Mis servicios".
class FiltrosMisServicios {
  const FiltrosMisServicios({
    required this.categoria,
    required this.estado,
    required this.orden,
  });

  final String categoria;
  final String estado;
  final String orden;
}

/// Muestra un BottomSheet en móvil (< 600 px) o un diálogo compacto en
/// tablet/escritorio (>= 600 px) con los filtros de categoría, estado y orden.
Future<FiltrosMisServicios?> mostrarPanelFiltrosMisServicios({
  required BuildContext context,
  required List<String> categorias,
  required List<String> estados,
  required String categoriaInicial,
  required String estadoInicial,
  required String ordenInicial,
}) {
  final ancho = MediaQuery.sizeOf(context).width;
  final esEscritorio = ancho >= 600;

  if (esEscritorio) {
    return showDialog<FiltrosMisServicios>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: ColoresApp.blanco,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: _ContenidoPanelFiltrosMisServicios(
            categorias: categorias,
            estados: estados,
            categoriaInicial: categoriaInicial,
            estadoInicial: estadoInicial,
            ordenInicial: ordenInicial,
            esDialogo: true,
          ),
        ),
      ),
    );
  }

  return showModalBottomSheet<FiltrosMisServicios>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: ColoresApp.blanco,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => _ContenidoPanelFiltrosMisServicios(
      categorias: categorias,
      estados: estados,
      categoriaInicial: categoriaInicial,
      estadoInicial: estadoInicial,
      ordenInicial: ordenInicial,
      esDialogo: false,
    ),
  );
}

class _ContenidoPanelFiltrosMisServicios extends StatefulWidget {
  const _ContenidoPanelFiltrosMisServicios({
    required this.categorias,
    required this.estados,
    required this.categoriaInicial,
    required this.estadoInicial,
    required this.ordenInicial,
    required this.esDialogo,
  });

  final List<String> categorias;
  final List<String> estados;
  final String categoriaInicial;
  final String estadoInicial;
  final String ordenInicial;
  final bool esDialogo;

  @override
  State<_ContenidoPanelFiltrosMisServicios> createState() =>
      _EstadoContenidoPanelFiltrosMisServicios();
}

class _EstadoContenidoPanelFiltrosMisServicios
    extends State<_ContenidoPanelFiltrosMisServicios> {
  static const Color _azulMarino = Color(0xFF102847);
  static const Color _verdeInstitucional = Color(0xFF008577);
  static const Color _textoSecundario = Color(0xFF586575);
  static const Color _bordeSuave = Color(0xFFE2E8F0);

  late String _categoria;
  late String _estado;
  late String _orden;

  @override
  void initState() {
    super.initState();
    _categoria = widget.categorias.contains(widget.categoriaInicial)
        ? widget.categoriaInicial
        : 'Todas';
    _estado = widget.estados.contains(widget.estadoInicial)
        ? widget.estadoInicial
        : 'Todas';
    _orden = widget.ordenInicial;
  }

  String _etiquetaEstado(String estado) {
    if (estado == 'Todas') return 'Todos los estados';
    if (estado == 'Publicada') return 'Disponible';
    if (estado == 'En Proceso') return 'En proceso';
    return estado;
  }

  void _restablecer() {
    Navigator.of(context).pop(
      const FiltrosMisServicios(
        categoria: 'Todas',
        estado: 'Todas',
        orden: 'recientes',
      ),
    );
  }

  void _aplicar() {
    Navigator.of(context).pop(
      FiltrosMisServicios(
        categoria: _categoria,
        estado: _estado,
        orden: _orden,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        widget.esDialogo ? 20 : 12,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.esDialogo) ...[
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _bordeSuave,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Filtrar servicios',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: _azulMarino,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Cerrar',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(
                    Icons.close_rounded,
                    color: _textoSecundario,
                    size: 20,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Categoría',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _azulMarino,
              ),
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              key: ValueKey('filtro_ms_cat_$_categoria'),
              initialValue: _categoria,
              isExpanded: true,
              decoration: InputDecoration(
                filled: true,
                fillColor: const Color(0xFFF6F8FA),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _bordeSuave),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _bordeSuave),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: _verdeInstitucional,
                    width: 1.4,
                  ),
                ),
              ),
              items: widget.categorias.map((categoria) {
                return DropdownMenuItem<String>(
                  value: categoria,
                  child: Text(
                    categoria == 'Todas' ? 'Todas las categorías' : categoria,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: (valor) {
                if (valor != null) setState(() => _categoria = valor);
              },
            ),
            const SizedBox(height: 14),
            const Text(
              'Estado específico',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _azulMarino,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: widget.estados.map((estado) {
                final activo = _estado == estado;
                return ChoiceChip(
                  key: Key('chip_estado_filtro_$estado'),
                  selected: activo,
                  showCheckmark: false,
                  label: Text(_etiquetaEstado(estado)),
                  labelStyle: TextStyle(
                    fontSize: 12.5,
                    fontWeight: activo ? FontWeight.w700 : FontWeight.w500,
                    color: activo ? ColoresApp.blanco : _textoSecundario,
                  ),
                  backgroundColor: ColoresApp.blanco,
                  selectedColor: _verdeInstitucional,
                  side: BorderSide(
                    color: activo ? _verdeInstitucional : _bordeSuave,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  onSelected: (_) => setState(() => _estado = estado),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            const Text(
              'Ordenamiento',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _azulMarino,
              ),
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              key: ValueKey('filtro_ms_ord_$_orden'),
              initialValue: _orden,
              isExpanded: true,
              decoration: InputDecoration(
                filled: true,
                fillColor: const Color(0xFFF6F8FA),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _bordeSuave),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _bordeSuave),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: _verdeInstitucional,
                    width: 1.4,
                  ),
                ),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'recientes',
                  child: Text('Más recientes'),
                ),
                DropdownMenuItem(
                  value: 'fecha_servicio',
                  child: Text('Fecha del servicio'),
                ),
              ],
              onChanged: (valor) {
                if (valor != null) setState(() => _orden = valor);
              },
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const Key('boton_restablecer_filtros_mis_servicios'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _azulMarino,
                      side: const BorderSide(color: _bordeSuave),
                      minimumSize: const Size(0, 46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _restablecer,
                    child: const Text(
                      'Restablecer',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: const Key('boton_aplicar_filtros_mis_servicios'),
                    style: FilledButton.styleFrom(
                      backgroundColor: _verdeInstitucional,
                      foregroundColor: ColoresApp.blanco,
                      minimumSize: const Size(0, 46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _aplicar,
                    child: const Text(
                      'Aplicar filtros',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

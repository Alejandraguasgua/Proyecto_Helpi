import 'package:flutter/material.dart';

import '../../../../nucleo/tema/colores_app.dart';
import 'selector_vista_solicitudes.dart';

/// Fila horizontal única y adaptable con:
/// [ Buscar servicios / Buscar ] [ Filtros ] [ Lista | Mapa ]
class BuscadorSolicitudes extends StatelessWidget {
  const BuscadorSolicitudes({
    super.key,
    required this.controlador,
    required this.bloqueada,
    required this.cantidadFiltrosActivos,
    required this.alCambiarTexto,
    required this.alBuscar,
    required this.alLimpiarTexto,
    required this.alAbrirFiltros,
    this.mostrarMapa,
    this.alCambiarVista,
  });

  final TextEditingController controlador;
  final bool bloqueada;
  final int cantidadFiltrosActivos;
  final ValueChanged<String> alCambiarTexto;
  final VoidCallback alBuscar;
  final VoidCallback alLimpiarTexto;
  final VoidCallback alAbrirFiltros;
  final bool? mostrarMapa;
  final ValueChanged<bool>? alCambiarVista;

  @override
  Widget build(BuildContext context) {
    final escalaTexto = MediaQuery.textScalerOf(context).scale(1.0);

    return LayoutBuilder(
      builder: (_, espacio) {
        final ancho = espacio.maxWidth;
        final tieneSelector = mostrarMapa != null && alCambiarVista != null;

        // Prioriza mantener los 3 componentes en una misma fila horizontal.
        final soloIconosSelector =
            ancho < 345 || (ancho < 430 && escalaTexto > 1.15);
        final selectorCompacto = !soloIconosSelector && ancho < 460;
        final textoCorto = ancho < 395 || escalaTexto > 1.15;
        final sep = ancho < 360 ? 6.0 : 8.0;
        final tamanoFiltro = ancho < 360 ? 44.0 : 46.0;

        final campoBusqueda = Container(
          key: const Key('contenedor_busqueda_prestador'),
          height: 46,
          decoration: BoxDecoration(
            color: ColoresApp.blanco,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: ColoresApp.bordeSuave),
          ),
          child: Tooltip(
            message: 'Búsqueda por prefijo del título (pulsa Enter o la lupa)',
            child: TextField(
              key: const Key('campo_busqueda_prestador'),
              controller: controlador,
              textInputAction: TextInputAction.search,
              style: const TextStyle(
                fontSize: 14,
                color: ColoresApp.textoPrincipal,
              ),
              decoration: InputDecoration(
                hintText: textoCorto ? 'Buscar' : 'Buscar servicios',
                hintStyle: const TextStyle(
                  fontSize: 13.5,
                  color: ColoresApp.textoSecundario,
                ),
                filled: true,
                fillColor: Colors.transparent,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 12,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 36,
                  minHeight: 44,
                ),
                prefixIcon: IconButton(
                  tooltip: 'Buscar por prefijo del título',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 44,
                  ),
                  icon: const Icon(
                    Icons.search_rounded,
                    color: ColoresApp.textoSecundario,
                    size: 20,
                  ),
                  onPressed: bloqueada ? null : alBuscar,
                ),
                suffixIconConstraints: const BoxConstraints(
                  minWidth: 32,
                  minHeight: 44,
                ),
                suffixIcon: controlador.text.isNotEmpty
                    ? IconButton(
                        tooltip: 'Limpiar búsqueda',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 44,
                        ),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: ColoresApp.textoSecundario,
                          size: 18,
                        ),
                        onPressed: bloqueada ? null : alLimpiarTexto,
                      )
                    : null,
              ),
              onChanged: alCambiarTexto,
              onSubmitted: (_) {
                if (!bloqueada) alBuscar();
              },
            ),
          ),
        );

        final botonFiltros = Semantics(
          button: true,
          label: cantidadFiltrosActivos > 0
              ? 'Filtrar solicitudes ($cantidadFiltrosActivos filtros activos)'
              : 'Filtrar solicitudes',
          child: Tooltip(
            message: 'Filtrar solicitudes',
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Material(
                  color: ColoresApp.azulMarino,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: const Key('boton_abrir_filtros_prestador'),
                    onTap: bloqueada ? null : alAbrirFiltros,
                    child: SizedBox(
                      width: tamanoFiltro,
                      height: 46,
                      child: const Icon(
                        Icons.tune_rounded,
                        color: ColoresApp.blanco,
                        size: 21,
                      ),
                    ),
                  ),
                ),
                if (cantidadFiltrosActivos > 0)
                  Positioned(
                    top: -5,
                    right: -5,
                    child: IgnorePointer(
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 19,
                          minHeight: 19,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        decoration: BoxDecoration(
                          color: ColoresApp.turquesaPrincipal,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: ColoresApp.blanco,
                            width: 1.5,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '$cantidadFiltrosActivos',
                          style: const TextStyle(
                            color: ColoresApp.blanco,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );

        return Row(
          key: const Key('fila_controles_prestador'),
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: campoBusqueda),
            SizedBox(width: sep),
            botonFiltros,
            if (tieneSelector) ...[
              SizedBox(width: sep),
              SelectorVistaSolicitudes(
                mostrarMapa: mostrarMapa!,
                alCambiarVista: alCambiarVista!,
                soloIconos: soloIconosSelector,
                compacto: selectorCompacto,
              ),
            ],
          ],
        );
      },
    );
  }
}

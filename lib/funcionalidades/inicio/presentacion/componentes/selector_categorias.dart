import 'package:flutter/material.dart';

import '../../../../nucleo/servicios/catalogo_categorias.dart';
import '../../../../nucleo/tema/colores_app.dart';

/// Categorías del inicio (las configura dinámicamente el administrador).
Map<String, IconData> get categoriasInicio => {
  for (final categoria in CatalogoCategorias.conTodas)
    categoria: CatalogoCategorias.icono(categoria),
};

/// Cuadrícula moderna de categorías con tarjetas blancas, iconos turquesa y
/// adaptación responsive (2 cols en celulares pequeños, 3 en celulares amplios,
/// 4–5 en tablets y web).
class SelectorCategorias extends StatelessWidget {
  const SelectorCategorias({
    super.key,
    required this.seleccionada,
    required this.alSeleccionar,
  });

  final String seleccionada;
  final ValueChanged<String> alSeleccionar;

  @override
  Widget build(BuildContext context) {
    final categorias = categoriasInicio.entries.toList();

    return LayoutBuilder(
      builder: (context, espacio) {
        final columnas = _columnasParaAncho(espacio.maxWidth);
        final filas = <List<MapEntry<String, IconData>>>[];
        for (var i = 0; i < categorias.length; i += columnas) {
          final fin = (i + columnas).clamp(0, categorias.length);
          filas.add(categorias.sublist(i, fin));
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < filas.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = 0; j < columnas; j++) ...[
                      if (j > 0) const SizedBox(width: 10),
                      Expanded(
                        child: j < filas[i].length
                            ? _TarjetaCategoria(
                                nombre: filas[i][j].key,
                                icono: filas[i][j].value,
                                activa: seleccionada == filas[i][j].key,
                                alTocar: () => alSeleccionar(filas[i][j].key),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  int _columnasParaAncho(double ancho) {
    if (ancho < 330) return 2;
    if (ancho < 640) return 3;
    if (ancho < 960) return 4;
    return 5;
  }
}

class _TarjetaCategoria extends StatelessWidget {
  const _TarjetaCategoria({
    required this.nombre,
    required this.icono,
    required this.activa,
    required this.alTocar,
  });

  final String nombre;
  final IconData icono;
  final bool activa;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: activa,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        constraints: const BoxConstraints(minHeight: 86),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: activa ? ColoresApp.verdeMenta : ColoresApp.blanco,
          border: Border.all(
            color: activa
                ? ColoresApp.turquesaPrincipal
                : ColoresApp.bordeSuave,
            width: activa ? 1.5 : 1,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0A102847),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: alTocar,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: activa
                          ? ColoresApp.turquesaPrincipal
                          : ColoresApp.verdeMenta,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      icono,
                      size: 22,
                      color: activa
                          ? ColoresApp.blanco
                          : ColoresApp.turquesaPrincipal,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    nombre,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.2,
                      color: activa
                          ? ColoresApp.azulMarino
                          : ColoresApp.textoPrincipal,
                      fontWeight: activa ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

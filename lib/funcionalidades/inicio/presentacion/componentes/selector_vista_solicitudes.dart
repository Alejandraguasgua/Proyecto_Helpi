import 'package:flutter/material.dart';

import '../../../../nucleo/tema/colores_app.dart';

/// Selector segmentado Lista / Mapa con fondo gris claro y opción activa blanca.
/// Soporta modo compacto y modo solo iconos (con Tooltip y Semantics) para
/// mantenerse en la misma fila horizontal del buscador en pantallas estrechas.
class SelectorVistaSolicitudes extends StatelessWidget {
  const SelectorVistaSolicitudes({
    super.key,
    required this.mostrarMapa,
    required this.alCambiarVista,
    this.soloIconos = false,
    this.compacto = false,
  });

  final bool mostrarMapa;
  final ValueChanged<bool> alCambiarVista;
  final bool soloIconos;
  final bool compacto;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('selector_lista_mapa_prestador'),
      height: 46,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ColoresApp.bordeSuave),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _BotonSegmentoVista(
            key: const Key('boton_vista_lista'),
            etiqueta: 'Lista',
            icono: Icons.view_list_rounded,
            seleccionado: !mostrarMapa,
            soloIcono: soloIconos,
            compacto: compacto,
            alTocar: () {
              if (mostrarMapa) alCambiarVista(false);
            },
          ),
          const SizedBox(width: 2),
          _BotonSegmentoVista(
            key: const Key('boton_vista_mapa'),
            etiqueta: 'Mapa',
            icono: Icons.map_outlined,
            seleccionado: mostrarMapa,
            soloIcono: soloIconos,
            compacto: compacto,
            alTocar: () {
              if (!mostrarMapa) alCambiarVista(true);
            },
          ),
        ],
      ),
    );
  }
}

class _BotonSegmentoVista extends StatelessWidget {
  const _BotonSegmentoVista({
    super.key,
    required this.etiqueta,
    required this.icono,
    required this.seleccionado,
    required this.soloIcono,
    required this.compacto,
    required this.alTocar,
  });

  final String etiqueta;
  final IconData icono;
  final bool seleccionado;
  final bool soloIcono;
  final bool compacto;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final contenido = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      height: 38,
      padding: EdgeInsets.symmetric(
        horizontal: soloIcono ? 9 : (compacto ? 7 : 10),
      ),
      decoration: BoxDecoration(
        color: seleccionado ? ColoresApp.blanco : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        boxShadow: seleccionado
            ? const [
                BoxShadow(
                  color: Color(0x14102847),
                  blurRadius: 5,
                  offset: Offset(0, 1),
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icono,
            size: soloIcono ? 19 : (compacto ? 15 : 16),
            color: seleccionado
                ? ColoresApp.turquesaPrincipal
                : ColoresApp.textoSecundario,
          ),
          if (!soloIcono) ...[
            SizedBox(width: compacto ? 3 : 5),
            Text(
              etiqueta,
              style: TextStyle(
                fontSize: compacto ? 12 : 13,
                fontWeight: FontWeight.w700,
                color: seleccionado
                    ? ColoresApp.azulMarino
                    : ColoresApp.textoSecundario,
              ),
            ),
          ],
        ],
      ),
    );

    return Semantics(
      button: true,
      selected: seleccionado,
      label: etiqueta,
      child: Tooltip(
        message: etiqueta,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: alTocar, child: contenido),
        ),
      ),
    );
  }
}

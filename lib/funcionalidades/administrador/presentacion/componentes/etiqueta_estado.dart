import 'package:flutter/material.dart';

import 'estilos_admin.dart';

/// Etiqueta de estado semántica con fondo pastel, texto legible e icono opcional.
class EtiquetaEstado extends StatelessWidget {
  const EtiquetaEstado({
    super.key,
    required this.texto,
    required this.colorTexto,
    required this.colorFondo,
    this.icono,
  });

  factory EtiquetaEstado.activo(String texto, {IconData? icono}) =>
      EtiquetaEstado(
        texto: texto,
        colorTexto: EstilosAdmin.verde,
        colorFondo: EstilosAdmin.verdePastel,
        icono: icono,
      );

  factory EtiquetaEstado.pendiente(String texto, {IconData? icono}) =>
      EtiquetaEstado(
        texto: texto,
        colorTexto: EstilosAdmin.naranja,
        colorFondo: EstilosAdmin.naranjaPastel,
        icono: icono,
      );

  factory EtiquetaEstado.enProceso(String texto, {IconData? icono}) =>
      EtiquetaEstado(
        texto: texto,
        colorTexto: EstilosAdmin.azulEstado,
        colorFondo: EstilosAdmin.azulPastel,
        icono: icono,
      );

  factory EtiquetaEstado.peligro(String texto, {IconData? icono}) =>
      EtiquetaEstado(
        texto: texto,
        colorTexto: EstilosAdmin.rojo,
        colorFondo: EstilosAdmin.rojoPastel,
        icono: icono,
      );

  factory EtiquetaEstado.inactivo(String texto, {IconData? icono}) =>
      EtiquetaEstado(
        texto: texto,
        colorTexto: EstilosAdmin.gris,
        colorFondo: EstilosAdmin.grisPastel,
        icono: icono,
      );

  factory EtiquetaEstado.turquesa(String texto, {IconData? icono}) =>
      EtiquetaEstado(
        texto: texto,
        colorTexto: EstilosAdmin.turquesa,
        colorFondo: EstilosAdmin.turquesaPastel,
        icono: icono,
      );

  final String texto;
  final Color colorTexto;
  final Color colorFondo;
  final IconData? icono;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: colorFondo,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icono != null) ...[
            Icon(icono, size: 13, color: colorTexto),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              texto,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colorTexto,
                fontWeight: FontWeight.w700,
                fontSize: 11.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../../../nucleo/tema/colores_app.dart';

/// Tarjeta horizontal compacta de disponibilidad para trabajar del prestador.
class TarjetaDisponibilidad extends StatelessWidget {
  const TarjetaDisponibilidad({
    super.key,
    required this.disponible,
    required this.guardando,
    required this.alCambiar,
  });

  final bool disponible;
  final bool guardando;
  final ValueChanged<bool> alCambiar;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: ColoresApp.blanco,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D15324F),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: disponible
                  ? ColoresApp.verdeMenta
                  : ColoresApp.grisClaro,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.work_outline_rounded,
              size: 22,
              color: disponible
                  ? ColoresApp.verdeAzulado
                  : ColoresApp.grisOscuro,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  disponible ? 'Disponible para trabajar' : 'No disponible',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: disponible
                        ? ColoresApp.azulTitulo
                        : ColoresApp.grisOscuro,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  disponible
                      ? 'Recibirás avisos de nuevos servicios.'
                      : 'Los avisos de nuevos trabajos están pausados.',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: ColoresApp.grisDescripcion,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (guardando)
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: ColoresApp.verdeAzulado,
              ),
            )
          else
            Switch(
              key: const Key('switch_disponibilidad_prestador'),
              value: disponible,
              activeThumbColor: ColoresApp.blanco,
              activeTrackColor: ColoresApp.verdeAzulado,
              onChanged: alCambiar,
            ),
        ],
      ),
    );
  }
}

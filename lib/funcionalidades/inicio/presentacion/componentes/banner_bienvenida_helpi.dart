import 'package:flutter/material.dart';

import '../../../../nucleo/tema/colores_app.dart';

/// Banner de bienvenida compartido entre Solicitante y Prestador.
/// Conserva obligatoriamente la imagen original `fondo_prestador.jpeg`
/// con degradado azul marino para legibilidad. En el rol Prestador integra
/// el interruptor de disponibilidad dentro del propio banner.
class BannerBienvenidaHelpi extends StatelessWidget {
  const BannerBienvenidaHelpi({
    super.key,
    required this.nombre,
    required this.subtitulo,
    this.mostrarDisponibilidad = false,
    this.disponibleParaTrabajar = true,
    this.guardandoDisponibilidad = false,
    this.alCambiarDisponibilidad,
  });

  final String nombre;
  final String subtitulo;
  final bool mostrarDisponibilidad;
  final bool disponibleParaTrabajar;
  final bool guardandoDisponibilidad;
  final ValueChanged<bool>? alCambiarDisponibilidad;

  @override
  Widget build(BuildContext context) {
    final primerNombre = nombre.trim().isEmpty
        ? ''
        : nombre.trim().split(RegExp(r'\s+')).first;
    final saludo = primerNombre.isEmpty ? '¡Hola!' : '¡Hola, $primerNombre!';

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Stack(
        children: [
          Positioned.fill(
            child: Image.asset(
              'assets/imagenes/fondo_prestador.jpeg',
              fit: BoxFit.cover,
              alignment: Alignment.centerRight,
              excludeFromSemantics: true,
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  stops: [0.0, 0.62, 1.0],
                  colors: [
                    Color(0xF0102847),
                    Color(0xCC102847),
                    Color(0x73102847),
                  ],
                ),
              ),
            ),
          ),
          LayoutBuilder(
            builder: (context, espacio) {
              final compacto = espacio.maxWidth < 430;
              final capsulaDisponibilidad = mostrarDisponibilidad
                  ? _CapsulaDisponibilidadBanner(
                      disponible: disponibleParaTrabajar,
                      guardando: guardandoDisponibilidad,
                      alCambiar: alCambiarDisponibilidad,
                    )
                  : null;

              final bloqueTexto = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    saludo,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: ColoresApp.blanco,
                      fontSize: compacto ? 20 : 23,
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    subtitulo,
                    style: TextStyle(
                      color: ColoresApp.blanco.withValues(alpha: 0.92),
                      fontSize: compacto ? 13 : 14,
                      fontWeight: FontWeight.w500,
                      height: 1.35,
                    ),
                  ),
                ],
              );

              return ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: mostrarDisponibilidad ? 128 : 112,
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: compacto ? 16 : 20,
                    vertical: compacto ? 14 : 18,
                  ),
                  child: mostrarDisponibilidad
                      ? (compacto
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Align(
                                    alignment: Alignment.topRight,
                                    child: capsulaDisponibilidad!,
                                  ),
                                  const SizedBox(height: 10),
                                  bloqueTexto,
                                ],
                              )
                            : Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: bloqueTexto,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  capsulaDisponibilidad!,
                                ],
                              ))
                      : Align(
                          alignment: Alignment.centerLeft,
                          child: bloqueTexto,
                        ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CapsulaDisponibilidadBanner extends StatelessWidget {
  const _CapsulaDisponibilidadBanner({
    required this.disponible,
    required this.guardando,
    required this.alCambiar,
  });

  final bool disponible;
  final bool guardando;
  final ValueChanged<bool>? alCambiar;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('capsula_disponibilidad_banner'),
      padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.55),
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14102847),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              disponible ? 'Disponible para trabajar' : 'No disponible',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: disponible
                    ? ColoresApp.azulMarino
                    : ColoresApp.textoSecundario,
              ),
            ),
          ),
          const SizedBox(width: 6),
          if (guardando)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: ColoresApp.turquesaPrincipal,
                ),
              ),
            )
          else
            SizedBox(
              height: 32,
              child: Switch.adaptive(
                key: const Key('switch_disponibilidad_prestador'),
                value: disponible,
                activeThumbColor: ColoresApp.blanco,
                activeTrackColor: ColoresApp.turquesaPrincipal,
                inactiveThumbColor: ColoresApp.blanco,
                inactiveTrackColor: const Color(0xFFCBD5E1),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onChanged: alCambiar,
              ),
            ),
        ],
      ),
    );
  }
}

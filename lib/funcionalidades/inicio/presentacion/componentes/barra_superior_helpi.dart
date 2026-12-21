import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../nucleo/tema/colores_app.dart';
import '../../../billetera/datos/repositorio_billetera.dart';

/// Cabecera compartida de dos filas para los roles Solicitante y Prestador:
/// - Fila 1 (Solicitante): Logotipo | Ubicación completa en cápsula | Fotografía.
/// - Fila 1 (Prestador): Logotipo | Saldo | Icono de ubicación | Fotografía.
/// - Fila 2: Selector segmentado horizontal de roles de ancho completo.
class BarraSuperiorHelpi extends StatelessWidget {
  const BarraSuperiorHelpi({
    super.key,
    required this.seccion,
    required this.rol,
    required this.ciudad,
    required this.sector,
    required this.nombre,
    required this.alCambiarSeccion,
    required this.alCambiarRol,
    required this.alCambiarUbicacion,
    this.foto,
    this.guardandoRol = false,
    this.notificacionesSinLeer = 0,
    this.saldoCentavos,
    this.alAbrirSaldo,
    this.compactoUbicacion = false,
    this.chatsSinLeer = 0,
    this.alAbrirChats,
  });

  final int seccion;
  final String rol;
  final String ciudad;
  final String sector;
  final String nombre;

  final ValueChanged<int> alCambiarSeccion;
  final ValueChanged<String> alCambiarRol;
  final VoidCallback alCambiarUbicacion;

  final Uint8List? foto;
  final bool guardandoRol;

  /// Conservado por compatibilidad con llamadas existentes; la campana se muestra
  /// únicamente en la barra inferior para evitar duplicidad.
  final int notificacionesSinLeer;

  /// Saldo disponible; se muestra exclusivamente en el rol de prestador.
  final int? saldoCentavos;
  final VoidCallback? alAbrirSaldo;

  /// Conservado por compatibilidad; el rol Prestador siempre compacta la ubicación
  /// a un icono en la cabecera.
  final bool compactoUbicacion;

  /// Mensajes de chat sin leer (se muestra un número rojo sobre el botón).
  final int chatsSinLeer;

  /// Abre la lista de conversaciones. Si es null, el botón no se muestra.
  final VoidCallback? alAbrirChats;

  String get _textoUbicacionSolicitante {
    final c = ciudad.trim();
    final s = sector.trim();
    if (c.isNotEmpty && s.isNotEmpty) return '$c ($s)';
    if (c.isNotEmpty) return c;
    if (s.isNotEmpty) return s;
    return 'Elegir ubicación';
  }

  String get _tooltipUbicacion {
    final c = ciudad.trim();
    final s = sector.trim();
    if (c.isEmpty && s.isEmpty) return 'Seleccionar ubicación';
    if (s.isEmpty) return 'Ubicación actual: $c';
    return 'Ubicación actual: $c ($s)';
  }

  @override
  Widget build(BuildContext context) {
    final esPrestador = rol == 'prestador';
    final mostrarUbicacionSoloIcono = esPrestador || compactoUbicacion;
    final tieneSaldo = esPrestador && saldoCentavos != null;
    final nombreLimpio = nombre.trim();

    return LayoutBuilder(
      builder: (context, espacio) {
        final muyEstrecho = espacio.maxWidth < 360;
        final compacto = espacio.maxWidth < 420;
        final margenH = muyEstrecho ? 12.0 : (compacto ? 16.0 : 20.0);
        final sep = muyEstrecho ? 6.0 : 8.0;
        final tamanoControl = muyEstrecho ? 36.0 : 40.0;

        return DecoratedBox(
          decoration: const BoxDecoration(
            color: ColoresApp.blanco,
            border: Border(bottom: BorderSide(color: ColoresApp.bordeSuave)),
            boxShadow: [
              BoxShadow(
                color: Color(0x0A102847),
                blurRadius: 10,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(margenH, 10, margenH, 12),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // PRIMERA FILA: Logo + elementos del rol + avatar
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Image.asset(
                          'assets/imagenes/portada.png',
                          height: muyEstrecho ? 28 : (compacto ? 34 : 38),
                          fit: BoxFit.contain,
                          semanticLabel: 'Helpi',
                        ),
                        if (mostrarUbicacionSoloIcono) ...[
                          SizedBox(width: sep),
                          Expanded(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                if (tieneSaldo) ...[
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerRight,
                                      child: _PildoraSaldo(
                                        saldoCentavos: saldoCentavos!,
                                        alAbrirSaldo: alAbrirSaldo,
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: sep),
                                ],
                                Semantics(
                                  button: true,
                                  label: _tooltipUbicacion,
                                  child: Tooltip(
                                    message: _tooltipUbicacion,
                                    child: Material(
                                      color: ColoresApp.fondoGeneral,
                                      shape: const CircleBorder(
                                        side: BorderSide(
                                          color: ColoresApp.bordeSuave,
                                        ),
                                      ),
                                      clipBehavior: Clip.antiAlias,
                                      child: InkWell(
                                        key: const Key(
                                          'boton_ubicacion_superior',
                                        ),
                                        onTap: alCambiarUbicacion,
                                        child: SizedBox(
                                          width: tamanoControl,
                                          height: tamanoControl,
                                          child: const Icon(
                                            Icons.location_on_outlined,
                                            size: 20,
                                            color: ColoresApp.azulMarino,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(width: sep),
                        ] else ...[
                          SizedBox(width: sep),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: _CapsulaUbicacionSolicitante(
                                texto: _textoUbicacionSolicitante,
                                tooltip: _tooltipUbicacion,
                                alTocar: alCambiarUbicacion,
                              ),
                            ),
                          ),
                          SizedBox(width: sep),
                        ],
                        if (alAbrirChats != null) ...[
                          _BotonMensajes(
                            sinLeer: chatsSinLeer,
                            tamano: tamanoControl,
                            alTocar: alAbrirChats!,
                          ),
                          SizedBox(width: sep),
                        ],
                        _AvatarUsuarioCabecera(
                          foto: foto,
                          nombre: nombreLimpio,
                          tamano: muyEstrecho ? 34 : 38,
                          alTocar: () => alCambiarSeccion(3),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // SEGUNDA FILA: Selector segmentado horizontal de roles
                    _SelectorRol(
                      rol: rol,
                      guardandoRol: guardandoRol,
                      alCambiarRol: alCambiarRol,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Botón redondo de mensajes con el número de no leídos.
class _BotonMensajes extends StatelessWidget {
  const _BotonMensajes({
    required this.sinLeer,
    required this.tamano,
    required this.alTocar,
  });

  final int sinLeer;
  final double tamano;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final texto = sinLeer > 99 ? '99+' : '$sinLeer';

    return Semantics(
      button: true,
      label: sinLeer > 0 ? 'Mensajes, $texto sin leer' : 'Mensajes',
      child: Tooltip(
        message: 'Mensajes',
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Material(
              color: ColoresApp.fondoGeneral,
              shape: const CircleBorder(
                side: BorderSide(color: ColoresApp.bordeSuave),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const Key('boton_mensajes_superior'),
                onTap: alTocar,
                child: SizedBox(
                  width: tamano,
                  height: tamano,
                  child: const Icon(
                    Icons.chat_bubble_outline_rounded,
                    size: 20,
                    color: ColoresApp.azulMarino,
                  ),
                ),
              ),
            ),
            if (sinLeer > 0)
              Positioned(
                right: -4,
                top: -4,
                child: IgnorePointer(
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 18),
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: ColoresApp.coral,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: ColoresApp.blanco, width: 1.5),
                    ),
                    child: Text(
                      texto,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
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
  }
}

class _CapsulaUbicacionSolicitante extends StatelessWidget {
  const _CapsulaUbicacionSolicitante({
    required this.texto,
    required this.tooltip,
    required this.alTocar,
  });

  final String texto;
  final String tooltip;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: ColoresApp.fondoGeneral,
          shape: const StadiumBorder(
            side: BorderSide(color: ColoresApp.bordeSuave),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('boton_ubicacion_superior'),
            onTap: alTocar,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.location_on_rounded,
                    size: 16,
                    color: ColoresApp.turquesaPrincipal,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      texto,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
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
      ),
    );
  }
}

class _AvatarUsuarioCabecera extends StatelessWidget {
  const _AvatarUsuarioCabecera({
    required this.foto,
    required this.nombre,
    required this.alTocar,
    this.tamano = 38,
  });

  final Uint8List? foto;
  final String nombre;
  final VoidCallback alTocar;
  final double tamano;

  @override
  Widget build(BuildContext context) {
    final inicial = nombre.isEmpty ? '?' : nombre.substring(0, 1).toUpperCase();

    return Semantics(
      button: true,
      label: 'Mi perfil',
      child: Tooltip(
        message: 'Mi perfil',
        child: InkWell(
          key: const Key('boton_avatar_cabecera'),
          customBorder: const CircleBorder(),
          onTap: alTocar,
          child: Container(
            width: tamano,
            height: tamano,
            decoration: BoxDecoration(
              color: ColoresApp.verdeMenta,
              shape: BoxShape.circle,
              border: Border.all(color: ColoresApp.bordeSuave),
            ),
            child: foto != null
                ? ClipOval(
                    child: Image.memory(
                      foto!,
                      width: tamano,
                      height: tamano,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      filterQuality: FilterQuality.medium,
                      errorBuilder: (_, _, _) => Center(
                        child: Text(
                          inicial,
                          style: const TextStyle(
                            color: ColoresApp.turquesaPrincipal,
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  )
                : Center(
                    child: Text(
                      inicial,
                      style: const TextStyle(
                        color: ColoresApp.turquesaPrincipal,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _SelectorRol extends StatelessWidget {
  const _SelectorRol({
    required this.rol,
    required this.guardandoRol,
    required this.alCambiarRol,
  });

  final String rol;
  final bool guardandoRol;
  final ValueChanged<String> alCambiarRol;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ColoresApp.bordeSuave),
      ),
      child: Row(
        children: [
          Expanded(
            child: _OpcionRol(
              key: const Key('selector_rol_solicitante'),
              etiqueta: 'Solicitante',
              icono: Icons.person_search_outlined,
              activa: rol != 'prestador',
              alTocar: guardandoRol ? null : () => alCambiarRol('solicitante'),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _OpcionRol(
              key: const Key('selector_rol_prestador'),
              etiqueta: 'Prestador',
              icono: Icons.handyman_outlined,
              activa: rol == 'prestador',
              alTocar: guardandoRol ? null : () => alCambiarRol('prestador'),
            ),
          ),
        ],
      ),
    );
  }
}

class _OpcionRol extends StatelessWidget {
  const _OpcionRol({
    super.key,
    required this.etiqueta,
    required this.icono,
    required this.activa,
    required this.alTocar,
  });

  final String etiqueta;
  final IconData icono;
  final bool activa;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: activa,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: alTocar,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: activa ? ColoresApp.blanco : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              boxShadow: activa
                  ? const [
                      BoxShadow(
                        color: Color(0x14102847),
                        blurRadius: 6,
                        offset: Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icono,
                  size: 17,
                  color: activa
                      ? ColoresApp.turquesaPrincipal
                      : ColoresApp.textoSecundario,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    etiqueta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: activa ? FontWeight.w700 : FontWeight.w600,
                      color: activa
                          ? ColoresApp.turquesaPrincipal
                          : ColoresApp.textoSecundario,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PildoraSaldo extends StatelessWidget {
  const _PildoraSaldo({required this.saldoCentavos, required this.alAbrirSaldo});

  final int saldoCentavos;
  final VoidCallback? alAbrirSaldo;

  String _formatearMonto(int centavos) =>
      RepositorioBilletera.dolares(centavos);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Mi saldo ${_formatearMonto(saldoCentavos)}',
      child: Tooltip(
        message: 'Mi saldo',
        child: Material(
          color: ColoresApp.blanco,
          shape: const StadiumBorder(
            side: BorderSide(color: ColoresApp.bordeSuave),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('pildora_saldo_cabecera'),
            onTap: alAbrirSaldo,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.account_balance_wallet_outlined,
                    size: 16,
                    color: ColoresApp.azulMarino,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    _formatearMonto(saldoCentavos),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: ColoresApp.azulMarino,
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

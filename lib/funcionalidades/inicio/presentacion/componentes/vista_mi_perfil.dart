import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../nucleo/tema/colores_app.dart';
import '../../../billetera/datos/repositorio_billetera.dart';

/// Vista rediseñada de la sección "Mi perfil" de Helpi.
///
/// Organiza toda la información y acciones existentes en tarjetas
/// independientes, responsivas y coherentes con Material Design 3 y la
/// identidad visual de Helpi, sin alterar la lógica de negocio ni permisos.
class VistaMiPerfil extends StatelessWidget {
  const VistaMiPerfil({
    super.key,
    required this.perfil,
    required this.nombre,
    required this.uidActual,
    required this.esPrestador,
    required this.estadoProveedor,
    required this.proveedorAprobado,
    required this.esAdmin,
    required this.cargandoPerfil,
    required this.guardandoFoto,
    required this.guardandoRol,
    required this.cerrandoSesion,
    required this.eliminandoCuenta,
    required this.alActualizarPerfil,
    required this.alReintentarCarga,
    required this.alEditarPerfil,
    required this.alElegirFoto,
    required this.alQuitarFoto,
    required this.alVerResenas,
    required this.alVerificarTelefono,
    required this.alCambiarRol,
    required this.alAbrirSolicitudProveedor,
    required this.alAbrirSaldo,
    required this.alAbrirAdministrador,
    required this.alAbrirTerminos,
    required this.alAbrirPrivacidad,
    required this.alAbrirAyuda,
    required this.alCerrarSesion,
    required this.alEliminarCuenta,
    this.foto,
    this.errorPerfil,
    this.saldoCentavos,
  });

  final Map<String, dynamic> perfil;
  final String nombre;
  final String uidActual;
  final Uint8List? foto;
  final bool esPrestador;

  /// pendiente | aprobado | rechazado | revocado | ''
  final String estadoProveedor;
  final bool proveedorAprobado;
  final bool esAdmin;
  final int? saldoCentavos;

  final bool cargandoPerfil;
  final String? errorPerfil;
  final bool guardandoFoto;
  final bool guardandoRol;
  final bool cerrandoSesion;
  final bool eliminandoCuenta;

  final VoidCallback alActualizarPerfil;
  final VoidCallback alReintentarCarga;
  final VoidCallback alEditarPerfil;
  final VoidCallback alElegirFoto;
  final VoidCallback alQuitarFoto;
  final VoidCallback alVerResenas;
  final VoidCallback alVerificarTelefono;
  final ValueChanged<String> alCambiarRol;
  final VoidCallback alAbrirSolicitudProveedor;
  final VoidCallback alAbrirSaldo;
  final VoidCallback alAbrirAdministrador;
  final VoidCallback alAbrirTerminos;
  final VoidCallback alAbrirPrivacidad;
  final VoidCallback alAbrirAyuda;
  final VoidCallback alCerrarSesion;
  final VoidCallback alEliminarCuenta;

  static const double _separacionTarjetas = 14;
  static const double _anchoMaximoPerfil = 680;

  @override
  Widget build(BuildContext context) {
    final categorias = perfil['categorias'];
    final textoCategorias = categorias is List
        ? categorias
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .join(', ')
        : (categorias ?? '').toString().trim();

    final promedioRaw = esPrestador
        ? (perfil['promedioPrestador'] ?? perfil['promedio'])
        : perfil['promedioSolicitante'];
    final promedio = promedioRaw is num ? promedioRaw.toDouble() : null;
    final totalCalificaciones = esPrestador
        ? ((perfil['totalCalificacionesPrestador'] ??
                      perfil['totalCalificaciones'])
                  as num?)
              ?.toInt() ??
          0
        : (perfil['totalCalificacionesSolicitante'] as num?)?.toInt() ?? 0;

    final telefono = '${perfil['telefono'] ?? ''}'.trim();
    final telefonoVerificado =
        telefono.isNotEmpty &&
        perfil['telefonoVerificado'] == true &&
        perfil['telefonoVerificadoNumero'] == telefono;

    final ciudad = (perfil['ciudad'] ?? '').toString().trim();
    final sector = (perfil['sector'] ?? '').toString().trim();
    final habilidades = (perfil['habilidades'] ?? '').toString().trim();
    final presentacion = (perfil['presentacion'] ?? '').toString().trim();
    final disponibilidad = (perfil['disponibilidad'] ?? '').toString().trim();
    final motivoRechazo = (perfil['motivoRechazoProveedor'] ?? '')
        .toString()
        .trim();

    final tieneInfoPersonal =
        telefono.isNotEmpty ||
        ciudad.isNotEmpty ||
        sector.isNotEmpty ||
        textoCategorias.isNotEmpty ||
        habilidades.isNotEmpty ||
        presentacion.isNotEmpty ||
        disponibilidad.isNotEmpty;

    final ocupadoAccionCuenta = cerrandoSesion || eliminandoCuenta;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _anchoMaximoPerfil),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _EncabezadoPerfil(
              cargandoPerfil: cargandoPerfil,
              ocupadoAccionCuenta: ocupadoAccionCuenta,
              alActualizarPerfil: alActualizarPerfil,
              alEditarPerfil: alEditarPerfil,
            ),

            if (cargandoPerfil) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: const LinearProgressIndicator(minHeight: 3),
              ),
            ],

            if (errorPerfil != null) ...[
              const SizedBox(height: _separacionTarjetas),
              _TarjetaErrorPerfil(
                mensaje: errorPerfil!,
                cargando: cargandoPerfil,
                alReintentar: alReintentarCarga,
              ),
            ],

            if (cargandoPerfil && perfil.isEmpty) ...[
              const SizedBox(height: 48),
              const Center(child: CircularProgressIndicator()),
            ] else ...[
              const SizedBox(height: _separacionTarjetas),

              // 1. Tarjeta principal de identidad
              _TarjetaIdentidadPerfil(
                nombre: nombre,
                foto: foto,
                esPrestador: esPrestador,
                estadoProveedor: estadoProveedor,
                esAdmin: esAdmin,
                guardandoFoto: guardandoFoto,
                cargandoPerfil: cargandoPerfil,
                promedio: promedio,
                totalCalificaciones: totalCalificaciones,
                puedeVerResenas: uidActual.isNotEmpty,
                alElegirFoto: alElegirFoto,
                alQuitarFoto: alQuitarFoto,
                alVerResenas: alVerResenas,
              ),

              // 2. Información personal
              if (tieneInfoPersonal) ...[
                const SizedBox(height: _separacionTarjetas),
                _TarjetaInformacionPersonal(
                  telefono: telefono,
                  telefonoVerificado: telefonoVerificado,
                  ciudad: ciudad,
                  sector: sector,
                  categorias: textoCategorias,
                  habilidades: habilidades,
                  presentacion: presentacion,
                  disponibilidad: disponibilidad,
                  alVerificarTelefono: alVerificarTelefono,
                ),
              ],

              // 3. Gestión de roles ("Rol activo")
              const SizedBox(height: _separacionTarjetas),
              _TarjetaRolActivo(
                esPrestador: esPrestador,
                estadoProveedor: estadoProveedor,
                proveedorAprobado: proveedorAprobado,
                esAdmin: esAdmin,
                motivoRechazo: motivoRechazo,
                guardandoRol: guardandoRol,
                alCambiarRol: alCambiarRol,
                alAbrirSolicitudProveedor: alAbrirSolicitudProveedor,
              ),

              // 4. Tarjeta de Mi billetera ("Mi saldo")
              if (proveedorAprobado) ...[
                const SizedBox(height: _separacionTarjetas),
                _TarjetaMiSaldo(
                  saldoCentavos: saldoCentavos,
                  alAbrirSaldo: alAbrirSaldo,
                ),
              ],

              // 5. Administración (solo administradores)
              if (esAdmin) ...[
                const SizedBox(height: _separacionTarjetas),
                _TarjetaAdministracion(
                  alAbrirAdministrador: alAbrirAdministrador,
                ),
              ],

              // 6. Configuración y soporte
              const SizedBox(height: _separacionTarjetas),
              _TarjetaConfiguracionSoporte(
                alAbrirTerminos: alAbrirTerminos,
                alAbrirPrivacidad: alAbrirPrivacidad,
                alAbrirAyuda: alAbrirAyuda,
              ),

              // 7. Cierre de sesión (único botón)
              const SizedBox(height: 18),
              _BotonCerrarSesion(
                cerrandoSesion: cerrandoSesion,
                deshabilitado: ocupadoAccionCuenta,
                alCerrarSesion: alCerrarSesion,
              ),

              // 8. Eliminación de cuenta (tarjeta discreta)
              const SizedBox(height: _separacionTarjetas),
              _TarjetaEliminarCuenta(
                eliminandoCuenta: eliminandoCuenta,
                deshabilitado: ocupadoAccionCuenta,
                alEliminarCuenta: alEliminarCuenta,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Contenedor base reutilizable para las tarjetas de Mi perfil.
class _TarjetaPerfil extends StatelessWidget {
  const _TarjetaPerfil({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color = ColoresApp.blanco,
    this.colorBorde = ColoresApp.bordeSuave,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color colorBorde;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colorBorde),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A15324F),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class _EncabezadoPerfil extends StatelessWidget {
  const _EncabezadoPerfil({
    required this.cargandoPerfil,
    required this.ocupadoAccionCuenta,
    required this.alActualizarPerfil,
    required this.alEditarPerfil,
  });

  final bool cargandoPerfil;
  final bool ocupadoAccionCuenta;
  final VoidCallback alActualizarPerfil;
  final VoidCallback alEditarPerfil;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, espacio) {
        final muyEstrecho = espacio.maxWidth < 330;

        final botonActualizar = IconButton(
          onPressed: (cargandoPerfil || ocupadoAccionCuenta)
              ? null
              : alActualizarPerfil,
          tooltip: 'Actualizar perfil',
          style: IconButton.styleFrom(
            backgroundColor: ColoresApp.blanco,
            side: const BorderSide(color: ColoresApp.bordeSuave),
            minimumSize: const Size(44, 44),
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
          icon: const Icon(
            Icons.refresh_rounded,
            size: 20,
            color: ColoresApp.verdeAzulado,
          ),
        );

        final botonEditar = FilledButton.tonalIcon(
          style: FilledButton.styleFrom(
            backgroundColor: ColoresApp.verdeMenta,
            foregroundColor: ColoresApp.azulMarino,
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            textStyle: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          onPressed: ocupadoAccionCuenta ? null : alEditarPerfil,
          icon: const Icon(
            Icons.edit_outlined,
            size: 18,
            color: ColoresApp.verdeAzulado,
          ),
          label: const Text('Editar perfil'),
        );

        final titulo = const Text(
          'Mi perfil',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: ColoresApp.azulMarino,
            letterSpacing: -0.3,
          ),
        );

        if (muyEstrecho) {
          return Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              titulo,
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  botonActualizar,
                  const SizedBox(width: 6),
                  botonEditar,
                ],
              ),
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: titulo),
            const SizedBox(width: 8),
            botonActualizar,
            const SizedBox(width: 6),
            botonEditar,
          ],
        );
      },
    );
  }
}

class _TarjetaErrorPerfil extends StatelessWidget {
  const _TarjetaErrorPerfil({
    required this.mensaje,
    required this.cargando,
    required this.alReintentar,
  });

  final String mensaje;
  final bool cargando;
  final VoidCallback alReintentar;

  @override
  Widget build(BuildContext context) {
    return _TarjetaPerfil(
      color: const Color(0xFFFFF8F6),
      colorBorde: const Color(0xFFFAD1C8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              Icons.cloud_off_rounded,
              color: ColoresApp.coral,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mensaje,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: ColoresApp.grisOscuro,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 6),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    minimumSize: const Size(0, 38),
                    foregroundColor: ColoresApp.verdeAzulado,
                  ),
                  onPressed: cargando ? null : alReintentar,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Reintentar'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TarjetaIdentidadPerfil extends StatelessWidget {
  const _TarjetaIdentidadPerfil({
    required this.nombre,
    required this.foto,
    required this.esPrestador,
    required this.estadoProveedor,
    required this.esAdmin,
    required this.guardandoFoto,
    required this.cargandoPerfil,
    required this.promedio,
    required this.totalCalificaciones,
    required this.puedeVerResenas,
    required this.alElegirFoto,
    required this.alQuitarFoto,
    required this.alVerResenas,
  });

  final String nombre;
  final Uint8List? foto;
  final bool esPrestador;
  final String estadoProveedor;
  final bool esAdmin;
  final bool guardandoFoto;
  final bool cargandoPerfil;
  final double? promedio;
  final int totalCalificaciones;
  final bool puedeVerResenas;
  final VoidCallback alElegirFoto;
  final VoidCallback alQuitarFoto;
  final VoidCallback alVerResenas;

  @override
  Widget build(BuildContext context) {
    final nombreMostrado = nombre.trim().isEmpty
        ? 'Usuario de Helpi'
        : nombre.trim();
    final deshabilitarFoto = guardandoFoto || cargandoPerfil;

    final etiquetas = <Widget>[
      _EtiquetaCompacta(
        icono: esPrestador
            ? Icons.volunteer_activism_outlined
            : Icons.person_search_outlined,
        texto: esPrestador ? 'Prestador' : 'Solicitante',
        colorFondo: ColoresApp.verdeMenta,
        colorTexto: ColoresApp.azulMarino,
        colorIcono: ColoresApp.verdeAzulado,
      ),
    ];

    if (estadoProveedor == 'aprobado') {
      etiquetas.add(
        const _EtiquetaCompacta(
          icono: Icons.verified_rounded,
          texto: 'Verificado',
          colorFondo: Color(0xFFE8F7EE),
          colorTexto: Color(0xFF166534),
          colorIcono: Color(0xFF15803D),
        ),
      );
    } else if (estadoProveedor == 'pendiente') {
      etiquetas.add(
        const _EtiquetaCompacta(
          icono: Icons.hourglass_top_rounded,
          texto: 'En revisión',
          colorFondo: Color(0xFFFFF7E6),
          colorTexto: Color(0xFF92400E),
          colorIcono: Color(0xFFD97706),
        ),
      );
    } else if (estadoProveedor == 'rechazado') {
      etiquetas.add(
        const _EtiquetaCompacta(
          icono: Icons.error_outline_rounded,
          texto: 'Solicitud rechazada',
          colorFondo: Color(0xFFFFF1EE),
          colorTexto: Color(0xFF9A3412),
          colorIcono: ColoresApp.coral,
        ),
      );
    } else if (estadoProveedor == 'revocado') {
      etiquetas.add(
        const _EtiquetaCompacta(
          icono: Icons.remove_moderator_outlined,
          texto: 'Verificación retirada',
          colorFondo: Color(0xFFFFF1EE),
          colorTexto: Color(0xFF9A3412),
          colorIcono: ColoresApp.coral,
        ),
      );
    }

    if (esAdmin) {
      etiquetas.add(
        const _EtiquetaCompacta(
          icono: Icons.admin_panel_settings_outlined,
          texto: 'Administrador',
          colorFondo: Color(0xFFEBF2F7),
          colorTexto: ColoresApp.azulMarino,
          colorIcono: ColoresApp.azulMarino,
        ),
      );
    }

    return _TarjetaPerfil(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Avatar circular (92 px) con botón de cámara superpuesto
          SizedBox(
            width: 102,
            height: 102,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: ColoresApp.verdeMenta,
                      width: 3,
                    ),
                  ),
                  child: CircleAvatar(
                    radius: 44,
                    backgroundColor: ColoresApp.verdeMenta,
                    backgroundImage: foto == null ? null : MemoryImage(foto!),
                    child: foto == null
                        ? const Icon(
                            Icons.person_outline_rounded,
                            size: 44,
                            color: ColoresApp.verdeAzulado,
                          )
                        : null,
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Semantics(
                    button: true,
                    label: 'Cambiar foto de perfil',
                    child: Tooltip(
                      message: 'Cambiar foto de perfil',
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: Center(
                          child: Material(
                            color: ColoresApp.verdeAzulado,
                            shape: const CircleBorder(
                              side: BorderSide(
                                color: ColoresApp.blanco,
                                width: 2.5,
                              ),
                            ),
                            elevation: 2,
                            shadowColor: const Color(0x2815324F),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: deshabilitarFoto ? null : alElegirFoto,
                              child: SizedBox(
                                width: 34,
                                height: 34,
                                child: Center(
                                  child: guardandoFoto
                                      ? const SizedBox(
                                          width: 15,
                                          height: 15,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: ColoresApp.blanco,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.camera_alt_outlined,
                                          size: 17,
                                          color: ColoresApp.blanco,
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (foto != null) ...[
            const SizedBox(height: 2),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 36),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                foregroundColor: ColoresApp.grisOscuro,
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onPressed: deshabilitarFoto ? null : alQuitarFoto,
              child: const Text('Quitar foto'),
            ),
          ] else
            const SizedBox(height: 10),

          // Nombre completo centrado y destacado
          Text(
            nombreMostrado,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: ColoresApp.azulMarino,
              height: 1.2,
            ),
          ),

          const SizedBox(height: 8),

          // Etiquetas de rol activo y verificación
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: etiquetas,
          ),

          const SizedBox(height: 14),

          // Fila horizontal compacta de calificación y acceso a reseñas
          Material(
            color: ColoresApp.fondoInicio,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: puedeVerResenas ? alVerResenas : null,
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: ColoresApp.bordeSuave),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.star_rounded,
                      color: Color(0xFFF59E0B),
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: promedio != null
                          ? Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: promedio!.toStringAsFixed(1),
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: ColoresApp.azulMarino,
                                    ),
                                  ),
                                  if (totalCalificaciones > 0)
                                    TextSpan(
                                      text:
                                          ' · $totalCalificaciones ${totalCalificaciones == 1 ? 'reseña' : 'reseñas'}',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                        color: ColoresApp.grisOscuro,
                                      ),
                                    ),
                                ],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            )
                          : const Text(
                              'Sin calificaciones todavía',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: ColoresApp.grisOscuro,
                              ),
                            ),
                    ),
                    if (puedeVerResenas) ...[
                      const SizedBox(width: 8),
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Ver reseñas',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: ColoresApp.verdeAzulado,
                            ),
                          ),
                          SizedBox(width: 2),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: ColoresApp.verdeAzulado,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EtiquetaCompacta extends StatelessWidget {
  const _EtiquetaCompacta({
    required this.icono,
    required this.texto,
    required this.colorFondo,
    required this.colorTexto,
    required this.colorIcono,
  });

  final IconData icono;
  final String texto;
  final Color colorFondo;
  final Color colorTexto;
  final Color colorIcono;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: colorFondo,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono, size: 14, color: colorIcono),
          const SizedBox(width: 5),
          Text(
            texto,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: colorTexto,
            ),
          ),
        ],
      ),
    );
  }
}

class _TarjetaInformacionPersonal extends StatelessWidget {
  const _TarjetaInformacionPersonal({
    required this.telefono,
    required this.telefonoVerificado,
    required this.ciudad,
    required this.sector,
    required this.categorias,
    required this.habilidades,
    required this.presentacion,
    required this.disponibilidad,
    required this.alVerificarTelefono,
  });

  final String telefono;
  final bool telefonoVerificado;
  final String ciudad;
  final String sector;
  final String categorias;
  final String habilidades;
  final String presentacion;
  final String disponibilidad;
  final VoidCallback alVerificarTelefono;

  @override
  Widget build(BuildContext context) {
    final filas = <Widget>[];

    void agregarFila(Widget fila) {
      if (filas.isNotEmpty) {
        filas.add(
          const Divider(
            height: 1,
            thickness: 1,
            color: ColoresApp.bordeSuave,
          ),
        );
      }
      filas.add(fila);
    }

    if (telefono.isNotEmpty) {
      agregarFila(
        _FilaDatoPerfil(
          icono: Icons.phone_outlined,
          etiqueta: 'Teléfono',
          valor: telefono,
          accionDerecha: telefonoVerificado
              ? const _EtiquetaCompacta(
                  icono: Icons.verified_rounded,
                  texto: 'Verificado',
                  colorFondo: Color(0xFFE8F7EE),
                  colorTexto: Color(0xFF166534),
                  colorIcono: Color(0xFF15803D),
                )
              : TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: ColoresApp.verdeAzulado,
                    backgroundColor: ColoresApp.verdeMenta,
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: alVerificarTelefono,
                  icon: const Icon(Icons.sms_outlined, size: 16),
                  label: const Text('Verificar'),
                ),
        ),
      );
    }

    if (ciudad.isNotEmpty) {
      agregarFila(
        _FilaDatoPerfil(
          icono: Icons.location_city_outlined,
          etiqueta: 'Ciudad del perfil',
          valor: ciudad,
        ),
      );
    }

    if (sector.isNotEmpty) {
      agregarFila(
        _FilaDatoPerfil(
          icono: Icons.location_on_outlined,
          etiqueta: 'Sector del perfil',
          valor: sector,
        ),
      );
    }

    if (categorias.isNotEmpty) {
      agregarFila(
        _FilaDatoPerfil(
          icono: Icons.category_outlined,
          etiqueta: 'Categorías',
          valor: categorias,
        ),
      );
    }

    if (habilidades.isNotEmpty) {
      agregarFila(
        _FilaDatoPerfil(
          icono: Icons.handyman_outlined,
          etiqueta: 'Habilidades',
          valor: habilidades,
        ),
      );
    }

    if (presentacion.isNotEmpty) {
      agregarFila(
        _FilaDatoPerfil(
          icono: Icons.notes_rounded,
          etiqueta: 'Sobre mí',
          valor: presentacion,
        ),
      );
    }

    if (disponibilidad.isNotEmpty) {
      agregarFila(
        _FilaDatoPerfil(
          icono: Icons.schedule_outlined,
          etiqueta: 'Disponibilidad',
          valor: disponibilidad,
        ),
      );
    }

    return _TarjetaPerfil(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Información personal',
            style: TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              color: ColoresApp.azulMarino,
            ),
          ),
          const SizedBox(height: 8),
          ...filas,
        ],
      ),
    );
  }
}

class _FilaDatoPerfil extends StatelessWidget {
  const _FilaDatoPerfil({
    required this.icono,
    required this.etiqueta,
    required this.valor,
    this.accionDerecha,
  });

  final IconData icono;
  final String etiqueta;
  final String valor;
  final Widget? accionDerecha;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: ColoresApp.verdeMenta,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              icono,
              size: 20,
              color: ColoresApp.verdeAzulado,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  etiqueta,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: ColoresApp.grisOscuro,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  valor,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: ColoresApp.azulMarino,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          if (accionDerecha != null) ...[
            const SizedBox(width: 8),
            accionDerecha!,
          ],
        ],
      ),
    );
  }
}

class _TarjetaRolActivo extends StatelessWidget {
  const _TarjetaRolActivo({
    required this.esPrestador,
    required this.estadoProveedor,
    required this.proveedorAprobado,
    required this.esAdmin,
    required this.motivoRechazo,
    required this.guardandoRol,
    required this.alCambiarRol,
    required this.alAbrirSolicitudProveedor,
  });

  final bool esPrestador;
  final String estadoProveedor;
  final bool proveedorAprobado;
  final bool esAdmin;
  final String motivoRechazo;
  final bool guardandoRol;
  final ValueChanged<String> alCambiarRol;
  final VoidCallback alAbrirSolicitudProveedor;

  @override
  Widget build(BuildContext context) {
    // Si es administrador y no está aprobado como proveedor regular, el aviso
    // administrativo se agrupa en la tarjeta independiente "Administración".
    final mostrarEstadoProveedor = !(esAdmin && estadoProveedor != 'aprobado');

    return _TarjetaPerfil(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Rol activo',
            style: TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              color: ColoresApp.azulMarino,
            ),
          ),
          const SizedBox(height: 12),

          // Selector segmentado moderno
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: ColoresApp.grisClaro,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: ColoresApp.bordeSuave),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _OpcionSegmentadaRol(
                    etiqueta: 'Solicitante',
                    icono: Icons.person_search_outlined,
                    seleccionado: !esPrestador,
                    deshabilitado: guardandoRol,
                    alTocar: () => alCambiarRol('solicitante'),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _OpcionSegmentadaRol(
                    etiqueta: 'Prestador',
                    icono: proveedorAprobado
                        ? Icons.volunteer_activism_outlined
                        : Icons.lock_outline_rounded,
                    seleccionado: esPrestador,
                    deshabilitado: guardandoRol,
                    alTocar: () => alCambiarRol('prestador'),
                  ),
                ),
              ],
            ),
          ),

          if (mostrarEstadoProveedor) ...[
            const SizedBox(height: 12),
            _BannerEstadoProveedor(
              estadoProveedor: estadoProveedor,
              motivoRechazo: motivoRechazo,
              alAbrirSolicitudProveedor: alAbrirSolicitudProveedor,
            ),
          ],
        ],
      ),
    );
  }
}

class _OpcionSegmentadaRol extends StatelessWidget {
  const _OpcionSegmentadaRol({
    required this.etiqueta,
    required this.icono,
    required this.seleccionado,
    required this.deshabilitado,
    required this.alTocar,
  });

  final String etiqueta;
  final IconData icono;
  final bool seleccionado;
  final bool deshabilitado;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: seleccionado,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(11),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: deshabilitado ? null : alTocar,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: seleccionado ? ColoresApp.verdeMenta : Colors.transparent,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: seleccionado
                    ? ColoresApp.verdeAzulado.withValues(alpha: 0.45)
                    : Colors.transparent,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icono,
                  size: 19,
                  color: seleccionado
                      ? ColoresApp.verdeAzulado
                      : ColoresApp.grisOscuro,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    etiqueta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: seleccionado
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: seleccionado
                          ? ColoresApp.azulMarino
                          : ColoresApp.grisOscuro,
                    ),
                  ),
                ),
                if (seleccionado) ...[
                  const SizedBox(width: 5),
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: ColoresApp.verdeAzulado,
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

class _BannerEstadoProveedor extends StatelessWidget {
  const _BannerEstadoProveedor({
    required this.estadoProveedor,
    required this.motivoRechazo,
    required this.alAbrirSolicitudProveedor,
  });

  final String estadoProveedor;
  final String motivoRechazo;
  final VoidCallback alAbrirSolicitudProveedor;

  @override
  Widget build(BuildContext context) {
    final IconData icono;
    final Color colorIcono;
    final Color colorFondo;
    final Color colorBorde;
    final String titulo;
    final String texto;
    final String? accion;

    switch (estadoProveedor) {
      case 'aprobado':
        icono = Icons.verified_rounded;
        colorIcono = const Color(0xFF15803D);
        colorFondo = const Color(0xFFEFFAF3);
        colorBorde = const Color(0xFFBBF7D0);
        titulo = 'Proveedor verificado';
        texto = 'Tu identidad fue verificada. Ya puedes usar el rol Prestador.';
        accion = null;
      case 'pendiente':
        icono = Icons.hourglass_top_rounded;
        colorIcono = ColoresApp.verdeAzulado;
        colorFondo = ColoresApp.verdeMenta;
        colorBorde = ColoresApp.verdeAzulado.withValues(alpha: 0.25);
        titulo = 'Solicitud de proveedor en revisión';
        texto = 'Un administrador está revisando tus datos y tu cédula.';
        accion = 'Ver solicitud';
      case 'rechazado':
        icono = Icons.error_outline_rounded;
        colorIcono = ColoresApp.coral;
        colorFondo = const Color(0xFFFFF5F3);
        colorBorde = const Color(0xFFFAD1C8);
        titulo = 'Solicitud de proveedor rechazada';
        texto = motivoRechazo.isNotEmpty
            ? 'Motivo: $motivoRechazo'
            : 'Puedes corregir tus datos y enviarla de nuevo.';
        accion = 'Enviar de nuevo';
      case 'revocado':
        icono = Icons.remove_moderator_outlined;
        colorIcono = ColoresApp.coral;
        colorFondo = const Color(0xFFFFF5F3);
        colorBorde = const Color(0xFFFAD1C8);
        titulo = 'Verificación de proveedor retirada';
        texto = motivoRechazo.isNotEmpty
            ? 'Motivo: $motivoRechazo'
            : 'Puedes enviar una nueva solicitud.';
        accion = 'Solicitar de nuevo';
      default:
        icono = Icons.handyman_outlined;
        colorIcono = ColoresApp.verdeAzulado;
        colorFondo = ColoresApp.verdeMenta;
        colorBorde = ColoresApp.verdeAzulado.withValues(alpha: 0.25);
        titulo = '¿Quieres ofrecer tus servicios?';
        texto =
            'Envía tu solicitud con tu cédula para convertirte en '
            'proveedor verificado.';
        accion = 'Quiero ser proveedor';
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorFondo,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorBorde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icono, color: colorIcono, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: ColoresApp.azulMarino,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      texto,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: ColoresApp.grisOscuro,
                        height: 1.38,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (accion != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: colorIcono,
                  minimumSize: const Size(48, 38),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  textStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: alAbrirSolicitudProveedor,
                child: Text(accion),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TarjetaMiSaldo extends StatelessWidget {
  const _TarjetaMiSaldo({
    required this.saldoCentavos,
    required this.alAbrirSaldo,
  });

  final int? saldoCentavos;
  final VoidCallback alAbrirSaldo;

  @override
  Widget build(BuildContext context) {
    final textoSaldo = saldoCentavos != null
        ? RepositorioBilletera.dolares(saldoCentavos)
        : null;

    return Container(
      decoration: BoxDecoration(
        color: ColoresApp.verdeMenta,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: ColoresApp.verdeAzulado.withValues(alpha: 0.25),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A15324F),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: alAbrirSaldo,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: ColoresApp.verdeAzulado,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(
                    Icons.account_balance_wallet_outlined,
                    color: ColoresApp.blanco,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Flexible(
                            child: Text(
                              'Mi saldo',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: ColoresApp.azulMarino,
                              ),
                            ),
                          ),
                          if (textoSaldo != null) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: ColoresApp.blanco,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                textoSaldo,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: ColoresApp.verdeActivoFin,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        'Recarga saldo para aceptar solicitudes y revisa tus movimientos.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: ColoresApp.grisOscuro,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: ColoresApp.verdeAzulado,
                  size: 24,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TarjetaAdministracion extends StatelessWidget {
  const _TarjetaAdministracion({required this.alAbrirAdministrador});

  final VoidCallback alAbrirAdministrador;

  @override
  Widget build(BuildContext context) {
    return _TarjetaPerfil(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: ColoresApp.verdeMenta,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.admin_panel_settings_outlined,
                        color: ColoresApp.verdeAzulado,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Administración',
                        style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                          color: ColoresApp.azulMarino,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'Como administrador puedes usar el rol Prestador sin '
                  'verificar tu cédula.',
                  style: TextStyle(
                    fontSize: 13,
                    color: ColoresApp.grisOscuro,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: ColoresApp.bordeSuave),
          InkWell(
            onTap: alAbrirAdministrador,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Panel de administración',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: ColoresApp.azulMarino,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Panel de administración de Helpi',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: ColoresApp.grisOscuro,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 8),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: ColoresApp.verdeAzulado,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TarjetaConfiguracionSoporte extends StatelessWidget {
  const _TarjetaConfiguracionSoporte({
    required this.alAbrirTerminos,
    required this.alAbrirPrivacidad,
    required this.alAbrirAyuda,
  });

  final VoidCallback alAbrirTerminos;
  final VoidCallback alAbrirPrivacidad;
  final VoidCallback alAbrirAyuda;

  @override
  Widget build(BuildContext context) {
    return _TarjetaPerfil(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'Configuración y soporte',
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
                color: ColoresApp.azulMarino,
              ),
            ),
          ),
          _FilaNavegacionPerfil(
            icono: Icons.description_outlined,
            titulo: 'Términos y condiciones',
            subtitulo: 'Versión 1.0 · Consulta',
            alTocar: alAbrirTerminos,
          ),
          const Divider(
            height: 1,
            thickness: 1,
            indent: 66,
            endIndent: 16,
            color: ColoresApp.bordeSuave,
          ),
          _FilaNavegacionPerfil(
            icono: Icons.privacy_tip_outlined,
            titulo: 'Política de privacidad',
            subtitulo: 'Tratamiento de datos personales',
            alTocar: alAbrirPrivacidad,
          ),
          const Divider(
            height: 1,
            thickness: 1,
            indent: 66,
            endIndent: 16,
            color: ColoresApp.bordeSuave,
          ),
          _FilaNavegacionPerfil(
            icono: Icons.support_agent_outlined,
            titulo: 'Ayuda y soporte',
            subtitulo: 'Preguntas frecuentes y mensajes a soporte',
            alTocar: alAbrirAyuda,
          ),
        ],
      ),
    );
  }
}

class _FilaNavegacionPerfil extends StatelessWidget {
  const _FilaNavegacionPerfil({
    required this.icono,
    required this.titulo,
    required this.subtitulo,
    required this.alTocar,
  });

  final IconData icono;
  final String titulo;
  final String subtitulo;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: alTocar,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: ColoresApp.verdeMenta,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  icono,
                  size: 20,
                  color: ColoresApp.verdeAzulado,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: ColoresApp.azulMarino,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitulo,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: ColoresApp.grisOscuro,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: ColoresApp.grisOscuro,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BotonCerrarSesion extends StatelessWidget {
  const _BotonCerrarSesion({
    required this.cerrandoSesion,
    required this.deshabilitado,
    required this.alCerrarSesion,
  });

  final bool cerrandoSesion;
  final bool deshabilitado;
  final VoidCallback alCerrarSesion;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        backgroundColor: ColoresApp.blanco,
        foregroundColor: ColoresApp.azulMarino,
        side: const BorderSide(color: ColoresApp.bordeSuave, width: 1.2),
        minimumSize: const Size(double.infinity, 50),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        textStyle: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
      onPressed: deshabilitado ? null : alCerrarSesion,
      icon: cerrandoSesion
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: ColoresApp.verdeAzulado,
              ),
            )
          : const Icon(
              Icons.logout_rounded,
              size: 20,
              color: ColoresApp.verdeAzulado,
            ),
      label: Text(cerrandoSesion ? 'Cerrando sesión…' : 'Cerrar sesión'),
    );
  }
}

class _TarjetaEliminarCuenta extends StatelessWidget {
  const _TarjetaEliminarCuenta({
    required this.eliminandoCuenta,
    required this.deshabilitado,
    required this.alEliminarCuenta,
  });

  final bool eliminandoCuenta;
  final bool deshabilitado;
  final VoidCallback alEliminarCuenta;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF5F5),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: ColoresApp.coral,
                size: 20,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Eliminar cuenta',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: ColoresApp.azulMarino,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Eliminar tu cuenta borrará de forma permanente tu acceso y los '
            'datos personales de tu perfil. No debes tener servicios activos '
            'pendientes.',
            style: TextStyle(
              fontSize: 12.5,
              color: ColoresApp.grisOscuro,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: ColoresApp.coral,
              side: const BorderSide(color: ColoresApp.coral),
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            onPressed: deshabilitado ? null : alEliminarCuenta,
            icon: eliminandoCuenta
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: ColoresApp.coral,
                    ),
                  )
                : const Icon(Icons.delete_outline_rounded, size: 20),
            label: Text(
              eliminandoCuenta ? 'Eliminando cuenta…' : 'Eliminar mi cuenta',
            ),
          ),
        ],
      ),
    );
  }
}

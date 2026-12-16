import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../../bienvenida/presentacion/pantalla_bienvenida.dart';
import '../datos/repositorio_admin.dart';
import 'componentes/estilos_admin.dart';
import 'componentes/layout_admin_responsive.dart';
import 'componentes/menu_admin.dart';
import 'secciones/seccion_configuracion.dart';
import 'secciones/seccion_historial.dart';
import 'secciones/seccion_reportes.dart';
import 'secciones/seccion_resumen.dart';
import 'secciones/seccion_solicitudes.dart';
import 'secciones/seccion_soporte.dart';
import 'secciones/seccion_usuarios.dart';
import 'secciones/seccion_verificaciones.dart';

/// Panel de administración responsive de Helpi (computadora, tablet y celular).
///
/// Reutiliza una única lógica de negocio (`RepositorioAdmin`) y conserva el
/// estado de filtros, búsqueda y sección activa al redimensionar la ventana.
class PantallaAdmin extends StatefulWidget {
  const PantallaAdmin({
    super.key,
    this.repositorio,
    this.nombreAdmin,
    this.fotoAdminUrl,
    this.alVolverAHelpi,
    this.alCerrarSesion,
  });

  final RepositorioAdmin? repositorio;
  final String? nombreAdmin;
  final String? fotoAdminUrl;
  final VoidCallback? alVolverAHelpi;
  final VoidCallback? alCerrarSesion;

  @override
  State<PantallaAdmin> createState() => _EstadoPantallaAdmin();
}

class _EstadoPantallaAdmin extends State<PantallaAdmin> {
  late final RepositorioAdmin _repo = widget.repositorio ?? RepositorioAdmin();
  late Future<bool> _permiso = _cargarPermiso();

  SeccionAdmin _seccionActual = SeccionAdmin.dashboard;
  final Set<SeccionAdmin> _visitadas = {SeccionAdmin.dashboard};

  final _keyResumen = GlobalKey<EstadoSeccionResumen>();
  final _keyVerificaciones = GlobalKey<EstadoSeccionVerificaciones>();
  final _keyReportes = GlobalKey<EstadoSeccionReportes>();
  final _keySoporte = GlobalKey<EstadoSeccionSoporte>();
  final _keyHistorial = GlobalKey<EstadoSeccionHistorial>();
  final _keyConfiguracion = GlobalKey<EstadoSeccionConfiguracion>();

  Future<bool> _cargarPermiso() {
    return _repo.esAdministrador().timeout(const Duration(seconds: 15));
  }

  void _reintentarPermiso() {
    setState(() {
      _permiso = _cargarPermiso();
    });
  }

  String? get _nombreAdmin {
    final provisto = widget.nombreAdmin?.trim();
    if (provisto != null && provisto.isNotEmpty) return provisto;
    if (Firebase.apps.isNotEmpty) {
      final user = FirebaseAuth.instance.currentUser;
      final nombre = user?.displayName?.trim();
      if (nombre != null && nombre.isNotEmpty) return nombre;
      return user?.email?.trim();
    }
    return null;
  }

  String? get _fotoAdminUrl {
    final provista = widget.fotoAdminUrl?.trim();
    if (provista != null && provista.isNotEmpty) return provista;
    if (Firebase.apps.isNotEmpty) {
      return FirebaseAuth.instance.currentUser?.photoURL;
    }
    return null;
  }

  VoidCallback? get _accionActualizarActual {
    switch (_seccionActual) {
      case SeccionAdmin.dashboard:
        return () => _keyResumen.currentState?.recargar();
      case SeccionAdmin.verificaciones:
        return () => _keyVerificaciones.currentState?.recargar();
      case SeccionAdmin.reportes:
        return () => _keyReportes.currentState?.recargar();
      case SeccionAdmin.soporte:
        return () => _keySoporte.currentState?.recargar();
      case SeccionAdmin.historial:
        return () => _keyHistorial.currentState?.recargar();
      case SeccionAdmin.configuracion:
        return () => _keyConfiguracion.currentState?.recargar();
      case SeccionAdmin.usuarios:
      case SeccionAdmin.solicitudes:
        // Se actualizan automáticamente por stream en tiempo real.
        return null;
    }
  }

  void _seleccionarSeccion(SeccionAdmin seccion) {
    if (_seccionActual == seccion) return;
    setState(() {
      _seccionActual = seccion;
      _visitadas.add(seccion);
    });
  }

  void _volverAHelpi() {
    if (widget.alVolverAHelpi != null) {
      widget.alVolverAHelpi!();
      return;
    }
    Navigator.of(context).maybePop();
  }

  Future<void> _cerrarSesion() async {
    if (widget.alCerrarSesion != null) {
      widget.alCerrarSesion!();
      return;
    }
    final navegador = Navigator.of(context);
    if (Firebase.apps.isNotEmpty) {
      await FirebaseAuth.instance.signOut();
    }
    navegador.pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const PantallaBienvenida()),
      (_) => false,
    );
  }

  Widget _construirSeccion(SeccionAdmin seccion) {
    if (!_visitadas.contains(seccion)) {
      return const SizedBox.shrink();
    }

    switch (seccion) {
      case SeccionAdmin.dashboard:
        return SeccionResumen(key: _keyResumen, repo: _repo);
      case SeccionAdmin.usuarios:
        return SeccionUsuarios(repo: _repo);
      case SeccionAdmin.verificaciones:
        return SeccionVerificaciones(key: _keyVerificaciones, repo: _repo);
      case SeccionAdmin.solicitudes:
        return SeccionSolicitudes(repo: _repo);
      case SeccionAdmin.reportes:
        return SeccionReportes(key: _keyReportes, repo: _repo);
      case SeccionAdmin.soporte:
        return SeccionSoporte(key: _keySoporte, repo: _repo);
      case SeccionAdmin.historial:
        return SeccionHistorial(key: _keyHistorial, repo: _repo);
      case SeccionAdmin.configuracion:
        return SeccionConfiguracion(key: _keyConfiguracion, repo: _repo);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _permiso,
      builder: (context, instantanea) {
        if (instantanea.connectionState != ConnectionState.done) {
          return const Scaffold(
            backgroundColor: EstilosAdmin.fondoGeneral,
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (instantanea.hasError) {
          return Scaffold(
            backgroundColor: EstilosAdmin.fondoGeneral,
            appBar: AppBar(title: const Text('Administración')),
            body: MensajeConReintentoAdmin(
              mensaje:
                  'No pudimos verificar tus permisos de administrador. '
                  'Revisa tu conexión e inténtalo nuevamente.',
              alReintentar: _reintentarPermiso,
            ),
          );
        }

        if (instantanea.data != true) {
          return Scaffold(
            backgroundColor: EstilosAdmin.fondoGeneral,
            appBar: AppBar(title: const Text('Administración')),
            body: const EstadoVacioAdmin(
              icono: Icons.lock_outline_rounded,
              titulo: 'No tienes permiso para ver este panel.',
              descripcion:
                  'Esta sección es exclusiva para cuentas con rol de administrador.',
            ),
          );
        }

        return LayoutAdminResponsive(
          seccionActual: _seccionActual,
          nombreAdmin: _nombreAdmin,
          fotoAdminUrl: _fotoAdminUrl,
          alCambiarSeccion: _seleccionarSeccion,
          alVolverAHelpi: _volverAHelpi,
          alCerrarSesion: _cerrarSesion,
          alActualizar: _accionActualizarActual,
          contenido: IndexedStack(
            index: _seccionActual.index,
            children: [
              for (final seccion in SeccionAdmin.values)
                _construirSeccion(seccion),
            ],
          ),
        );
      },
    );
  }
}

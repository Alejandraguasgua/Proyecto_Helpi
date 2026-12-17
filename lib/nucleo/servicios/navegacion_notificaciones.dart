import 'package:flutter/material.dart';

import '../../funcionalidades/chat/presentacion/pantalla_chat.dart';
import '../../funcionalidades/inicio/presentacion/pantalla_perfil_prestador.dart';
import '../../funcionalidades/notificaciones/datos/repositorio_notificaciones.dart';
import '../../funcionalidades/solicitudes/datos/repositorio_solicitudes.dart';
import '../../funcionalidades/solicitudes/presentacion/pantalla_detalle_servicio.dart';
import '../componentes/componentes_helpi.dart';

/// Resultado de intentar navegar desde una notificación (push o campanita).
enum ResultadoNavegacionNotificacion {
  navegado,
  dialogoMostrado,
  ignoradoOtraCuenta,
  duplicadoOmitido,
  recursoNoDisponible,
  error,
}

/// Resolutor centralizado de navegación para notificaciones de Helpi.
///
/// Unifica el comportamiento entre:
/// - Notificaciones push (primer plano, segundo plano, app cerrada, Web SW).
/// - Centro interno de notificaciones (campanita).
class NavegacionNotificaciones {
  static String? _ultimaClaveAbierta;
  static DateTime? _ultimoMomentoApertura;
  static bool _navegando = false;

  /// Reinicia el estado interno de deduplicación (usado en cierre de sesión y pruebas).
  static void reiniciarEstado() {
    _ultimaClaveAbierta = null;
    _ultimoMomentoApertura = null;
    _navegando = false;
  }

  /// Tipos administrativos que muestran diálogo informativo en lugar de abrir un servicio.
  static const Set<String> tiposInformativos = <String>{
    'aviso_admin',
    'cuenta_suspendida',
    'cuenta_reactivada',
    'reporte_atendido',
  };

  static IconData iconoPorTipo(String? tipo) {
    switch (tipo) {
      case 'nueva_solicitud_zona':
        return Icons.location_on_outlined;
      case 'solicitud_aceptada':
        return Icons.handshake_outlined;
      case 'servicio_iniciado':
        return Icons.play_circle_outline_rounded;
      case 'finalizacion_solicitada':
        return Icons.fact_check_outlined;
      case 'servicio_completado':
        return Icons.verified_outlined;
      case 'servicio_cancelado':
        return Icons.cancel_outlined;
      case 'solicitud_republicada':
        return Icons.replay_rounded;
      case 'calificar_servicio':
      case 'calificacion_recibida':
        return Icons.star_outline_rounded;
      case 'recordatorio_finalizacion':
        return Icons.schedule_outlined;
      case 'mensaje_chat':
        return Icons.chat_bubble_outline_rounded;
      case 'aviso_admin':
      case 'cuenta_suspendida':
      case 'cuenta_reactivada':
      case 'reporte_atendido':
        return Icons.campaign_outlined;
      default:
        return Icons.notifications_outlined;
    }
  }

  static String tituloFallback(Map<String, dynamic> item) {
    final titulo = (item['titulo'] ?? '').toString().trim();
    if (titulo.isNotEmpty) return titulo;

    switch (item['tipo']?.toString()) {
      case 'nueva_solicitud_zona':
        return 'Nueva solicitud cerca de ti';
      case 'solicitud_aceptada':
        return 'Solicitud aceptada';
      case 'servicio_iniciado':
        return 'Servicio iniciado';
      case 'finalizacion_solicitada':
        return 'Confirmación de finalización pendiente';
      case 'servicio_completado':
        return 'Servicio completado';
      case 'servicio_cancelado':
        return 'Servicio cancelado';
      case 'calificar_servicio':
        return 'Califica tu experiencia';
      case 'calificacion_recibida':
        return 'Recibiste una nueva calificación';
      case 'aviso_admin':
        return 'Aviso de Helpi';
      case 'mensaje_chat':
        return 'Nuevo mensaje';
      default:
        return 'Aviso del servicio';
    }
  }

  /// Resuelve y ejecuta la navegación de una notificación verificando sesión,
  /// pertenencia a la cuenta autenticada y estado vigente del recurso.
  static Future<ResultadoNavegacionNotificacion> abrir({
    required BuildContext context,
    required Map<String, dynamic> datos,
    required String? uidAutenticado,
    RepositorioSolicitudes? repositorioSolicitudes,
    RepositorioNotificaciones? repositorioNotificaciones,
    VoidCallback? alActualizarLectura,
    DateTime Function()? reloj,
  }) async {
    final uidActual = (uidAutenticado ?? '').trim();
    if (uidActual.isEmpty) {
      return ResultadoNavegacionNotificacion.ignoradoOtraCuenta;
    }

    final destinatario = (datos['destinatarioUid'] ?? datos['uid'] ?? '')
        .toString()
        .trim();
    if (destinatario.isNotEmpty && destinatario != uidActual) {
      return ResultadoNavegacionNotificacion.ignoradoOtraCuenta;
    }

    final tipo = (datos['tipo'] ?? '').toString().trim();
    final solicitudId = (datos['solicitudId'] ?? '').toString().trim();
    final notificacionId = (datos['notificacionId'] ?? datos['id'] ?? '')
        .toString()
        .trim();

    final claveDedup = notificacionId.isNotEmpty
        ? 'n:$notificacionId'
        : 's:$tipo:$solicitudId';
    final ahora = (reloj ?? DateTime.now)();

    if (_navegando) {
      return ResultadoNavegacionNotificacion.duplicadoOmitido;
    }
    if (_ultimaClaveAbierta == claveDedup &&
        _ultimoMomentoApertura != null &&
        ahora.difference(_ultimoMomentoApertura!) < const Duration(seconds: 2)) {
      return ResultadoNavegacionNotificacion.duplicadoOmitido;
    }

    _navegando = true;
    _ultimaClaveAbierta = claveDedup;
    _ultimoMomentoApertura = ahora;

    final repoNotif = repositorioNotificaciones ?? RepositorioNotificaciones();
    final repoSol = repositorioSolicitudes ?? RepositorioSolicitudes();

    try {
      // Marcar como leída de forma idempotente si corresponde.
      if (datos['leida'] != true && notificacionId.isNotEmpty) {
        try {
          await repoNotif.marcarLeida(notificacionId);
          alActualizarLectura?.call();
        } catch (_) {
          // Si falla la marca de lectura por red, continuamos sin bloquear la vista.
        }
      }

      if (!context.mounted) {
        return ResultadoNavegacionNotificacion.error;
      }

      // 1. Avisos administrativos / estado de cuenta / aprobación o rechazo de proveedor.
      if (tiposInformativos.contains(tipo) ||
          (solicitudId.isEmpty && tipo != 'calificacion_recibida')) {
        informacion(
          context,
          tituloFallback(datos),
          (datos['mensaje'] ?? 'Tienes un nuevo aviso en Helpi.').toString(),
        );
        return ResultadoNavegacionNotificacion.dialogoMostrado;
      }

      // 2. Nueva calificación recibida sin solicitud asociada: abre reseñas del perfil.
      if (tipo == 'calificacion_recibida' && solicitudId.isEmpty) {
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => PantallaPerfilPrestador(uidPrestador: uidActual),
          ),
        );
        return ResultadoNavegacionNotificacion.navegado;
      }

      if (solicitudId.isEmpty) {
        aviso(
          context,
          'Esta notificación no tiene un servicio válido relacionado.',
        );
        return ResultadoNavegacionNotificacion.recursoNoDisponible;
      }

      // Mensaje de chat: abre la conversación directamente.
      if (tipo == 'mensaje_chat') {
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => PantallaChat(
              solicitudId: solicitudId,
              tituloServicio: datos['servicioTitulo']?.toString(),
            ),
          ),
        );
        return ResultadoNavegacionNotificacion.navegado;
      }

      // 3. Verificar estado actualizado del recurso en backend antes de abrirlo.
      Map<String, dynamic> solicitudActual;
      try {
        solicitudActual = await repoSol.obtener(solicitudId);
      } catch (error) {
        if (!context.mounted) {
          return ResultadoNavegacionNotificacion.error;
        }
        final textoError = error.toString().replaceFirst('Exception: ', '');
        aviso(
          context,
          textoError.isNotEmpty
              ? textoError
              : 'Esta solicitud ya no está disponible o no tienes acceso.',
        );
        return ResultadoNavegacionNotificacion.recursoNoDisponible;
      }

      if (!context.mounted) {
        return ResultadoNavegacionNotificacion.error;
      }

      // Si era una invitación por nueva solicitud cercana pero ya venció o fue cancelada/aceptada por otro:
      if (tipo == 'nueva_solicitud_zona') {
        final estado = (solicitudActual['estado'] ?? '').toString();
        final fechaServicio = DateTime.tryParse(
          (solicitudActual['fechaServicio'] ?? '').toString(),
        );
        final expirada =
            fechaServicio != null && fechaServicio.isBefore(ahora.toUtc());

        if (estado == 'Cancelada') {
          aviso(context, 'Esta solicitud fue cancelada por el solicitante.');
          return ResultadoNavegacionNotificacion.recursoNoDisponible;
        }
        if (estado == 'Publicada' && expirada) {
          aviso(context, 'Esta solicitud ya expiró.');
          return ResultadoNavegacionNotificacion.recursoNoDisponible;
        }
      }

      await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => PantallaDetalleServicio(
            id: solicitudId,
            repositorio: repositorioSolicitudes,
            abrirCalificacionSiPendiente: tipo == 'calificar_servicio',
          ),
        ),
      );

      return ResultadoNavegacionNotificacion.navegado;
    } finally {
      _navegando = false;
    }
  }
}

import 'package:flutter/foundation.dart';

/// Configuración centralizada de notificaciones push (Android y Flutter Web).
///
/// La clave pública VAPID de Firebase Web puede sobrescribirse por compilación con:
/// `--dart-define=HELPI_FCM_VAPID_KEY=<CLAVE_PUBLICA_VAPID>`.
/// Nunca se almacenan claves privadas en el cliente.
class ConfiguracionPush {
  static const String canalAndroidId = 'helpi_notificaciones';
  static const String canalAndroidNombre = 'Notificaciones de Helpi';
  static const String canalMetodoAndroid = 'com.proyecto.helpi/notificaciones';

  /// Clave pública VAPID del proyecto Firebase `helpi-95e83` (no es una clave privada).
  static const String vapidPublicaPorDefecto =
      'BOUPceC_P74p2l7cSzaUibeo6bkD8wrph_0W94TKaRYEjo44htL34fgN0awRGY36SKamHYNyyWP97YH3b7B8q9Q';

  static const String _vapidCompilacion = String.fromEnvironment(
    'HELPI_FCM_VAPID_KEY',
    defaultValue: vapidPublicaPorDefecto,
  );

  static String? _vapidPrueba;

  /// Clave pública VAPID activa para Web (vacía si se deshabilita explícitamente).
  static String get vapidKeyWeb =>
      (_vapidPrueba ?? _vapidCompilacion).trim();

  /// Indica si existe una clave pública VAPID válida para solicitar token web.
  static bool get tieneVapidWeb => vapidKeyWeb.isNotEmpty;

  /// Devuelve una versión enmascarada del token FCM para diagnóstico sin exponerlo completo.
  static String enmascararToken(String token) {
    final limpio = token.trim();
    if (limpio.length <= 10) return '***';
    return '${limpio.substring(0, 6)}…${limpio.substring(limpio.length - 4)} (len=${limpio.length})';
  }

  @visibleForTesting
  static void configurarVapidPrueba(String? valor) {
    _vapidPrueba = valor;
  }
}

import 'package:flutter/foundation.dart';

/// Configuración centralizada de la URL base de la API de Helpi.
///
/// Prioridad de resolución:
/// 1. `--dart-define=HELPI_API_BASE_URL=...` (URL explícita para cualquier entorno).
/// 2. `--dart-define=HELPI_ENTORNO=local` (resuelve automáticamente el servidor local
///    compatible con Web/Chrome, emulador Android y escritorio).
/// 3. Valor por defecto: servidor de producción en Render.
class ConfiguracionApi {
  static const String urlProduccion = 'https://servidor-helpi.onrender.com/api';
  static const int puertoLocalPorDefecto = 3000;

  static const String _urlExplicita = String.fromEnvironment(
    'HELPI_API_BASE_URL',
    defaultValue: '',
  );

  static const String _entorno = String.fromEnvironment(
    'HELPI_ENTORNO',
    defaultValue: 'produccion',
  );

  /// URL base activa para las solicitudes HTTP de la aplicación.
  static String get urlBase => resolverUrlBase(
    urlExplicita: _urlExplicita,
    entorno: _entorno,
    esWeb: kIsWeb,
    plataforma: defaultTargetPlatform,
    hostWeb: kIsWeb ? Uri.base.host : null,
  );

  /// Indica si la configuración activa apunta a un servidor local.
  static bool get esLocal => esUrlLocal(urlBase);

  /// Determina si [url] apunta a un entorno local de desarrollo.
  static bool esUrlLocal(String url) {
    final uri = Uri.tryParse(url);
    final host = uri?.host.toLowerCase() ?? '';
    return host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '10.0.2.2' ||
        host == '::1';
  }

  /// Resuelve la URL base de la API según parámetros de entorno y plataforma.
  @visibleForTesting
  static String resolverUrlBase({
    String urlExplicita = '',
    String entorno = 'produccion',
    required bool esWeb,
    required TargetPlatform plataforma,
    String? hostWeb,
  }) {
    final urlLimpia = _normalizarUrl(urlExplicita);
    if (urlLimpia.isNotEmpty) {
      return urlLimpia;
    }

    if (entorno.trim().toLowerCase() == 'local') {
      if (esWeb) {
        final host = (hostWeb ?? '').trim().toLowerCase() == '127.0.0.1'
            ? '127.0.0.1'
            : 'localhost';
        return 'http://$host:$puertoLocalPorDefecto/api';
      }

      if (plataforma == TargetPlatform.android) {
        return 'http://10.0.2.2:$puertoLocalPorDefecto/api';
      }

      return 'http://localhost:$puertoLocalPorDefecto/api';
    }

    return urlProduccion;
  }

  static String _normalizarUrl(String valor) {
    var limpia = valor.trim();
    while (limpia.endsWith('/')) {
      limpia = limpia.substring(0, limpia.length - 1);
    }
    return limpia;
  }
}

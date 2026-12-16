import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

enum EstadoTokenMapbox { valido, ausente, privadoNoPermitido }

/// Configuración centralizada de Mapbox y del estilo personalizado Helpi Map.
///
/// `Helpi Map` importa `mapbox://styles/mapbox/standard` (Mapbox Standard),
/// por lo que NO es compatible con Static Tiles API (teselas ráster).
/// Se renderiza vectorialmente mediante:
/// - `mapbox_maps_flutter` (SDK nativo) en Android.
/// - Mapbox GL JS v3 (`MapaMapboxWeb`) en Flutter Web.
abstract final class ConfiguracionMapbox {
  static const String estiloHelpi =
      'mapbox://styles/mariafer1perez23/cmxmj1anj00ie01segousdb8h';

  static const String estiloRespaldo = MapboxStyles.MAPBOX_STREETS;

  static String? _ultimoTokenAplicado;

  /// Evalúa un token sin imprimirlo en registros.
  static ({EstadoTokenMapbox estado, String token}) validarToken(
    String? valor,
  ) {
    final limpio = (valor ?? '').trim();
    if (limpio.startsWith('sk.')) {
      return (estado: EstadoTokenMapbox.privadoNoPermitido, token: '');
    }
    if (limpio.isEmpty ||
        limpio == 'PEGA_AQUI_MI_TOKEN_PUBLICO_PK' ||
        !limpio.startsWith('pk.') ||
        limpio.length <= 10) {
      return (estado: EstadoTokenMapbox.ausente, token: '');
    }
    return (estado: EstadoTokenMapbox.valido, token: limpio);
  }

  /// Lee el token público desde `dotenv` si ya está inicializado.
  static ({EstadoTokenMapbox estado, String token}) leerTokenActual() {
    if (!dotenv.isInitialized) {
      return (estado: EstadoTokenMapbox.ausente, token: '');
    }
    return validarToken(dotenv.maybeGet('MAPBOX_ACCESS_TOKEN'));
  }

  /// Configura el token en el SDK nativo una sola vez por valor distinto.
  /// En Flutter Web o entornos sin canal nativo no invoca APIs móviles.
  static void aplicarTokenNativoSiCorresponde(String tokenPublico) {
    if (kIsWeb || tokenPublico.isEmpty || _ultimoTokenAplicado == tokenPublico) {
      return;
    }
    try {
      MapboxOptions.setAccessToken(tokenPublico);
      _ultimoTokenAplicado = tokenPublico;
    } catch (_) {
      // Entorno sin plataforma nativa Mapbox (por ejemplo pruebas de widgets).
    }
  }
}

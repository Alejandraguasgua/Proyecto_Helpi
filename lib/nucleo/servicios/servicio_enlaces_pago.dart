import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'limpiador_url_stub.dart'
    if (dart.library.js_interop) 'limpiador_url_web.dart';

/// Resultado recibido al volver desde Stripe Checkout (vía Deep Link Android o
/// retorno en la misma pestaña de Flutter Web).
/// Nunca acredita saldo por sí mismo: solo abre Mi saldo y dispara una consulta
/// real al backend.
class ResultadoRetornoPago {
  const ResultadoRetornoPago({
    required this.estado,
    this.recargaId,
  });

  final String estado;
  final String? recargaId;

  String get clave => '$estado:${recargaId ?? ''}';
}

/// Centraliza la captura de enlaces profundos (`helpi://billetera/resultado`)
/// en Android y de parámetros de retorno (`?recarga=...`) en Flutter Web.
class ServicioEnlacesPago {
  ServicioEnlacesPago._();

  static const MethodChannel _canal = MethodChannel('com.proyecto.helpi/enlaces');

  static final StreamController<ResultadoRetornoPago> _controlador =
      StreamController<ResultadoRetornoPago>.broadcast();

  static bool _iniciado = false;
  static ResultadoRetornoPago? _pendiente;

  static Stream<ResultadoRetornoPago> get eventos => _controlador.stream;

  /// Consume el resultado pendiente si llegó antes de que PantallaInicio se montara.
  static ResultadoRetornoPago? consumirPendiente() {
    final actual = _pendiente;
    _pendiente = null;
    return actual;
  }

  /// Parsea una URI de retorno de Android (`helpi://billetera/resultado?...`)
  /// o de Web (`http://localhost:5000/?recarga=...&recargaId=...`).
  static ResultadoRetornoPago? parsearUri(Uri uri) {
    if (uri.scheme == 'helpi' &&
        uri.host == 'billetera' &&
        uri.path.startsWith('/resultado')) {
      final estado = (uri.queryParameters['estado'] ?? '').trim().toLowerCase();
      if (estado.isEmpty) return null;
      final recargaId = uri.queryParameters['recargaId']?.trim();
      return ResultadoRetornoPago(
        estado: estado,
        recargaId: (recargaId != null && recargaId.isNotEmpty) ? recargaId : null,
      );
    }

    final recarga = (uri.queryParameters['recarga'] ?? '').trim().toLowerCase();
    if (recarga.isNotEmpty) {
      final recargaId = uri.queryParameters['recargaId']?.trim();
      return ResultadoRetornoPago(
        estado: recarga,
        recargaId: (recargaId != null && recargaId.isNotEmpty) ? recargaId : null,
      );
    }

    return null;
  }

  /// Inicializa la escucha de enlaces una sola vez al arrancar la app.
  static Future<void> iniciar() async {
    if (_iniciado) return;
    _iniciado = true;

    if (kIsWeb) {
      final resultado = parsearUri(Uri.base);
      if (resultado != null) {
        limpiarParametrosRetornoUrl();
        _publicar(resultado);
      }
      return;
    }

    if (defaultTargetPlatform != TargetPlatform.android) return;

    _canal.setMethodCallHandler((llamada) async {
      if (llamada.method == 'enlaceRecibido') {
        final crudo = llamada.arguments?.toString().trim();
        if (crudo != null && crudo.isNotEmpty) {
          final uri = Uri.tryParse(crudo);
          if (uri != null) {
            final resultado = parsearUri(uri);
            if (resultado != null) {
              _publicar(resultado);
            }
          }
        }
      }
    });

    try {
      final inicial = await _canal.invokeMethod<String>('obtenerEnlaceInicial');
      if (inicial != null && inicial.trim().isNotEmpty) {
        final uri = Uri.tryParse(inicial.trim());
        if (uri != null) {
          final resultado = parsearUri(uri);
          if (resultado != null) {
            _publicar(resultado);
          }
        }
      }
    } catch (_) {
      // En pruebas o entornos sin Activity Android no falla.
    }
  }

  static void _publicar(ResultadoRetornoPago resultado) {
    _pendiente = resultado;
    if (!_controlador.isClosed) {
      _controlador.add(resultado);
    }
  }

  @visibleForTesting
  static void emitirParaPruebas(ResultadoRetornoPago resultado) {
    _publicar(resultado);
  }

  @visibleForTesting
  static void reiniciarParaPruebas() {
    _pendiente = null;
    _iniciado = false;
  }
}

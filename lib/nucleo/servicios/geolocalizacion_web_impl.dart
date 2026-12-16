import 'dart:async';
import 'dart:js_interop';

enum EstadoErrorGpsWeb {
  noSoportado,
  contextoNoSeguro,
  permisoDenegado,
  ubicacionNoDisponible,
  tiempoAgotado,
  desconocido,
}

class ResultadoGpsWeb {
  const ResultadoGpsWeb({
    this.latitud,
    this.longitud,
    this.precisionMetros,
    this.antiguedadMs,
    this.error,
    this.mensajeError,
  });

  final double? latitud;
  final double? longitud;
  final double? precisionMetros;
  final int? antiguedadMs;
  final EstadoErrorGpsWeb? error;
  final String? mensajeError;

  bool get exitoso => latitud != null && longitud != null && error == null;
}

@JS('helpiObtenerGps')
external void _helpiObtenerGps(
  int timeoutMs,
  JSFunction onOk,
  JSFunction onErr,
);

EstadoErrorGpsWeb _mapearCodigo(String codigo) {
  switch (codigo) {
    case 'contexto_no_seguro':
      return EstadoErrorGpsWeb.contextoNoSeguro;
    case 'no_soportado':
      return EstadoErrorGpsWeb.noSoportado;
    case 'permiso_denegado':
      return EstadoErrorGpsWeb.permisoDenegado;
    case 'no_disponible':
      return EstadoErrorGpsWeb.ubicacionNoDisponible;
    case 'tiempo_agotado':
      return EstadoErrorGpsWeb.tiempoAgotado;
    default:
      return EstadoErrorGpsWeb.desconocido;
  }
}

Future<ResultadoGpsWeb> obtenerUbicacionWeb({
  Duration timeout = const Duration(seconds: 20),
}) {
  final completer = Completer<ResultadoGpsWeb>();

  final onOk = (JSNumber lat, JSNumber lng, JSNumber accuracy, JSNumber edadMs) {
    if (!completer.isCompleted) {
      completer.complete(
        ResultadoGpsWeb(
          latitud: lat.toDartDouble,
          longitud: lng.toDartDouble,
          precisionMetros: accuracy.toDartDouble,
          antiguedadMs: edadMs.toDartInt,
        ),
      );
    }
  }.toJS;

  final onErr = (JSString codigo, JSString mensaje) {
    if (!completer.isCompleted) {
      completer.complete(
        ResultadoGpsWeb(
          error: _mapearCodigo(codigo.toDart),
          mensajeError: mensaje.toDart,
        ),
      );
    }
  }.toJS;

  try {
    _helpiObtenerGps(timeout.inMilliseconds, onOk, onErr);
  } catch (_) {
    if (!completer.isCompleted) {
      completer.complete(
        const ResultadoGpsWeb(
          error: EstadoErrorGpsWeb.noSoportado,
          mensajeError: 'No se pudo iniciar la geolocalización del navegador.',
        ),
      );
    }
  }

  return completer.future.timeout(
    timeout + const Duration(seconds: 5),
    onTimeout: () => const ResultadoGpsWeb(
      error: EstadoErrorGpsWeb.tiempoAgotado,
      mensajeError: 'La solicitud de ubicación tardó demasiado.',
    ),
  );
}

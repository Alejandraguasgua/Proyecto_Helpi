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

Future<ResultadoGpsWeb> obtenerUbicacionWeb({
  Duration timeout = const Duration(seconds: 20),
}) async {
  return const ResultadoGpsWeb(
    error: EstadoErrorGpsWeb.noSoportado,
    mensajeError: 'La geolocalización web solo está disponible en el navegador.',
  );
}

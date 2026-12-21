import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'coordenadas.dart';
import 'geolocalizacion_web.dart';

enum EstadoResultadoGps {
  ok,
  servicioDesactivado,
  permisoDenegado,
  permisoDenegadoPermanente,
  tiempoAgotado,
  noDisponible,
}

class ResultadoGpsHelpi {
  const ResultadoGpsHelpi({
    required this.estado,
    this.latitud,
    this.longitud,
    this.precisionMetros,
    this.antiguedadMs,
    this.esAproximada = false,
    this.mensaje,
  });

  final EstadoResultadoGps estado;
  final double? latitud;
  final double? longitud;
  final double? precisionMetros;
  final int? antiguedadMs;
  final bool esAproximada;
  final String? mensaje;

  bool get exitoso =>
      estado == EstadoResultadoGps.ok && leerPunto(latitud, longitud) != null;

  bool get puedeAbrirAjustesUbicacion =>
      !kIsWeb && estado == EstadoResultadoGps.servicioDesactivado;

  bool get puedeAbrirAjustesApp =>
      !kIsWeb && estado == EstadoResultadoGps.permisoDenegadoPermanente;
}

/// Servicio unificado de geolocalización para Helpi:
/// - Android/iOS: `geolocator` independiente de la cámara de Mapbox.
/// - Flutter Web: `navigator.geolocation` de alta precisión con refinamiento limitado.
class ServicioGps {
  const ServicioGps();

  static const double umbralPrecisionAproximadaMetros = 150.0;
  static const Duration tiempoMaximoGps = Duration(seconds: 20);

  Future<ResultadoGpsHelpi> obtenerUbicacionActual() async {
    if (kIsWeb) {
      return _obtenerEnWeb();
    }
    return _obtenerConGeolocator();
  }

  Future<ResultadoGpsHelpi> _obtenerEnWeb() async {
    final res = await obtenerUbicacionWeb(timeout: tiempoMaximoGps);
    if (!res.exitoso) {
      final estado = switch (res.error) {
        EstadoErrorGpsWeb.permisoDenegado => EstadoResultadoGps.permisoDenegado,
        EstadoErrorGpsWeb.tiempoAgotado => EstadoResultadoGps.tiempoAgotado,
        _ => EstadoResultadoGps.noDisponible,
      };
      return ResultadoGpsHelpi(
        estado: estado,
        mensaje: res.mensajeError ?? 'No pudimos obtener tu ubicación.',
      );
    }

    final precision = res.precisionMetros;
    final aproximada =
        precision != null && precision > umbralPrecisionAproximadaMetros;

    return ResultadoGpsHelpi(
      estado: EstadoResultadoGps.ok,
      latitud: res.latitud,
      longitud: res.longitud,
      precisionMetros: precision,
      antiguedadMs: res.antiguedadMs,
      esAproximada: aproximada,
      mensaje: aproximada
          ? 'Ubicación aproximada. Ajusta el punto en el mapa.'
          : null,
    );
  }

  Future<ResultadoGpsHelpi> _obtenerConGeolocator() async {
    try {
      final activo = await Geolocator.isLocationServiceEnabled();
      if (!activo) {
        return const ResultadoGpsHelpi(
          estado: EstadoResultadoGps.servicioDesactivado,
          mensaje: 'Activa tu ubicación para continuar.',
        );
      }

      var permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied) {
        permiso = await Geolocator.requestPermission();
      }

      if (permiso == LocationPermission.denied) {
        return const ResultadoGpsHelpi(
          estado: EstadoResultadoGps.permisoDenegado,
          mensaje: 'Permite el acceso a tu ubicación.',
        );
      }

      if (permiso == LocationPermission.deniedForever) {
        return const ResultadoGpsHelpi(
          estado: EstadoResultadoGps.permisoDenegadoPermanente,
          mensaje: 'Permite el acceso a tu ubicación desde Ajustes.',
        );
      }

      Position? posicion;
      try {
        posicion = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: tiempoMaximoGps,
          ),
        );
      } on TimeoutException {
        // Reintento controlado con última posición reciente si existe (<= 5 min).
        final ultima = await Geolocator.getLastKnownPosition();
        if (ultima != null) {
          final antiguedad = DateTime.now().difference(ultima.timestamp);
          if (antiguedad <= const Duration(minutes: 5)) {
            return ResultadoGpsHelpi(
              estado: EstadoResultadoGps.ok,
              latitud: ultima.latitude,
              longitud: ultima.longitude,
              precisionMetros: ultima.accuracy,
              antiguedadMs: antiguedad.inMilliseconds,
              esAproximada: true,
              mensaje: 'Ubicación aproximada. Ajusta el punto en el mapa.',
            );
          }
        }
        return const ResultadoGpsHelpi(
          estado: EstadoResultadoGps.tiempoAgotado,
          mensaje: 'No pudimos obtener tu ubicación a tiempo. Ajusta el punto.',
        );
      }

      final aproximada = posicion.accuracy > umbralPrecisionAproximadaMetros;
      final antiguedad = DateTime.now().difference(posicion.timestamp);
      return ResultadoGpsHelpi(
        estado: EstadoResultadoGps.ok,
        latitud: posicion.latitude,
        longitud: posicion.longitude,
        precisionMetros: posicion.accuracy,
        antiguedadMs: antiguedad.inMilliseconds.clamp(0, 86400000),
        esAproximada: aproximada,
        mensaje: aproximada
            ? 'Ubicación aproximada. Ajusta el punto en el mapa.'
            : null,
      );
    } catch (_) {
      return const ResultadoGpsHelpi(
        estado: EstadoResultadoGps.noDisponible,
        mensaje: 'No pudimos obtener tu ubicación. Ajusta el punto en el mapa.',
      );
    }
  }

  Future<bool> abrirAjustesUbicacion() async {
    if (kIsWeb) return false;
    try {
      return await Geolocator.openLocationSettings();
    } catch (_) {
      return false;
    }
  }

  Future<bool> abrirAjustesApp() async {
    if (kIsWeb) return false;
    try {
      return await Geolocator.openAppSettings();
    } catch (_) {
      return false;
    }
  }
}

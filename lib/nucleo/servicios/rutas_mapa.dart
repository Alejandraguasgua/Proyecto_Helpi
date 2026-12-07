import 'package:flutter/material.dart';

import '../../funcionalidades/solicitudes/presentacion/pantalla_ruta.dart';

/// Tiempo estimado de llegada y ruta dentro de la app.
///
/// El tiempo es una estimación para ciudad: la distancia en línea recta se
/// multiplica por 1,35 (las calles no son rectas) y se divide para una
/// velocidad promedio de 25 km/h. La ruta exacta la calcula el servidor (OSRM).
class RutasMapa {
  RutasMapa._();

  static const _factorCalles = 1.35;
  static const _velocidadCiudadKmh = 25.0;

  static int minutosEstimados(double km) {
    final minutos = (km * _factorCalles / _velocidadCiudadKmh * 60).round();
    return minutos < 2 ? 2 : minutos;
  }

  static String textoTiempo(double km) {
    final minutos = minutosEstimados(km);
    if (minutos < 60) return '≈ $minutos min en auto';

    final horas = minutos ~/ 60;
    final resto = minutos % 60;
    return resto == 0 ? '≈ $horas h en auto' : '≈ $horas h $resto min en auto';
  }

  /// Lee {latitud, longitud} del campo `ubicacion` de una solicitud.
  static ({double latitud, double longitud})? coordenadas(Object? ubicacion) {
    if (ubicacion is! Map) return null;

    final latitud = ubicacion['latitud'];
    final longitud = ubicacion['longitud'];
    if (latitud is! num || longitud is! num) return null;

    return (latitud: latitud.toDouble(), longitud: longitud.toDouble());
  }

  /// Abre la ruta DENTRO de la app (mapa con el camino por calles).
  /// Si no se da el origen, se usa la zona de búsqueda guardada en Inicio.
  static Future<void> abrirComoLlegar(
    BuildContext context, {
    required double latitud,
    required double longitud,
    String titulo = 'Cómo llegar',
    double? origenLatitud,
    double? origenLongitud,
  }) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PantallaRuta(
          destinoLatitud: latitud,
          destinoLongitud: longitud,
          titulo: titulo,
          origenLatitud: origenLatitud,
          origenLongitud: origenLongitud,
        ),
      ),
    );
  }
}

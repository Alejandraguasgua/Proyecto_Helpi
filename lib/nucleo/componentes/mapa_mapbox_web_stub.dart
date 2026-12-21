import 'package:flutter/material.dart';

/// Marcador ligero para el mapa Mapbox GL JS en Flutter Web.
class MarcadorMapaWeb {
  const MarcadorMapaWeb({
    required this.id,
    required this.lat,
    required this.lng,
    required this.precio,
  });

  final String id;
  final double lat;
  final double lng;
  final String precio;

  Map<String, dynamic> toJson() => {
    'id': id,
    'lat': lat,
    'lng': lng,
    'precio': precio,
  };
}

/// Controlador imperativo del mapa Mapbox GL JS en Web (stub para móvil/VM).
class ControladorMapaMapboxWeb {
  void moverA(
    double latitud,
    double longitud, {
    double? zoom,
    String origen = 'programatico',
  }) {}

  Map<String, dynamic>? inspeccionarCamara() => null;

  bool mostrarRuta(
    List<double> destino,
    List<double>? origen,
    List<List<double>> camino,
  ) => false;

  void ajustarZoom(double delta) {}

  void actualizarCirculo(double latitud, double longitud, double radioKm) {}

  void actualizarUsuario(double latitud, double longitud) {}

  void actualizarMarcadores(
    List<MarcadorMapaWeb> marcadores, {
    String? seleccionadoId,
  }) {}
}

/// Widget stub en plataformas no-web (Android/iOS/VM).
class MapaMapboxWeb extends StatelessWidget {
  const MapaMapboxWeb({
    super.key,
    required this.tokenPublico,
    required this.styleUri,
    required this.fallbackStyleUri,
    required this.latitudInicial,
    required this.longitudInicial,
    this.zoomInicial = 14.5,
    this.controlador,
    this.alCargarEstilo,
    this.alUsarRespaldoEstilo,
    this.alErrorFatal,
    this.alDetenerCamara,
    this.alTocarMapa,
    this.alTocarMarcador,
  });

  final String tokenPublico;
  final String styleUri;
  final String fallbackStyleUri;
  final double latitudInicial;
  final double longitudInicial;
  final double zoomInicial;
  final ControladorMapaMapboxWeb? controlador;
  final ValueChanged<bool>? alCargarEstilo;
  final ValueChanged<String>? alUsarRespaldoEstilo;
  final ValueChanged<String>? alErrorFatal;
  final void Function(double lat, double lng, double zoom, bool esManual)?
  alDetenerCamara;
  final void Function(double lat, double lng)? alTocarMapa;
  final ValueChanged<String>? alTocarMarcador;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

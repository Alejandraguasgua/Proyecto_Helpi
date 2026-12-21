import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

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

@JS('helpiCrearContenedorMapaWeb')
external JSObject _helpiCrearContenedorMapaWeb(
  String id,
  String token,
  String styleUri,
  String fallbackStyleUri,
  double lat,
  double lng,
  double zoom,
  JSFunction onStyleLoaded,
  JSFunction onStyleFallback,
  JSFunction onErrorFatal,
  JSFunction onMoveEnd,
  JSFunction onTap,
  JSFunction onMarkerTap,
);

@JS('helpiMoverMapaWeb')
external void _helpiMoverMapaWeb(
  String id,
  double lat,
  double lng,
  double? zoom,
  String origen,
);

@JS('helpiInspeccionarMapaWeb')
external JSString? _helpiInspeccionarMapaWeb(String id);

@JS('helpiAjustarZoomWeb')
external void _helpiAjustarZoomWeb(String id, double delta);

@JS('helpiActualizarCirculoWeb')
external void _helpiActualizarCirculoWeb(
  String id,
  double lat,
  double lng,
  double radioKm,
);

@JS('helpiActualizarUsuarioWeb')
external void _helpiActualizarUsuarioWeb(String id, double lat, double lng);

@JS('helpiActualizarMarcadoresWeb')
external void _helpiActualizarMarcadoresWeb(
  String id,
  String jsonLista,
  String? seleccionadoId,
);

@JS('helpiRutaWeb')
external JSBoolean _helpiRutaWeb(String id, String datos);

@JS('helpiDestruirMapaWeb')
external void _helpiDestruirMapaWeb(String id);

class ControladorMapaMapboxWeb {
  String? _idMapa;

  void _vincular(String id) {
    _idMapa = id;
  }

  void _desvincular(String id) {
    if (_idMapa == id) _idMapa = null;
  }

  void moverA(
    double latitud,
    double longitud, {
    double? zoom,
    String origen = 'programatico',
  }) {
    final id = _idMapa;
    if (id == null) return;
    try {
      _helpiMoverMapaWeb(id, latitud, longitud, zoom, origen);
    } catch (_) {}
  }

  Map<String, dynamic>? inspeccionarCamara() {
    final id = _idMapa;
    if (id == null) return null;
    try {
      final raw = _helpiInspeccionarMapaWeb(id)?.toDart;
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
    return null;
  }

  bool mostrarRuta(
    List<double> destino,
    List<double>? origen,
    List<List<double>> camino,
  ) {
    final id = _idMapa;
    if (id == null) return false;
    return _helpiRutaWeb(id, jsonEncode([destino, origen, camino])).toDart;
  }

  void ajustarZoom(double delta) {
    final id = _idMapa;
    if (id == null) return;
    try {
      _helpiAjustarZoomWeb(id, delta);
    } catch (_) {}
  }

  void actualizarCirculo(double latitud, double longitud, double radioKm) {
    final id = _idMapa;
    if (id == null) return;
    try {
      _helpiActualizarCirculoWeb(id, latitud, longitud, radioKm);
    } catch (_) {}
  }

  void actualizarUsuario(double latitud, double longitud) {
    final id = _idMapa;
    if (id == null) return;
    try {
      _helpiActualizarUsuarioWeb(id, latitud, longitud);
    } catch (_) {}
  }

  void actualizarMarcadores(
    List<MarcadorMapaWeb> marcadores, {
    String? seleccionadoId,
  }) {
    final id = _idMapa;
    if (id == null) return;
    try {
      final jsonStr = jsonEncode(marcadores.map((m) => m.toJson()).toList());
      _helpiActualizarMarcadoresWeb(id, jsonStr, seleccionadoId);
    } catch (_) {}
  }
}

/// Integración nativa de Mapbox GL JS v3 en Flutter Web mediante PlatformView.
/// Soporta completamente Mapbox Standard y estilos personalizados (`Helpi Map`).
class MapaMapboxWeb extends StatefulWidget {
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
  State<MapaMapboxWeb> createState() => _EstadoMapaMapboxWeb();
}

class _EstadoMapaMapboxWeb extends State<MapaMapboxWeb> {
  static int _contadorIds = 0;

  late final String _viewType;
  late final String _mapaId;

  @override
  void initState() {
    super.initState();
    _contadorIds += 1;
    _mapaId = 'helpi_mapbox_web_$_contadorIds';
    _viewType = 'helpi-mapbox-gl-$_contadorIds';

    widget.controlador?._vincular(_mapaId);

    final onStyleLoaded = (JSBoolean usoRespaldo) {
      if (mounted) widget.alCargarEstilo?.call(usoRespaldo.toDart);
    }.toJS;

    final onStyleFallback = (JSString msg) {
      if (mounted) widget.alUsarRespaldoEstilo?.call(msg.toDart);
    }.toJS;

    final onErrorFatal = (JSString msg) {
      if (mounted) widget.alErrorFatal?.call(msg.toDart);
    }.toJS;

    final onMoveEnd =
        (JSNumber lat, JSNumber lng, JSNumber zoom, JSBoolean esManual) {
          if (mounted) {
            widget.alDetenerCamara?.call(
              lat.toDartDouble,
              lng.toDartDouble,
              zoom.toDartDouble,
              esManual.toDart,
            );
          }
        }.toJS;

    final onTap = (JSNumber lat, JSNumber lng) {
      if (mounted) {
        widget.alTocarMapa?.call(lat.toDartDouble, lng.toDartDouble);
      }
    }.toJS;

    final onMarkerTap = (JSString id) {
      if (mounted) widget.alTocarMarcador?.call(id.toDart);
    }.toJS;

    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) {
      return _helpiCrearContenedorMapaWeb(
        _mapaId,
        widget.tokenPublico,
        widget.styleUri,
        widget.fallbackStyleUri,
        widget.latitudInicial,
        widget.longitudInicial,
        widget.zoomInicial,
        onStyleLoaded,
        onStyleFallback,
        onErrorFatal,
        onMoveEnd,
        onTap,
        onMarkerTap,
      );
    });
  }

  @override
  void dispose() {
    widget.controlador?._desvincular(_mapaId);
    try {
      _helpiDestruirMapaWeb(_mapaId);
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(viewType: _viewType);
  }
}

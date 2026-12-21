import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mb;
import 'package:url_launcher/url_launcher.dart';

import '../../../../nucleo/componentes/mapa_mapbox_web.dart';
import '../../../../nucleo/servicios/configuracion_mapbox.dart';
import '../../../../nucleo/tema/colores_app.dart';

class MapaRuta extends StatefulWidget {
  const MapaRuta({
    super.key,
    required this.destino,
    required this.origen,
    required this.camino,
    required this.encuadre,
    this.tileProvider,
  });

  final LatLng destino;
  final LatLng? origen;
  final List<LatLng> camino;
  final int encuadre;
  final TileProvider? tileProvider;

  @override
  State<MapaRuta> createState() => _EstadoMapaRuta();
}

class _EstadoMapaRuta extends State<MapaRuta> {
  final _web = ControladorMapaMapboxWeb();
  final _osm = MapController();
  final _token = ConfiguracionMapbox.leerTokenActual().token;
  mb.MapboxMap? _mapa;
  mb.PolylineAnnotationManager? _lineas;
  mb.CircleAnnotationManager? _circulos;
  Timer? _espera;
  late bool _respaldo;
  bool _listo = false;
  Size? _tamano;
  int _version = 0;
  Future<void> _cola = Future.value();

  @override
  void initState() {
    super.initState();
    _respaldo =
        _token.isEmpty ||
        widget.tileProvider != null ||
        (!kIsWeb && defaultTargetPlatform != TargetPlatform.android);
    if (!_respaldo) {
      ConfiguracionMapbox.aplicarTokenNativoSiCorresponde(_token);
      _espera = Timer(const Duration(seconds: 15), _usarRespaldo);
    }
  }

  @override
  void dispose() {
    _espera?.cancel();
    _osm.dispose();
    super.dispose();
  }

  void _usarRespaldo() {
    if (!mounted || _respaldo) return;
    _espera?.cancel();
    _version++;
    setState(() {
      _listo = false;
      _respaldo = true;
    });
  }

  void _alCargar() {
    if (!mounted) return;
    _espera?.cancel();
    _listo = true;
    _actualizar();
  }

  @override
  void didUpdateWidget(MapaRuta anterior) {
    super.didUpdateWidget(anterior);
    if (widget.origen != anterior.origen ||
        widget.camino != anterior.camino ||
        widget.encuadre != anterior.encuadre ||
        widget.destino != anterior.destino) {
      _actualizar();
    }
  }

  // La cámara se ajusta después de medir el espacio libre sobre la tarjeta.
  // Las anotaciones del SDK nativo se actualizan en serie.
  void _actualizar() {
    final version = ++_version;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _cola = _cola.then((_) async {
        if (!mounted || !_listo || version != _version) return;
        final destino = widget.destino;
        final origen = widget.origen;
        final camino = widget.camino;
        final puntos = [destino, ?origen, ...camino];
        try {
          if (_respaldo) {
            if (origen == null) {
              _osm.move(destino, 15);
            } else {
              _osm.fitCamera(
                CameraFit.coordinates(
                  coordinates: puntos,
                  padding: const EdgeInsets.fromLTRB(28, 48, 76, 44),
                  maxZoom: 16,
                ),
              );
            }
          } else if (kIsWeb) {
            List<double> par(LatLng p) => [p.longitude, p.latitude];
            if (!_web.mostrarRuta(
              par(destino),
              origen == null ? null : par(origen),
              camino.map(par).toList(),
            )) {
              _usarRespaldo();
            }
          } else {
            final mapa = _mapa;
            if (mapa == null) return;
            final lineas = _lineas ??= await mapa.annotations
                .createPolylineAnnotationManager();
            final circulos = _circulos ??= await mapa.annotations
                .createCircleAnnotationManager();
            await lineas.deleteAll();
            await circulos.deleteAll();
            if (!mounted || version != _version) return;
            if (camino.isNotEmpty) {
              await lineas.create(
                mb.PolylineAnnotationOptions(
                  geometry: mb.LineString(
                    coordinates: camino.map(_posicion).toList(),
                  ),
                  lineWidth: 6,
                  lineColor: ColoresApp.verdeAzulado.toARGB32(),
                  lineBorderWidth: 2,
                  lineBorderColor: Colors.white.toARGB32(),
                ),
              );
            }
            await circulos.createMulti([
              if (origen != null) _circulo(origen, ColoresApp.azulMarino, 8),
              _circulo(destino, ColoresApp.turquesaPrincipal, 12),
              _circulo(destino, Colors.white, 3, borde: 0),
            ]);
            if (!mounted || version != _version) return;
            final camara = origen == null
                ? mb.CameraOptions(center: _punto(destino), zoom: 15)
                : await mapa.cameraForCoordinatesPadding(
                    puntos.map(_punto).toList(),
                    mb.CameraOptions(bearing: 0, pitch: 0),
                    mb.MbxEdgeInsets(top: 48, left: 28, bottom: 44, right: 76),
                    16,
                    null,
                  );
            if (mounted && version == _version) await mapa.setCamera(camara);
          }
        } catch (_) {
          if (mounted && version == _version) _usarRespaldo();
        }
      });
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  mb.Position _posicion(LatLng p) => mb.Position(p.longitude, p.latitude);
  mb.Point _punto(LatLng p) => mb.Point(coordinates: _posicion(p));
  mb.CircleAnnotationOptions _circulo(
    LatLng p,
    Color color,
    double radio, {
    double borde = 3,
  }) => mb.CircleAnnotationOptions(
    geometry: _punto(p),
    circleColor: color.toARGB32(),
    circleRadius: radio,
    circleStrokeColor: Colors.white.toARGB32(),
    circleStrokeWidth: borde,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, limites) {
      if (_tamano != limites.biggest) {
        _tamano = limites.biggest;
        _actualizar();
      }
      if (_respaldo) return _mapaOsm();
      if (kIsWeb) {
        return MapaMapboxWeb(
          tokenPublico: _token,
          styleUri: ConfiguracionMapbox.estiloHelpi,
          fallbackStyleUri: ConfiguracionMapbox.estiloRespaldo,
          latitudInicial: widget.destino.latitude,
          longitudInicial: widget.destino.longitude,
          controlador: _web,
          alCargarEstilo: (_) => _alCargar(),
          alErrorFatal: (_) => _usarRespaldo(),
        );
      }
      return mb.MapWidget(
        styleUri: ConfiguracionMapbox.estiloHelpi,
        viewport: mb.CameraViewportState(
          center: _punto(widget.destino),
          zoom: 15,
        ),
        onMapCreated: (mapa) {
          _mapa = mapa;
          if (_listo) _actualizar();
        },
        onStyleLoadedListener: (_) => _alCargar(),
        onMapLoadErrorListener: (e) {
          if (e.type == mb.MapLoadErrorType.STYLE) _usarRespaldo();
        },
      );
    },
  );

  Widget _mapaOsm() => FlutterMap(
    mapController: _osm,
    options: MapOptions(
      initialCenter: widget.destino,
      initialZoom: 15,
      onMapReady: _alCargar,
    ),
    children: [
      TileLayer(
        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
        tileProvider: widget.tileProvider,
        userAgentPackageName: 'com.example.aplicacion_helpi',
      ),
      if (widget.camino.isNotEmpty)
        PolylineLayer(
          polylines: [
            Polyline(
              points: widget.camino,
              strokeWidth: 6,
              color: ColoresApp.verdeAzulado,
              borderStrokeWidth: 2,
              borderColor: Colors.white,
            ),
          ],
        ),
      MarkerLayer(
        markers: [
          if (widget.origen case final origen?)
            Marker(
              point: origen,
              child: const Icon(
                Icons.circle,
                color: ColoresApp.azulMarino,
                size: 22,
                shadows: [Shadow(color: Colors.white, blurRadius: 5)],
              ),
            ),
          Marker(
            point: widget.destino,
            width: 42,
            height: 42,
            alignment: Alignment.topCenter,
            child: const Icon(
              Icons.location_on,
              size: 42,
              color: ColoresApp.turquesaPrincipal,
              shadows: [Shadow(color: Colors.white, blurRadius: 5)],
            ),
          ),
        ],
      ),
      Align(
        alignment: Alignment.bottomLeft,
        child: Material(
          color: Colors.white,
          child: InkWell(
            onTap: () =>
                launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Text(
                '© OpenStreetMap contributors',
                style: TextStyle(fontSize: 11),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

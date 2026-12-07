import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../nucleo/servicios/cliente_api.dart';
import '../../../nucleo/tema/colores_app.dart';

/// Ruta por calles dibujada dentro de la app (sin abrir Google Maps).
///
/// - Mapa: OpenStreetMap con flutter_map (funciona en web y en el celular, sin clave).
/// - Camino: lo calcula el servidor de Helpi (GET /ruta, con OSRM).
/// - Origen: el que se pase o, si no, la zona de búsqueda guardada en Inicio.
class PantallaRuta extends StatefulWidget {
  const PantallaRuta({
    super.key,
    required this.destinoLatitud,
    required this.destinoLongitud,
    this.titulo = 'Cómo llegar',
    this.origenLatitud,
    this.origenLongitud,
  });

  final double destinoLatitud;
  final double destinoLongitud;
  final String titulo;
  final double? origenLatitud;
  final double? origenLongitud;

  @override
  State<PantallaRuta> createState() => _EstadoPantallaRuta();
}

class _EstadoPantallaRuta extends State<PantallaRuta> {
  final _api = ClienteApi();
  final _controlMapa = MapController();

  LatLng get _destino => LatLng(widget.destinoLatitud, widget.destinoLongitud);

  LatLng? _origen;
  List<LatLng> _camino = const [];
  int? _metros;
  int? _segundos;
  String _fuente = '';
  bool _cargando = true;
  String? _aviso;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<LatLng?> _origenGuardado() async {
    if (widget.origenLatitud != null && widget.origenLongitud != null) {
      return LatLng(widget.origenLatitud!, widget.origenLongitud!);
    }

    try {
      final texto = await SharedPreferencesAsync().getString(
        'helpi_ubicacion_exploracion_demo',
      );
      if (texto == null) return null;

      final ubicacion = jsonDecode(texto);
      if (ubicacion is! Map) return null;

      final latitud = double.tryParse('${ubicacion['latitud'] ?? ''}');
      final longitud = double.tryParse('${ubicacion['longitud'] ?? ''}');
      if (latitud == null || longitud == null) return null;

      return LatLng(latitud, longitud);
    } catch (_) {
      return null;
    }
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _aviso = null;
    });

    final origen = await _origenGuardado();

    if (origen == null) {
      if (!mounted) return;
      setState(() {
        _origen = null;
        _camino = const [];
        _cargando = false;
        _aviso =
            'Para ver el camino, elige primero tu zona en Inicio '
            '("Elegir zona"). Mientras tanto te mostramos el destino.';
      });
      return;
    }

    try {
      final respuesta = await _api.enviar(
        'GET',
        '/ruta',
        consulta: {
          'origenLat': '${origen.latitude}',
          'origenLng': '${origen.longitude}',
          'destinoLat': '${widget.destinoLatitud}',
          'destinoLng': '${widget.destinoLongitud}',
        },
      );

      final datos = respuesta['datos'];
      final puntos = <LatLng>[];
      if (datos is Map && datos['puntos'] is List) {
        for (final p in datos['puntos'] as List) {
          if (p is List && p.length >= 2 && p[0] is num && p[1] is num) {
            puntos.add(LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()));
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _origen = origen;
        _camino = puntos.length >= 2 ? puntos : [origen, _destino];
        _metros = datos is Map ? (datos['distanciaMetros'] as num?)?.toInt() : null;
        _segundos = datos is Map ? (datos['duracionSegundos'] as num?)?.toInt() : null;
        _fuente = datos is Map ? '${datos['fuente'] ?? ''}' : '';
        _cargando = false;
        if (_fuente == 'linea_recta') {
          _aviso =
              'No se pudo calcular el camino por calles; se muestra una '
              'línea recta con un tiempo aproximado.';
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _origen = origen;
        _camino = [origen, _destino];
        _cargando = false;
        _aviso = 'No se pudo calcular la ruta: $error';
      });
    }

    _encuadrar();
  }

  void _encuadrar() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        final puntos = [..._camino, _destino, if (_origen != null) _origen!];
        if (puntos.length < 2) {
          _controlMapa.move(_destino, 15);
          return;
        }
        _controlMapa.fitCamera(
          CameraFit.coordinates(
            coordinates: puntos,
            padding: const EdgeInsets.fromLTRB(48, 48, 48, 180),
            maxZoom: 17,
          ),
        );
      } catch (_) {
        // El mapa todavía no está listo; se queda centrado en el destino.
      }
    });
  }

  String _textoDistancia() {
    final metros = _metros;
    if (metros == null) return '—';
    if (metros < 1000) return '$metros m';
    return '${(metros / 1000).toStringAsFixed(1)} km';
  }

  String _textoTiempo() {
    final segundos = _segundos;
    if (segundos == null) return '—';
    final minutos = (segundos / 60).ceil();
    if (minutos < 60) return '$minutos min';
    final horas = minutos ~/ 60;
    final resto = minutos % 60;
    return resto == 0 ? '$horas h' : '$horas h $resto min';
  }

  Widget _pin(IconData icono, Color color) {
    return Icon(
      icono,
      color: color,
      size: 40,
      shadows: const [Shadow(color: Color(0x55000000), blurRadius: 6)],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.titulo, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Centrar ruta',
            onPressed: _cargando ? null : _encuadrar,
            icon: const Icon(Icons.center_focus_strong_outlined),
          ),
          IconButton(
            tooltip: 'Volver a calcular',
            onPressed: _cargando ? null : _cargar,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _controlMapa,
            options: MapOptions(
              initialCenter: _destino,
              initialZoom: 15,
              onMapReady: _encuadrar,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.helpi.aplicacion_helpi',
              ),
              if (_camino.length >= 2)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _camino,
                      strokeWidth: 6,
                      // Gris si es solo una línea recta aproximada.
                      color: _fuente == 'linea_recta'
                          ? ColoresApp.grisOscuro
                          : ColoresApp.verdeAzulado,
                      borderStrokeWidth: 2,
                      borderColor: Colors.white,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  if (_origen != null)
                    Marker(
                      point: _origen!,
                      width: 44,
                      height: 44,
                      child: _pin(Icons.my_location, ColoresApp.azulMarino),
                    ),
                  Marker(
                    point: _destino,
                    width: 44,
                    height: 44,
                    alignment: Alignment.topCenter,
                    child: _pin(Icons.location_on, ColoresApp.coral),
                  ),
                ],
              ),
              const RichAttributionWidget(
                attributions: [TextSourceAttribution('OpenStreetMap')],
              ),
            ],
          ),

          if (_cargando) const LinearProgressIndicator(),

          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: Card(
              elevation: 6,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_origen != null)
                      Row(
                        children: [
                          const Icon(
                            Icons.directions_car_outlined,
                            color: ColoresApp.verdeAzulado,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _cargando ? 'Calculando…' : _textoTiempo(),
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: ColoresApp.azulMarino,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            _cargando ? '' : '· ${_textoDistancia()}',
                            style: const TextStyle(
                              fontSize: 15,
                              color: ColoresApp.grisOscuro,
                            ),
                          ),
                        ],
                      ),
                    if (_aviso != null) ...[
                      if (_origen != null) const SizedBox(height: 8),
                      Text(
                        _aviso!,
                        style: const TextStyle(
                          fontSize: 13,
                          color: ColoresApp.grisOscuro,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    const Text(
                      'Punto azul: tu zona · Punto rojo: lugar del servicio',
                      style: TextStyle(fontSize: 12, color: ColoresApp.grisOscuro),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

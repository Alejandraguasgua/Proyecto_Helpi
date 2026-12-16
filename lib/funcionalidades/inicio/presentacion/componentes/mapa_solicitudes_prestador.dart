import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../nucleo/componentes/mapa_mapbox_web.dart';
import '../../../../nucleo/servicios/configuracion_mapbox.dart';
import '../../../../nucleo/tema/colores_app.dart';

/// Mapa interactivo de solicitudes disponibles del prestador basado en
/// `flutter_map` (OpenStreetMap), compatible con Android y Web sin requerir
/// clave nativa de Google Maps.
class MapaSolicitudesPrestador extends StatefulWidget {
  const MapaSolicitudesPrestador({
    super.key,
    required this.solicitudes,
    required this.radioKm,
    required this.alVerDetalle,
    required this.alVolverALista,
    required this.alSeleccionarUbicacion,
    this.latitud,
    this.longitud,
    this.bloqueada = false,
    this.tileProvider,
    this.forzarErrorMapa = false,
  });

  final List<Map<String, dynamic>> solicitudes;
  final int radioKm;
  final double? latitud;
  final double? longitud;
  final bool bloqueada;
  final ValueChanged<Map<String, dynamic>> alVerDetalle;
  final VoidCallback alVolverALista;
  final VoidCallback alSeleccionarUbicacion;

  /// Permite inyectar un `TileProvider` en pruebas sin peticiones de red reales.
  final TileProvider? tileProvider;

  /// Permite simular un fallo de carga del mapa en pruebas automatizadas.
  final bool forzarErrorMapa;

  static bool coordenadasValidas(double? latitud, double? longitud) {
    return latitud != null &&
        longitud != null &&
        latitud.isFinite &&
        longitud.isFinite &&
        latitud >= -90 &&
        latitud <= 90 &&
        longitud >= -180 &&
        longitud <= 180;
  }

  static LatLng? extraerPunto(Map<String, dynamic> solicitud) {
    final ubicacion = solicitud['ubicacion'];
    if (ubicacion is! Map) return null;

    final latRaw = ubicacion['latitud'];
    final lngRaw = ubicacion['longitud'];

    final lat = latRaw is num ? latRaw.toDouble() : double.tryParse('$latRaw');
    final lng = lngRaw is num ? lngRaw.toDouble() : double.tryParse('$lngRaw');

    if (!coordenadasValidas(lat, lng)) return null;
    return LatLng(lat!, lng!);
  }

  static String formatearPrecio(dynamic montoCentavos) {
    final centavos = (montoCentavos as num?) ?? 0;
    final texto = (centavos / 100).toStringAsFixed(2).replaceAll('.', ',');
    return '\$$texto';
  }

  @override
  State<MapaSolicitudesPrestador> createState() =>
      _EstadoMapaSolicitudesPrestador();
}

class _EstadoMapaSolicitudesPrestador extends State<MapaSolicitudesPrestador> {
  final MapController _controlMapa = MapController();
  final ControladorMapaMapboxWeb _controlMapaGlWeb = ControladorMapaMapboxWeb();

  String? _idSeleccionado;
  bool _mapaListo = false;
  bool _errorCarga = false;
  bool _usarRespaldoOsmWeb = false;
  int _erroresTesela = 0;
  int _intento = 0;

  bool get _usarMapboxGlWeb {
    if (!kIsWeb || widget.tileProvider != null || _usarRespaldoOsmWeb) {
      return false;
    }
    return ConfiguracionMapbox.leerTokenActual().estado ==
        EstadoTokenMapbox.valido;
  }

  bool get _tienePuntoUsuario =>
      MapaSolicitudesPrestador.coordenadasValidas(
        widget.latitud,
        widget.longitud,
      );

  double _zoomParaRadio(int radioKm) {
    if (radioKm <= 2) return 13.6;
    if (radioKm <= 5) return 12.5;
    if (radioKm <= 10) return 11.5;
    if (radioKm <= 25) return 10.2;
    if (radioKm <= 50) return 9.2;
    return 8.2;
  }

  LatLng? _centroActual(List<_MarcadorSolicitud> marcadores) {
    if (_tienePuntoUsuario) {
      return LatLng(widget.latitud!, widget.longitud!);
    }
    if (marcadores.isNotEmpty) {
      return marcadores.first.punto;
    }
    return null;
  }

  List<_MarcadorSolicitud> _obtenerMarcadores() {
    final lista = <_MarcadorSolicitud>[];
    for (final solicitud in widget.solicitudes) {
      final punto = MapaSolicitudesPrestador.extraerPunto(solicitud);
      if (punto != null) {
        lista.add(_MarcadorSolicitud(solicitud: solicitud, punto: punto));
      }
    }
    return lista;
  }

  @override
  void initState() {
    super.initState();
    _errorCarga = widget.forzarErrorMapa;
  }

  @override
  void didUpdateWidget(covariant MapaSolicitudesPrestador oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.forzarErrorMapa != widget.forzarErrorMapa) {
      _errorCarga = widget.forzarErrorMapa;
    }

    // Si la solicitud seleccionada ya no existe tras filtrar, limpiar selección.
    if (_idSeleccionado != null) {
      final siguePresente = widget.solicitudes.any(
        (s) => s['id']?.toString() == _idSeleccionado,
      );
      if (!siguePresente) {
        _idSeleccionado = null;
      }
    }

    final cambioUbicacion =
        oldWidget.latitud != widget.latitud ||
        oldWidget.longitud != widget.longitud;
    final cambioRadio = oldWidget.radioKm != widget.radioKm;

    if ((cambioUbicacion || cambioRadio) && _mapaListo && !_errorCarga) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _recentrar();
      });
    }
  }

  void _sincronizarCapasWeb(List<_MarcadorSolicitud> marcadores) {
    if (!_usarMapboxGlWeb) return;
    if (_tienePuntoUsuario) {
      _controlMapaGlWeb.actualizarCirculo(
        widget.latitud!,
        widget.longitud!,
        widget.radioKm.toDouble(),
      );
      _controlMapaGlWeb.actualizarUsuario(widget.latitud!, widget.longitud!);
    }
    _controlMapaGlWeb.actualizarMarcadores(
      marcadores
          .map(
            (m) => MarcadorMapaWeb(
              id: m.solicitud['id']?.toString() ?? '',
              lat: m.punto.latitude,
              lng: m.punto.longitude,
              precio: MapaSolicitudesPrestador.formatearPrecio(
                m.solicitud['montoCentavos'],
              ),
            ),
          )
          .toList(),
      seleccionadoId: _idSeleccionado,
    );
  }

  void _recentrar() {
    final marcadores = _obtenerMarcadores();
    final centro = _centroActual(marcadores);
    if (centro == null) return;
    final zoom = _tienePuntoUsuario ? _zoomParaRadio(widget.radioKm) : 13.0;
    if (_usarMapboxGlWeb) {
      _controlMapaGlWeb.moverA(centro.latitude, centro.longitude, zoom: zoom);
      _sincronizarCapasWeb(marcadores);
      return;
    }
    try {
      _controlMapa.move(centro, zoom);
    } catch (_) {
      // El controlador aún no está montado.
    }
  }

  void _ajustarZoom(double delta) {
    if (_usarMapboxGlWeb) {
      _controlMapaGlWeb.ajustarZoom(delta);
      return;
    }
    try {
      final camara = _controlMapa.camera;
      final nuevoZoom = (camara.zoom + delta).clamp(3.0, 18.0);
      _controlMapa.move(camara.center, nuevoZoom);
    } catch (_) {
      // Ignora si la cámara no está lista.
    }
  }

  void _reintentarMapa() {
    setState(() {
      _errorCarga = widget.forzarErrorMapa;
      _erroresTesela = 0;
      _intento += 1;
    });
  }

  @override
  void dispose() {
    _controlMapa.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final marcadores = _obtenerMarcadores();
    final centro = _centroActual(marcadores);

    if (_errorCarga) {
      return _estadoErrorMapa();
    }

    if (centro == null) {
      return Container(
        key: const Key('mapa_sin_ubicacion'),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: ColoresApp.blanco,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: ColoresApp.bordeSuave),
        ),
        child: Column(
          children: [
            const Icon(
              Icons.map_outlined,
              size: 36,
              color: ColoresApp.verdeAzulado,
            ),
            const SizedBox(height: 8),
            const Text(
              'Selecciona tu ubicación para ver las solicitudes en el mapa.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: ColoresApp.azulTitulo,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: widget.bloqueada ? null : widget.alSeleccionarUbicacion,
              icon: const Icon(Icons.location_on_outlined, size: 18),
              label: const Text('Seleccionar ubicación'),
            ),
          ],
        ),
      );
    }

    Map<String, dynamic>? solicitudSeleccionada;
    if (_idSeleccionado != null) {
      for (final item in marcadores) {
        if (item.solicitud['id']?.toString() == _idSeleccionado) {
          solicitudSeleccionada = item.solicitud;
          break;
        }
      }
    }

    if (_usarMapboxGlWeb) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _sincronizarCapasWeb(marcadores);
      });
    }

    return SizedBox(
      height: 360,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: ColoresApp.grisClaro,
            border: Border.all(color: ColoresApp.bordeSuave),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Stack(
            children: [
              if (_usarMapboxGlWeb)
                MapaMapboxWeb(
                  key: ValueKey('mapa_prestador_gl_$_intento'),
                  tokenPublico: ConfiguracionMapbox.leerTokenActual().token,
                  styleUri: ConfiguracionMapbox.estiloHelpi,
                  fallbackStyleUri: ConfiguracionMapbox.estiloRespaldo,
                  latitudInicial: centro.latitude,
                  longitudInicial: centro.longitude,
                  zoomInicial: _tienePuntoUsuario
                      ? _zoomParaRadio(widget.radioKm)
                      : 13.0,
                  controlador: _controlMapaGlWeb,
                  alCargarEstilo: (_) {
                    _mapaListo = true;
                    _sincronizarCapasWeb(marcadores);
                  },
                  alErrorFatal: (_) {
                    if (mounted) {
                      setState(() => _usarRespaldoOsmWeb = true);
                    }
                  },
                  alTocarMapa: (_, _) {
                    if (_idSeleccionado != null && mounted) {
                      setState(() => _idSeleccionado = null);
                    }
                  },
                  alTocarMarcador: (id) {
                    if (mounted) {
                      setState(() => _idSeleccionado = id);
                    }
                  },
                )
              else
                FlutterMap(
                  key: ValueKey('mapa_prestador_$_intento'),
                  mapController: _controlMapa,
                  options: MapOptions(
                    initialCenter: centro,
                    initialZoom: _tienePuntoUsuario
                        ? _zoomParaRadio(widget.radioKm)
                        : 13.0,
                    minZoom: 3,
                    maxZoom: 18,
                    onMapReady: () {
                      _mapaListo = true;
                    },
                    onTap: (_, _) {
                      if (_idSeleccionado != null) {
                        setState(() => _idSeleccionado = null);
                      }
                    },
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.proyecto.helpi',
                      tileProvider: widget.tileProvider,
                      errorTileCallback: (tile, error, stackTrace) {
                        _erroresTesela += 1;
                        if (_erroresTesela >= 6 && !_errorCarga && mounted) {
                          setState(() => _errorCarga = true);
                        }
                      },
                    ),
                  if (_tienePuntoUsuario)
                    CircleLayer(
                      circles: [
                        CircleMarker(
                          point: LatLng(widget.latitud!, widget.longitud!),
                          radius: widget.radioKm * 1000.0,
                          useRadiusInMeter: true,
                          color: ColoresApp.verdeAzulado.withValues(alpha: 0.12),
                          borderColor: ColoresApp.verdeAzulado,
                          borderStrokeWidth: 2,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      if (_tienePuntoUsuario)
                        Marker(
                          key: const Key('marcador_ubicacion_usuario'),
                          point: LatLng(widget.latitud!, widget.longitud!),
                          width: 40,
                          height: 40,
                          child: const Tooltip(
                            message: 'Tu punto de búsqueda',
                            child: _MarcadorUsuario(),
                          ),
                        ),
                      ...marcadores.map((item) {
                        final id = item.solicitud['id']?.toString() ?? '';
                        final seleccionada = id == _idSeleccionado;
                        final precio =
                            MapaSolicitudesPrestador.formatearPrecio(
                              item.solicitud['montoCentavos'],
                            );

                        return Marker(
                          key: Key('marcador_solicitud_$id'),
                          point: item.punto,
                          width: 78,
                          height: 44,
                          alignment: Alignment.topCenter,
                          child: GestureDetector(
                            onTap: () {
                              setState(() => _idSeleccionado = id);
                            },
                            child: _PinSolicitudMapa(
                              precio: precio,
                              seleccionada: seleccionada,
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                  const Align(
                    alignment: Alignment.bottomLeft,
                    child: Padding(
                      padding: EdgeInsets.all(8),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Color(0xCCFFFFFF),
                          borderRadius: BorderRadius.all(Radius.circular(8)),
                        ),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          child: Text(
                            '© OpenStreetMap',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: ColoresApp.grisOscuro,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              // Controles de zoom y recentrado
              Positioned(
                top: 10,
                right: 10,
                child: Column(
                  children: [
                    _BotonControlMapa(
                      tooltip: 'Acercar',
                      icono: Icons.add_rounded,
                      alTocar: () => _ajustarZoom(1),
                    ),
                    const SizedBox(height: 6),
                    _BotonControlMapa(
                      tooltip: 'Alejar',
                      icono: Icons.remove_rounded,
                      alTocar: () => _ajustarZoom(-1),
                    ),
                    const SizedBox(height: 6),
                    _BotonControlMapa(
                      tooltip: 'Centrar mapa',
                      icono: Icons.my_location_rounded,
                      alTocar: _recentrar,
                    ),
                  ],
                ),
              ),

              // Aviso discreto cuando no hay solicitudes con coordenadas
              if (marcadores.isEmpty)
                Positioned(
                  left: 12,
                  right: 60,
                  top: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: ColoresApp.blanco.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: ColoresApp.bordeSuave),
                    ),
                    child: const Text(
                      'No hay solicitudes ubicadas en el mapa para estos filtros.',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: ColoresApp.azulTitulo,
                      ),
                    ),
                  ),
                ),

              // Tarjeta emergente de solicitud seleccionada
              if (solicitudSeleccionada != null)
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: 10,
                  child: _TarjetaResumenMarcador(
                    solicitud: solicitudSeleccionada,
                    alVerDetalle: () =>
                        widget.alVerDetalle(solicitudSeleccionada!),
                    alCerrar: () => setState(() => _idSeleccionado = null),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _estadoErrorMapa() {
    return Container(
      key: const Key('estado_error_mapa_prestador'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ColoresApp.blanco,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFAD1C8)),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.map_outlined,
            size: 38,
            color: ColoresApp.coral,
          ),
          const SizedBox(height: 8),
          const Text(
            'No se pudo cargar el mapa.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: ColoresApp.azulTitulo,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Revisa tu conexión o continúa explorando las solicitudes en la lista.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: ColoresApp.grisDescripcion,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const Key('boton_reintentar_mapa'),
                style: FilledButton.styleFrom(
                  backgroundColor: ColoresApp.verdeAzulado,
                  foregroundColor: ColoresApp.blanco,
                  minimumSize: const Size(0, 42),
                ),
                onPressed: _reintentarMapa,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Reintentar'),
              ),
              OutlinedButton.icon(
                key: const Key('boton_volver_lista_mapa'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: ColoresApp.turquesaOscuro,
                  side: const BorderSide(color: ColoresApp.verdeAzulado),
                  minimumSize: const Size(0, 42),
                ),
                onPressed: widget.alVolverALista,
                icon: const Icon(Icons.view_list_rounded, size: 18),
                label: const Text('Volver a la lista'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MarcadorSolicitud {
  const _MarcadorSolicitud({required this.solicitud, required this.punto});

  final Map<String, dynamic> solicitud;
  final LatLng punto;
}

class _MarcadorUsuario extends StatelessWidget {
  const _MarcadorUsuario();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: ColoresApp.azulTitulo,
        shape: BoxShape.circle,
        border: Border.all(color: ColoresApp.blanco, width: 3),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33101D3A),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: const Icon(
        Icons.my_location_rounded,
        size: 18,
        color: ColoresApp.blanco,
      ),
    );
  }
}

class _PinSolicitudMapa extends StatelessWidget {
  const _PinSolicitudMapa({required this.precio, required this.seleccionada});

  final String precio;
  final bool seleccionada;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: seleccionada
                ? ColoresApp.naranjaPrecio
                : ColoresApp.verdeAzulado,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: ColoresApp.blanco, width: 1.5),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33101D3A),
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Text(
            precio,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: ColoresApp.blanco,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Icon(
          Icons.arrow_drop_down_rounded,
          size: 16,
          color: seleccionada
              ? ColoresApp.naranjaPrecio
              : ColoresApp.verdeAzulado,
        ),
      ],
    );
  }
}

class _BotonControlMapa extends StatelessWidget {
  const _BotonControlMapa({
    required this.tooltip,
    required this.icono,
    required this.alTocar,
  });

  final String tooltip;
  final IconData icono;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ColoresApp.blanco,
      shape: const CircleBorder(
        side: BorderSide(color: ColoresApp.bordeSuave),
      ),
      elevation: 2,
      shadowColor: const Color(0x22101D3A),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        tooltip: tooltip,
        constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
        padding: EdgeInsets.zero,
        onPressed: alTocar,
        icon: Icon(icono, size: 20, color: ColoresApp.azulTitulo),
      ),
    );
  }
}

class _TarjetaResumenMarcador extends StatelessWidget {
  const _TarjetaResumenMarcador({
    required this.solicitud,
    required this.alVerDetalle,
    required this.alCerrar,
  });

  final Map<String, dynamic> solicitud;
  final VoidCallback alVerDetalle;
  final VoidCallback alCerrar;

  @override
  Widget build(BuildContext context) {
    final titulo = (solicitud['titulo'] ?? '').toString().trim();
    final categoria = (solicitud['categoria'] ?? '').toString().trim();
    final precio = MapaSolicitudesPrestador.formatearPrecio(
      solicitud['montoCentavos'],
    );

    return Container(
      key: const Key('tarjeta_resumen_marcador_mapa'),
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: BoxDecoration(
        color: ColoresApp.blanco,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ColoresApp.bordeSuave),
        boxShadow: const [
          BoxShadow(
            color: Color(0x24101D3A),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (categoria.isNotEmpty)
                  Text(
                    categoria,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: ColoresApp.negroDestacado,
                    ),
                  ),
                Text(
                  titulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: ColoresApp.azulTitulo,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  precio,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: ColoresApp.naranjaPrecio,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: ColoresApp.verdeAzulado,
              foregroundColor: ColoresApp.blanco,
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              textStyle: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            onPressed: alVerDetalle,
            child: const Text('Ver detalles'),
          ),
          IconButton(
            tooltip: 'Cerrar vista previa',
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: EdgeInsets.zero,
            onPressed: alCerrar,
            icon: const Icon(
              Icons.close_rounded,
              size: 18,
              color: ColoresApp.grisOscuro,
            ),
          ),
        ],
      ),
    );
  }
}

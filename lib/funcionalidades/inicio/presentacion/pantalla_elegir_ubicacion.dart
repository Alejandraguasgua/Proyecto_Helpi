import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart'
    hide Size, MapOptions;

import '../../../nucleo/componentes/componentes_helpi.dart';
import '../../../nucleo/componentes/mapa_mapbox_web.dart';
import '../../../nucleo/servicios/cliente_api.dart';
import '../../../nucleo/servicios/configuracion_mapbox.dart';
import '../../../nucleo/servicios/coordenadas.dart';
import '../../../nucleo/servicios/repositorio_ubicaciones.dart';
import '../../../nucleo/servicios/servicio_gps.dart';
import '../../../nucleo/tema/colores_app.dart';

enum _OrigenMovimientoUbicacion {
  inicializacion,
  gps,
  busqueda,
  toque,
  manual,
}

/// Diagnóstico local en memoria (exclusivo de modo debug) para comparar las
/// coordenadas a lo largo del pipeline sin persistir ni imprimir datos
/// personales completos.
class DiagnosticoUbicacionDebug {
  DiagnosticoUbicacionDebug({
    required this.operacionId,
    required this.origen,
    this.precisionMetros,
    this.antiguedadMs,
  });

  final int operacionId;
  final String origen;
  double? precisionMetros;
  int? antiguedadMs;

  double? navegadorLat;
  double? navegadorLng;
  double? dartLat;
  double? dartLng;
  double? enviadoMapboxLat;
  double? enviadoMapboxLng;
  double? centroCamaraLat;
  double? centroCamaraLng;
  double? puntaMarcadorLat;
  double? puntaMarcadorLng;
  double? enviadoGeoapifyLat;
  double? enviadoGeoapifyLng;
  double? confirmadoLat;
  double? confirmadoLng;

  static double distanciaMetros(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const radioTierraM = 6371000.0;
    final dLat = (lat2 - lat1) * math.pi / 180.0;
    final dLng = (lng2 - lng1) * math.pi / 180.0;
    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * math.pi / 180.0) *
            math.cos(lat2 * math.pi / 180.0) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return radioTierraM * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  double? deltaMetros(
    double? latA,
    double? lngA,
    double? latB,
    double? lngB,
  ) {
    if (latA == null || lngA == null || latB == null || lngB == null) {
      return null;
    }
    return distanciaMetros(latA, lngA, latB, lngB);
  }

  double? get deltaNavegadorADart =>
      deltaMetros(navegadorLat, navegadorLng, dartLat, dartLng);

  double? get deltaDartAMapbox =>
      deltaMetros(dartLat, dartLng, enviadoMapboxLat, enviadoMapboxLng);

  double? get deltaMapboxACamara => deltaMetros(
    enviadoMapboxLat,
    enviadoMapboxLng,
    centroCamaraLat,
    centroCamaraLng,
  );

  double? get deltaCamaraAPuntaMarcador => deltaMetros(
    centroCamaraLat,
    centroCamaraLng,
    puntaMarcadorLat,
    puntaMarcadorLng,
  );

  double? get deltaMapboxAGeoapify => deltaMetros(
    enviadoMapboxLat,
    enviadoMapboxLng,
    enviadoGeoapifyLat,
    enviadoGeoapifyLng,
  );

  double? get deltaOrigenAConfirmado => deltaMetros(
    dartLat ?? enviadoMapboxLat,
    dartLng ?? enviadoMapboxLng,
    confirmadoLat,
    confirmadoLng,
  );

  /// Resumen sin coordenadas personales completas para consola debug.
  String resumenSeguro() {
    String fmt(double? m) => m == null ? '-' : '${m.toStringAsFixed(2)}m';
    return '[DiagUbicacion#$operacionId origen=$origen '
        'prec=${precisionMetros?.toStringAsFixed(1) ?? '-'}m '
        'edad=${antiguedadMs ?? '-'}ms '
        'dNavDart=${fmt(deltaNavegadorADart)} '
        'dDartMap=${fmt(deltaDartAMapbox)} '
        'dMapCam=${fmt(deltaMapboxACamara)} '
        'dCamPin=${fmt(deltaCamaraAPuntaMarcador)} '
        'dMapGeo=${fmt(deltaMapboxAGeoapify)} '
        'dConf=${fmt(deltaOrigenAConfirmado)}]';
  }
}

class _CoordenadaMapa {
  const _CoordenadaMapa({required this.latitud, required this.longitud});

  final double latitud;
  final double longitud;

  Point toMapboxPoint() => Point(coordinates: Position(longitud, latitud));

  ll.LatLng toLatLng() => ll.LatLng(latitud, longitud);
}

class PantallaElegirUbicacion extends StatefulWidget {
  const PantallaElegirUbicacion({
    super.key,
    required this.ciudad,
    required this.sector,
    this.latitud,
    this.longitud,
    this.direccionInicial,
    this.centroRuta,
    this.repositorioUbicaciones,
    this.servicioGps,
    this.tileProviderMapa,
    this.forzarMapaWeb = false,
    this.forzarFalloEstiloPersonalizado = false,
  });

  final String ciudad;
  final String sector;
  final double? latitud;
  final double? longitud;
  final String? direccionInicial;

  /// Solo encuadra el selector. Nunca se confirma como origen por defecto.
  final ll.LatLng? centroRuta;

  /// Inyección opcional para pruebas automatizadas sin red real.
  final RepositorioUbicaciones? repositorioUbicaciones;

  /// Inyección opcional para pruebas automatizadas de GPS.
  final ServicioGps? servicioGps;

  /// Inyección opcional de teselas en memoria para pruebas del mapa.
  final TileProvider? tileProviderMapa;

  /// Permite probar el mapa interactivo en pruebas de widgets sin SDK nativo.
  final bool forzarMapaWeb;

  /// Simula fallo del estilo personalizado para validar fallback controlado.
  final bool forzarFalloEstiloPersonalizado;

  /// Última traza de diagnóstico en memoria (exclusivamente en `kDebugMode`).
  static DiagnosticoUbicacionDebug? ultimoDiagnosticoDebug;

  @override
  State<PantallaElegirUbicacion> createState() =>
      _PantallaElegirUbicacionState();
}

class _PantallaElegirUbicacionState extends State<PantallaElegirUbicacion> {
  static const Map<String, _CoordenadaMapa> _centrosCiudades = {
    'Riobamba': _CoordenadaMapa(latitud: -1.6636, longitud: -78.6546),
    'Quito': _CoordenadaMapa(latitud: -0.1807, longitud: -78.4678),
    'Cuenca': _CoordenadaMapa(latitud: -2.9001, longitud: -79.0059),
  };

  static const String _idInteraccionTap = 'helpi_ubicacion_tap';
  static const Duration _debounceBusqueda = Duration(milliseconds: 450);
  static const Duration _debounceInversa = Duration(milliseconds: 500);

  late final TextEditingController _busquedaDireccion;
  late final FocusNode _focoBusqueda;
  late final ViewportController _controladorViewport;
  late final ControladorMapaMapboxWeb _controlMapaGlWeb;
  late final MapController _controlMapaPruebas;
  late final RepositorioUbicaciones _repoUbicaciones;
  late final ServicioGps _servicioGps;

  late _CoordenadaMapa _punto;
  late String _ciudadSeleccionada;
  late String _sectorSeleccionado;
  late String _direccionSecundaria;
  String _nombreLugarSeleccionado = '';

  MapboxMap? _mapa;

  int _intentoMapa = 0;
  String _estiloActual = ConfiguracionMapbox.estiloHelpi;
  bool _usoRespaldoEstilo = false;
  bool _cargandoMapa = false;
  bool _estiloCargado = false;
  String? _errorMapa;

  bool _buscandoDirecciones = false;
  bool _geocodificandoInversa = false;
  String _ultimaConsultaBuscada = '';
  int _secuenciaBusqueda = 0;
  int _secuenciaInversa = 0;
  int _idOperacionUbicacion = 0;
  _OrigenMovimientoUbicacion _origenActual =
      _OrigenMovimientoUbicacion.inicializacion;
  DateTime? _ignorarIdleProgramaticoHasta;
  bool _edicionManualActiva = false;
  List<LugarSugerido> _sugerencias = const [];
  DiagnosticoUbicacionDebug? _diagnosticoActual;

  bool _solicitandoUbicacionActual = false;
  int _secuenciaGps = 0;
  bool _confirmando = false;

  /// Mensaje único flotante (evita mostrar varios avisos simultáneos).
  String? _avisoMensaje;
  bool _avisoEsError = false;
  VoidCallback? _accionAviso;
  String? _etiquetaAccionAviso;

  Timer? _temporizadorDebounceBusqueda;
  Timer? _temporizadorDebounceInversa;
  Timer? _temporizadorCargaMapa;

  String _tokenPublico = '';
  EstadoTokenMapbox _estadoToken = EstadoTokenMapbox.ausente;

  bool get _respaldoRuta => widget.centroRuta != null &&
      (_estadoToken != EstadoTokenMapbox.valido || _errorMapa != null);

  bool get _usarMapaGlWeb => kIsWeb && !widget.forzarMapaWeb;
  bool get _usarMapaPruebas => !kIsWeb && widget.forzarMapaWeb;

  @override
  void initState() {
    super.initState();
    _busquedaDireccion = TextEditingController();
    _focoBusqueda = FocusNode();
    _controladorViewport = ViewportController();
    _controlMapaGlWeb = ControladorMapaMapboxWeb();
    _controlMapaPruebas = MapController();
    _repoUbicaciones =
        widget.repositorioUbicaciones ?? RepositorioUbicaciones();
    _servicioGps = widget.servicioGps ?? const ServicioGps();

    _ciudadSeleccionada = widget.ciudad.trim();
    _sectorSeleccionado = widget.sector.trim();
    _direccionSecundaria = (widget.direccionInicial ?? '').trim();

    final inicialCiudad =
        _centrosCiudades[_ciudadSeleccionada] ?? _centrosCiudades['Riobamba']!;
    final inicial = leerPunto(widget.latitud, widget.longitud) ?? widget.centroRuta;
    _punto = inicial == null ? inicialCiudad : _CoordenadaMapa(
      latitud: inicial.latitude,
      longitud: inicial.longitude,
    );

    if (widget.forzarFalloEstiloPersonalizado) {
      _activarRespaldoEstilo(notificar: false);
    }

    if (dotenv.isInitialized) {
      _aplicarValidacionToken(ConfiguracionMapbox.leerTokenActual());
    } else {
      unawaited(_cargarEnvMapboxSiFalta());
    }
  }

  void _aplicarValidacionToken(
    ({EstadoTokenMapbox estado, String token}) validacion,
  ) {
    _estadoToken = validacion.estado;
    _tokenPublico = validacion.token;

    if (_estadoToken == EstadoTokenMapbox.valido) {
      if (_usarMapaPruebas) {
        _estiloCargado = true;
        _cargandoMapa = false;
      } else if (_usarMapaGlWeb) {
        _cargandoMapa = true;
        _iniciarTemporizadorCargaMapa();
      } else {
        ConfiguracionMapbox.aplicarTokenNativoSiCorresponde(_tokenPublico);
        _cargandoMapa = true;
        _iniciarTemporizadorCargaMapa();
      }
    } else {
      _cargandoMapa = false;
    }
  }

  Future<void> _cargarEnvMapboxSiFalta() async {
    try {
      await dotenv.load(fileName: '.env.mapbox', isOptional: true);
    } catch (_) {
      return;
    }
    if (!mounted || !dotenv.isInitialized) return;
    setState(() {
      _aplicarValidacionToken(ConfiguracionMapbox.leerTokenActual());
    });
  }

  @override
  void dispose() {
    _temporizadorDebounceBusqueda?.cancel();
    _temporizadorDebounceInversa?.cancel();
    _temporizadorCargaMapa?.cancel();
    _controladorViewport.dispose();
    _controlMapaPruebas.dispose();
    _busquedaDireccion.dispose();
    _focoBusqueda.dispose();
    super.dispose();
  }

  void _mostrarAviso(
    String? mensaje, {
    bool esError = false,
    String? etiquetaAccion,
    VoidCallback? accion,
  }) {
    _avisoMensaje = mensaje;
    _avisoEsError = esError;
    _etiquetaAccionAviso = etiquetaAccion;
    _accionAviso = accion;
  }

  void _iniciarTemporizadorCargaMapa() {
    _temporizadorCargaMapa?.cancel();
    _temporizadorCargaMapa = Timer(const Duration(seconds: 12), () {
      if (!mounted || _estiloCargado) return;
      if (!_usoRespaldoEstilo) {
        _activarRespaldoEstilo();
        return;
      }
      setState(() {
        _cargandoMapa = false;
        _errorMapa = 'No pudimos cargar el mapa. Inténtalo nuevamente.';
      });
    });
  }

  void _activarRespaldoEstilo({bool notificar = true}) {
    if (_usoRespaldoEstilo) return;
    _usoRespaldoEstilo = true;
    _estiloActual = ConfiguracionMapbox.estiloRespaldo;
    _mostrarAviso('Usando mapa estándar.');
    if (!notificar || !mounted) return;
    setState(() {
      _intentoMapa += 1;
      _mapa = null;
      _estiloCargado = _usarMapaPruebas;
      _cargandoMapa = !_usarMapaPruebas;
      _errorMapa = null;
    });
    if (!_usarMapaPruebas) {
      _iniciarTemporizadorCargaMapa();
    }
  }

  void _reintentarCargaMapa() {
    if (_estadoToken != EstadoTokenMapbox.valido) return;
    setState(() {
      _intentoMapa += 1;
      _mapa = null;
      _estiloCargado = _usarMapaPruebas;
      _cargandoMapa = !_usarMapaPruebas;
      _errorMapa = null;
      _mostrarAviso(null);
    });
    if (!_usarMapaPruebas) {
      _iniciarTemporizadorCargaMapa();
    }
  }

  void _alCrearMapa(MapboxMap mapa) {
    _mapa = mapa;

    // Oculta brújula y barra de escala que se superponían con el buscador
    // flotante en Android, conservando logo y atribución legales de Mapbox.
    try {
      mapa.compass.updateSettings(CompassSettings(enabled: false));
      mapa.scaleBar.updateSettings(ScaleBarSettings(enabled: false));
    } catch (_) {}

    try {
      mapa.removeInteraction(_idInteraccionTap);
    } catch (_) {}

    try {
      mapa.addInteraction(
        TapInteraction.onMap((MapContentGestureContext contexto) {
          if (!mounted) return;
          final nueva = _CoordenadaMapa(
            latitud: contexto.point.coordinates.lat.toDouble(),
            longitud: contexto.point.coordinates.lng.toDouble(),
          );
          _seleccionarPorToque(nueva);
        }),
        interactionID: _idInteraccionTap,
      );
    } catch (_) {}
  }

  void _alCargarEstilo(StyleLoadedEventData _) {
    _temporizadorCargaMapa?.cancel();
    if (!mounted) return;
    setState(() {
      _estiloCargado = true;
      _cargandoMapa = false;
      _errorMapa = null;
    });
  }

  void _alCargarMapa(MapLoadedEventData _) {
    _temporizadorCargaMapa?.cancel();
    if (!mounted) return;
    if (_cargandoMapa) {
      setState(() => _cargandoMapa = false);
    }
  }

  void _alFallarCargaMapa(MapLoadingErrorEventData datosError) {
    if (!mounted) return;
    if (datosError.type == MapLoadErrorType.STYLE && !_estiloCargado) {
      _temporizadorCargaMapa?.cancel();
      if (!_usoRespaldoEstilo) {
        _activarRespaldoEstilo();
        return;
      }
      setState(() {
        _cargandoMapa = false;
        _errorMapa = 'No pudimos cargar el mapa. Revisa tu conexión.';
      });
    }
  }

  void _iniciarDiagnosticoDebug({
    required _OrigenMovimientoUbicacion origen,
    required _CoordenadaMapa coordenada,
    double? precisionMetros,
    int? antiguedadMs,
    bool esLecturaGps = false,
  }) {
    if (!kDebugMode) return;
    final diag = DiagnosticoUbicacionDebug(
      operacionId: _idOperacionUbicacion,
      origen: origen.name,
      precisionMetros: precisionMetros,
      antiguedadMs: antiguedadMs,
    );
    if (esLecturaGps) {
      diag.navegadorLat = coordenada.latitud;
      diag.navegadorLng = coordenada.longitud;
    }
    diag.dartLat = coordenada.latitud;
    diag.dartLng = coordenada.longitud;
    _diagnosticoActual = diag;
    PantallaElegirUbicacion.ultimoDiagnosticoDebug = diag;
  }

  void _moverCamaraA(
    _CoordenadaMapa coordenada, {
    required _OrigenMovimientoUbicacion origen,
    double zoom = 15.5,
    int duracionMs = 320,
  }) {
    if (kDebugMode && _diagnosticoActual != null) {
      _diagnosticoActual!
        ..enviadoMapboxLat = coordenada.latitud
        ..enviadoMapboxLng = coordenada.longitud;
    }

    // Protege contra eventos idle/moveend producidos por esta animación.
    _ignorarIdleProgramaticoHasta = DateTime.now().add(
      Duration(milliseconds: duracionMs + 400),
    );

    if (_estadoToken != EstadoTokenMapbox.valido && !_respaldoRuta) return;
    if (_usarMapaPruebas || _respaldoRuta) {
      try {
        _controlMapaPruebas.move(coordenada.toLatLng(), zoom);
      } catch (_) {}
      return;
    }
    if (_usarMapaGlWeb) {
      _controlMapaGlWeb.moverA(
        coordenada.latitud,
        coordenada.longitud,
        zoom: zoom,
        origen: origen.name,
      );
      return;
    }

    _controladorViewport.moveTo(
      CameraViewportState(center: coordenada.toMapboxPoint(), zoom: zoom),
      transition: FlyViewportTransition(
        duration: Duration(milliseconds: duracionMs),
      ),
    );
  }

  /// Limpia inmediatamente la descripción anterior antes de identificar una
  /// nueva coordenada para evitar mostrar sectores/direcciones obsoletos.
  void _prepararEstadoIdentificandoDireccion() {
    _nombreLugarSeleccionado = '';
    _sectorSeleccionado = '';
    _direccionSecundaria = '';
    _geocodificandoInversa = true;
  }

  void _seleccionarPorToque(_CoordenadaMapa coordenada) {
    FocusScope.of(context).unfocus();
    _temporizadorDebounceInversa?.cancel();
    _secuenciaGps += 1;
    _idOperacionUbicacion += 1;
    _origenActual = _OrigenMovimientoUbicacion.toque;
    _iniciarDiagnosticoDebug(
      origen: _OrigenMovimientoUbicacion.toque,
      coordenada: coordenada,
    );

    setState(() {
      _punto = coordenada;
      _edicionManualActiva = false;
      _solicitandoUbicacionActual = false;
      _sugerencias = const [];
      _mostrarAviso(null);
      _prepararEstadoIdentificandoDireccion();
    });

    _moverCamaraA(
      coordenada,
      origen: _OrigenMovimientoUbicacion.toque,
      zoom: 15.5,
      duracionMs: 280,
    );
    _programarGeocodificacionInversa(coordenada, _idOperacionUbicacion);
  }

  Future<void> _alDetenerMapaNativo(MapIdleEventData _) async {
    final mapa = _mapa;
    if (mapa == null || !mounted) return;

    try {
      final estado = await mapa.getCameraState();
      if (!mounted) return;
      final esProgramatico =
          _ignorarIdleProgramaticoHasta != null &&
          DateTime.now().isBefore(_ignorarIdleProgramaticoHasta!);
      _alEstabilizarCentro(
        _CoordenadaMapa(
          latitud: estado.center.coordinates.lat.toDouble(),
          longitud: estado.center.coordinates.lng.toDouble(),
        ),
        esManual: !esProgramatico,
      );
    } catch (_) {}
  }

  void _registrarCamaraDebug(_CoordenadaMapa centro) {
    if (!kDebugMode || _diagnosticoActual == null) return;
    _diagnosticoActual!
      ..centroCamaraLat = centro.latitud
      ..centroCamaraLng = centro.longitud;

    if (_usarMapaGlWeb) {
      final info = _controlMapaGlWeb.inspeccionarCamara();
      if (info != null) {
        final uLat = (info['unprojLat'] as num?)?.toDouble();
        final uLng = (info['unprojLng'] as num?)?.toDouble();
        if (uLat != null && uLng != null) {
          _diagnosticoActual!
            ..puntaMarcadorLat = uLat
            ..puntaMarcadorLng = uLng;
        }
      }
    } else {
      _diagnosticoActual!
        ..puntaMarcadorLat = centro.latitud
        ..puntaMarcadorLng = centro.longitud;
    }
    debugPrint(_diagnosticoActual!.resumenSeguro());
  }

  void _alEstabilizarCentro(
    _CoordenadaMapa centro, {
    required bool esManual,
  }) {
    if (!esManual) {
      // Un movimiento programático (GPS, búsqueda, toque, resize) NUNCA
      // sobrescribe la coordenada fuente de verdad ni borra el lugar elegido.
      _registrarCamaraDebug(centro);
      return;
    }

    if ((centro.latitud - _punto.latitud).abs() < 0.00005 &&
        (centro.longitud - _punto.longitud).abs() < 0.00005) {
      _registrarCamaraDebug(centro);
      return;
    }

    _temporizadorDebounceInversa?.cancel();
    _secuenciaGps += 1;
    _idOperacionUbicacion += 1;
    _origenActual = _OrigenMovimientoUbicacion.manual;
    _iniciarDiagnosticoDebug(
      origen: _OrigenMovimientoUbicacion.manual,
      coordenada: centro,
    );
    _registrarCamaraDebug(centro);

    setState(() {
      _punto = centro;
      _edicionManualActiva = false;
      _solicitandoUbicacionActual = false;
      _mostrarAviso(null);
      _prepararEstadoIdentificandoDireccion();
    });

    _programarGeocodificacionInversa(centro, _idOperacionUbicacion);
  }

  void _programarGeocodificacionInversa(
    _CoordenadaMapa coordenada,
    int operacionId,
  ) {
    _temporizadorDebounceInversa?.cancel();
    _temporizadorDebounceInversa = Timer(_debounceInversa, () {
      if (!mounted || operacionId != _idOperacionUbicacion) return;
      unawaited(_geocodificarInversa(coordenada, operacionId));
    });
  }

  Future<void> _geocodificarInversa(
    _CoordenadaMapa coordenada,
    int operacionId,
  ) async {
    final secuencia = ++_secuenciaInversa;

    if (kDebugMode &&
        _diagnosticoActual != null &&
        _diagnosticoActual!.operacionId == operacionId) {
      _diagnosticoActual!
        ..enviadoGeoapifyLat = coordenada.latitud
        ..enviadoGeoapifyLng = coordenada.longitud;
    }

    if (mounted && !_geocodificandoInversa) {
      setState(() => _geocodificandoInversa = true);
    }

    try {
      final resultado = await _repoUbicaciones.inversa(
        latitud: coordenada.latitud,
        longitud: coordenada.longitud,
      );

      if (!mounted ||
          secuencia != _secuenciaInversa ||
          operacionId != _idOperacionUbicacion) {
        return;
      }

      // La geocodificación inversa NUNCA modifica `_punto` ni mueve la cámara.
      setState(() {
        _geocodificandoInversa = false;
        if (resultado != null && !_edicionManualActiva) {
          if (resultado.ciudad.isNotEmpty) {
            _ciudadSeleccionada = resultado.ciudad;
          }
          final sectorDescriptivo = resultado.barrio.isNotEmpty
              ? resultado.barrio
              : (resultado.calle.isNotEmpty
                    ? resultado.calle
                    : resultado.sector);
          if (sectorDescriptivo.isNotEmpty) {
            _sectorSeleccionado = sectorDescriptivo;
          }
          if (resultado.direccion.isNotEmpty) {
            _direccionSecundaria = resultado.direccion;
          } else if (resultado.subtitulo.isNotEmpty) {
            _direccionSecundaria = resultado.subtitulo;
          }
          // Solo en búsqueda explícita de establecimiento se conserva un nombre
          // de POI como título principal; en GPS/arrastre se muestra sector/calle
          // para no inducir que el usuario fue desplazado a un comercio/iglesia.
          if (_origenActual == _OrigenMovimientoUbicacion.busqueda &&
              _nombreLugarSeleccionado.isEmpty &&
              resultado.nombre.isNotEmpty) {
            _nombreLugarSeleccionado = resultado.nombre;
          }
        }
      });
    } catch (_) {
      if (mounted &&
          secuencia == _secuenciaInversa &&
          operacionId == _idOperacionUbicacion) {
        setState(() => _geocodificandoInversa = false);
      }
    }
  }

  void _alCambiarTextoBusqueda(String texto) {
    final consulta = texto.trim();
    _temporizadorDebounceBusqueda?.cancel();

    if (consulta.isEmpty) {
      _ultimaConsultaBuscada = '';
      setState(() {
        _sugerencias = const [];
        _buscandoDirecciones = false;
        _mostrarAviso(null);
      });
      return;
    }

    final ciudadesLocales = _sugerenciasCiudadesLocales(consulta);
    if (consulta.length < 3) {
      setState(() {
        _sugerencias = ciudadesLocales;
        _buscandoDirecciones = false;
        _mostrarAviso(null);
      });
      return;
    }

    if (consulta == _ultimaConsultaBuscada) return;

    setState(() {
      if (ciudadesLocales.isNotEmpty) {
        _sugerencias = ciudadesLocales;
      }
      _mostrarAviso(null);
    });

    _temporizadorDebounceBusqueda = Timer(_debounceBusqueda, () {
      if (!mounted) return;
      unawaited(_buscarDirecciones(consulta, esEnter: false));
    });
  }

  List<LugarSugerido> _sugerenciasCiudadesLocales(String consulta) {
    final q = consulta.toLowerCase();
    final lista = <LugarSugerido>[];
    for (final entrada in _centrosCiudades.entries) {
      if (entrada.key.toLowerCase().contains(q)) {
        lista.add(
          LugarSugerido(
            id: 'ciudad_${entrada.key.toLowerCase()}',
            nombre: entrada.key,
            subtitulo: 'Ecuador',
            ciudad: entrada.key,
            sector: 'Centro',
            direccion: '${entrada.key}, Ecuador',
            tipo: 'ciudad',
            latitud: entrada.value.latitud,
            longitud: entrada.value.longitud,
          ),
        );
      }
    }
    return lista;
  }

  Future<void> _buscarDirecciones(
    String consultaCruda, {
    required bool esEnter,
  }) async {
    _temporizadorDebounceBusqueda?.cancel();
    final consulta = consultaCruda.trim();
    if (consulta.isEmpty) return;

    final locales = _sugerenciasCiudadesLocales(consulta);
    if (!esEnter &&
        consulta == _ultimaConsultaBuscada &&
        _sugerencias.isNotEmpty) {
      return;
    }

    _ultimaConsultaBuscada = consulta;
    final secuencia = ++_secuenciaBusqueda;

    setState(() {
      _buscandoDirecciones = true;
      _mostrarAviso(null);
    });

    try {
      final resultados = esEnter
          ? await _repoUbicaciones.buscar(
              consulta: consulta,
              ciudad: _ciudadSeleccionada,
              latitud: _punto.latitud,
              longitud: _punto.longitud,
              limite: 5,
            )
          : await _repoUbicaciones.autocompletar(
              consulta: consulta,
              ciudad: _ciudadSeleccionada,
              latitud: _punto.latitud,
              longitud: _punto.longitud,
              limite: 5,
            );

      if (!mounted || secuencia != _secuenciaBusqueda) return;

      final combinados = resultados.isNotEmpty ? resultados : locales;
      setState(() {
        _buscandoDirecciones = false;
        _sugerencias = combinados.take(5).toList();
        if (combinados.isEmpty) {
          _mostrarAviso('No encontramos este lugar.');
        }
      });
    } on ErrorApiHelpi catch (error) {
      if (!mounted || secuencia != _secuenciaBusqueda) return;
      setState(() {
        _buscandoDirecciones = false;
        _sugerencias = locales;
        if (locales.isEmpty) {
          _mostrarAviso(
            error.codigoEstado == 429
                ? 'Espera un momento antes de volver a buscar.'
                : 'No pudimos conectar. Inténtalo nuevamente.',
            esError: true,
          );
        }
      });
    } catch (_) {
      if (!mounted || secuencia != _secuenciaBusqueda) return;
      setState(() {
        _buscandoDirecciones = false;
        _sugerencias = locales;
        if (locales.isEmpty) {
          _mostrarAviso(
            'No pudimos conectar. Inténtalo nuevamente.',
            esError: true,
          );
        }
      });
    }
  }

  void _aplicarResultadoBusqueda(LugarSugerido resultado) {
    FocusScope.of(context).unfocus();
    _temporizadorDebounceInversa?.cancel();
    _secuenciaGps += 1;
    _secuenciaInversa += 1;
    _idOperacionUbicacion += 1;
    _origenActual = _OrigenMovimientoUbicacion.busqueda;

    final coord = _CoordenadaMapa(
      latitud: resultado.latitud,
      longitud: resultado.longitud,
    );
    _iniciarDiagnosticoDebug(
      origen: _OrigenMovimientoUbicacion.busqueda,
      coordenada: coord,
    );

    final yaTieneDatos =
        resultado.ciudad.isNotEmpty && resultado.sector.isNotEmpty;

    setState(() {
      _punto = coord;
      _edicionManualActiva = false;
      _solicitandoUbicacionActual = false;
      _geocodificandoInversa = !yaTieneDatos;
      _nombreLugarSeleccionado =
          resultado.tipo == 'ciudad' ? '' : resultado.nombre;
      _ciudadSeleccionada = resultado.ciudad.isNotEmpty
          ? resultado.ciudad
          : _ciudadSeleccionada;
      _sectorSeleccionado = resultado.sector;
      _direccionSecundaria = resultado.subtitulo.isNotEmpty
          ? resultado.subtitulo
          : resultado.direccion;
      _busquedaDireccion.text = resultado.nombre;
      _ultimaConsultaBuscada = resultado.nombre;
      _sugerencias = const [];
      _mostrarAviso(null);
    });

    _moverCamaraA(
      coord,
      origen: _OrigenMovimientoUbicacion.busqueda,
      zoom: 15.8,
    );
    if (!yaTieneDatos) {
      _programarGeocodificacionInversa(coord, _idOperacionUbicacion);
    }
  }

  Future<void> _usarUbicacionActual() async {
    if (_solicitandoUbicacionActual) return;
    final secuencia = ++_secuenciaGps;

    setState(() {
      _solicitandoUbicacionActual = true;
      _mostrarAviso(null);
    });

    final resultado = await _servicioGps.obtenerUbicacionActual();
    if (!mounted || secuencia != _secuenciaGps) return;

    if (!resultado.exitoso) {
      setState(() {
        _solicitandoUbicacionActual = false;
        if (resultado.puedeAbrirAjustesUbicacion) {
          _mostrarAviso(
            resultado.mensaje ?? 'Activa tu ubicación para continuar.',
            esError: true,
            etiquetaAccion: 'Ajustes',
            accion: () => unawaited(_servicioGps.abrirAjustesUbicacion()),
          );
        } else if (resultado.puedeAbrirAjustesApp) {
          _mostrarAviso(
            resultado.mensaje ?? 'Permite el acceso a tu ubicación.',
            esError: true,
            etiquetaAccion: 'Ajustes',
            accion: () => unawaited(_servicioGps.abrirAjustesApp()),
          );
        } else {
          _mostrarAviso(
            resultado.mensaje ?? 'No pudimos obtener tu ubicación.',
            esError: true,
          );
        }
      });
      return;
    }

    final nueva = _CoordenadaMapa(
      latitud: resultado.latitud!,
      longitud: resultado.longitud!,
    );

    _temporizadorDebounceInversa?.cancel();
    _idOperacionUbicacion += 1;
    _origenActual = _OrigenMovimientoUbicacion.gps;
    _iniciarDiagnosticoDebug(
      origen: _OrigenMovimientoUbicacion.gps,
      coordenada: nueva,
      precisionMetros: resultado.precisionMetros,
      antiguedadMs: resultado.antiguedadMs,
      esLecturaGps: true,
    );

    setState(() {
      _solicitandoUbicacionActual = false;
      _punto = nueva;
      _edicionManualActiva = false;
      _sugerencias = const [];
      _prepararEstadoIdentificandoDireccion();
      if (resultado.esAproximada) {
        _mostrarAviso(
          resultado.mensaje ??
              'Ubicación aproximada. Ajusta el punto en el mapa.',
        );
      } else {
        _mostrarAviso(null);
      }
    });

    _moverCamaraA(
      nueva,
      origen: _OrigenMovimientoUbicacion.gps,
      zoom: 16.0,
    );
    _programarGeocodificacionInversa(nueva, _idOperacionUbicacion);
  }

  Future<void> _abrirEditorManual() async {
    final resultado =
        await showModalBottomSheet<({String ciudad, String sector})>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          backgroundColor: ColoresApp.blanco,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          builder: (_) => _HojaEdicionManualUbicacion(
            ciudadInicial: _ciudadSeleccionada,
            sectorInicial: _sectorSeleccionado,
          ),
        );

    if (resultado != null && mounted) {
      _temporizadorDebounceInversa?.cancel();
      _secuenciaInversa += 1;
      setState(() {
        _ciudadSeleccionada = resultado.ciudad;
        _sectorSeleccionado = resultado.sector;
        _nombreLugarSeleccionado = '';
        _edicionManualActiva = true;
        _geocodificandoInversa = false;
      });
    }
  }

  void _confirmarUbicacion() {
    if (_confirmando) return;
    if (leerPunto(_punto.latitud, _punto.longitud) == null ||
        (_origenActual == _OrigenMovimientoUbicacion.inicializacion &&
            leerPunto(widget.latitud, widget.longitud) == null)) {
      aviso(context, 'Selecciona un punto en el mapa.');
      return;
    }
    final ciudad = _ciudadSeleccionada.trim();
    final sector = _sectorSeleccionado.trim();

    if (ciudad.isEmpty || sector.isEmpty) {
      aviso(context, 'Ingresa ciudad y sector antes de confirmar.');
      unawaited(_abrirEditorManual());
      return;
    }

    if (kDebugMode && _diagnosticoActual != null) {
      _diagnosticoActual!
        ..confirmadoLat = _punto.latitud
        ..confirmadoLng = _punto.longitud;
      debugPrint(_diagnosticoActual!.resumenSeguro());
    }

    setState(() => _confirmando = true);
    Navigator.pop<Map<String, String>>(context, {
      'ciudad': ciudad,
      'sector': sector,
      'latitud': _punto.latitud.toString(),
      'longitud': _punto.longitud.toString(),
      if (_direccionSecundaria.trim().isNotEmpty)
        'direccion': _direccionSecundaria.trim(),
    });
  }

  String _normalizarComparacion(String s) {
    return s
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  String get _tituloUbicacionInferior {
    if (_geocodificandoInversa) {
      return 'Identificando dirección...';
    }
    if (_nombreLugarSeleccionado.trim().isNotEmpty) {
      return _nombreLugarSeleccionado.trim();
    }
    final s = _sectorSeleccionado.trim();
    final c = _ciudadSeleccionada.trim();
    if (s.isNotEmpty &&
        c.isNotEmpty &&
        _normalizarComparacion(s) != _normalizarComparacion(c)) {
      return '$s, $c';
    }
    if (c.isNotEmpty) return c;
    if (s.isNotEmpty) return s;
    return 'Ubicación seleccionada';
  }

  String get _subtituloUbicacionInferior {
    if (_geocodificandoInversa) return '';

    final tituloNorm = _normalizarComparacion(_tituloUbicacionInferior);
    final candidatos = <String>[
      _direccionSecundaria.trim(),
      if (_ciudadSeleccionada.trim().isNotEmpty)
        '${_ciudadSeleccionada.trim()}, Ecuador',
    ];

    for (final texto in candidatos) {
      if (texto.isEmpty) continue;
      final norm = _normalizarComparacion(texto);
      if (norm != tituloNorm && !tituloNorm.contains(norm)) {
        return texto;
      }
    }
    return '';
  }

  IconData _iconoPorTipo(String tipo) {
    return switch (tipo) {
      'universidad' => Icons.school_outlined,
      'hospital' => Icons.local_hospital_outlined,
      'comercial' => Icons.storefront_outlined,
      'parque' => Icons.park_outlined,
      'terminal' => Icons.directions_bus_outlined,
      'calle' => Icons.signpost_outlined,
      _ => Icons.location_on_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final subtitulo = _subtituloUbicacionInferior;

    return Scaffold(
      backgroundColor: ColoresApp.fondoGeneral,
      resizeToAvoidBottomInset: false,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: ColoresApp.blanco,
            border: Border(bottom: BorderSide(color: ColoresApp.bordeSuave)),
          ),
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              height: 56,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    IconButton(
                      key: const Key('boton_volver_elegir_ubicacion'),
                      tooltip: 'Volver',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(
                        Icons.arrow_back_rounded,
                        color: ColoresApp.azulMarino,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Expanded(
                      child: Text(
                        'Elegir ubicación',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: ColoresApp.azulMarino,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Image.asset(
                        'assets/imagenes/portada.png',
                        height: 28,
                        fit: BoxFit.contain,
                        semanticLabel: 'Helpi',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          // ZONA 2: Mapa interactivo protagonista
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(child: _construirMapaInteractivo()),

                if (_respaldoRuta ||
                    (_estadoToken == EstadoTokenMapbox.valido && _errorMapa == null))
                  const Positioned.fill(
                    child: IgnorePointer(
                      child: Center(child: _MarcadorCentralHelpi()),
                    ),
                  ),

                // Buscador flotante + sugerencias + aviso único discreto
                Positioned(
                  top: 12,
                  left: 16,
                  right: 16,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _construirBuscadorFlotante(),
                          if (_avisoMensaje != null) ...[
                            const SizedBox(height: 6),
                            _BannerFlotante(
                              texto: _avisoMensaje!,
                              esError: _avisoEsError,
                              etiquetaAccion: _etiquetaAccionAviso,
                              accion: _accionAviso,
                            ),
                          ],
                          if (_sugerencias.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            _construirListaSugerencias(),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),

                // Botón flotante circular GPS
                Positioned(
                  right: 16,
                  bottom: 16,
                  child: Semantics(
                    button: true,
                    label: 'Mi ubicación',
                    child: Tooltip(
                      message: 'Mi ubicación',
                      child: Material(
                        color: ColoresApp.blanco,
                        elevation: 4,
                        shadowColor: const Color(0x26102847),
                        shape: const CircleBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: const Key('boton_gps_ubicacion_actual'),
                          onTap: _solicitandoUbicacionActual
                              ? null
                              : _usarUbicacionActual,
                          child: SizedBox(
                            width: 48,
                            height: 48,
                            child: Center(
                              child: _solicitandoUbicacionActual
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: ColoresApp.turquesaPrincipal,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.my_location_rounded,
                                      color: ColoresApp.turquesaPrincipal,
                                      size: 22,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ZONA 3: Tarjeta inferior fija de confirmación
          _construirTarjetaConfirmacion(subtitulo),
        ],
      ),
    );
  }

  Widget _construirBuscadorFlotante() {
    return Container(
      decoration: BoxDecoration(
        color: ColoresApp.blanco,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ColoresApp.bordeSuave),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1C102847),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: TextField(
        key: const Key('campo_busqueda_direccion'),
        controller: _busquedaDireccion,
        focusNode: _focoBusqueda,
        textInputAction: TextInputAction.search,
        onChanged: _alCambiarTextoBusqueda,
        onSubmitted: (texto) => _buscarDirecciones(texto, esEnter: true),
        style: const TextStyle(fontSize: 14.5, color: ColoresApp.textoPrincipal),
        decoration: InputDecoration(
          hintText: 'Buscar dirección',
          hintStyle: const TextStyle(
            fontSize: 14.5,
            color: ColoresApp.textoSecundario,
          ),
          filled: true,
          fillColor: Colors.transparent,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 14,
          ),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: ColoresApp.textoSecundario,
            size: 22,
          ),
          suffixIcon: _buscandoDirecciones
              ? const Padding(
                  padding: EdgeInsets.all(13),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: ColoresApp.turquesaPrincipal,
                    ),
                  ),
                )
              : (_busquedaDireccion.text.isNotEmpty
                    ? IconButton(
                        key: const Key('boton_limpiar_busqueda_direccion'),
                        tooltip: 'Limpiar',
                        onPressed: () {
                          _busquedaDireccion.clear();
                          _alCambiarTextoBusqueda('');
                        },
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: ColoresApp.textoSecundario,
                        ),
                      )
                    : null),
        ),
      ),
    );
  }

  Widget _construirListaSugerencias() {
    return Material(
      key: const Key('lista_sugerencias_direccion'),
      color: ColoresApp.blanco,
      elevation: 4,
      shadowColor: const Color(0x20102847),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 260),
        child: ListView.separated(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          itemCount: _sugerencias.length,
          separatorBuilder: (_, _) =>
              const Divider(height: 1, color: ColoresApp.bordeSuave),
          itemBuilder: (_, indice) {
            final item = _sugerencias[indice];
            return ListTile(
              dense: true,
              leading: Icon(
                _iconoPorTipo(item.tipo),
                color: ColoresApp.turquesaPrincipal,
                size: 20,
              ),
              title: Text(
                item.nombre,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: ColoresApp.azulMarino,
                ),
              ),
              subtitle: item.subtitulo.isNotEmpty
                  ? Text(
                      item.subtitulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: ColoresApp.textoSecundario,
                      ),
                    )
                  : null,
              onTap: () => _aplicarResultadoBusqueda(item),
            );
          },
        ),
      ),
    );
  }

  Widget _construirTarjetaConfirmacion(String subtitulo) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: ColoresApp.blanco,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: [
          BoxShadow(
            color: Color(0x14102847),
            blurRadius: 14,
            offset: Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        color: ColoresApp.turquesaPrincipal,
                        size: 24,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _tituloUbicacionInferior,
                              key: const Key('texto_ubicacion_principal'),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: ColoresApp.azulMarino,
                                height: 1.2,
                              ),
                            ),
                            if (subtitulo.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                subtitulo,
                                key: const Key('texto_ubicacion_secundaria'),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: ColoresApp.textoSecundario,
                                  height: 1.25,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        key: const Key('boton_editar_ubicacion_manual'),
                        tooltip: 'Editar ciudad y sector',
                        onPressed: _abrirEditorManual,
                        icon: const Icon(
                          Icons.edit_outlined,
                          color: ColoresApp.turquesaPrincipal,
                          size: 21,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    key: const Key('boton_confirmar_ubicacion'),
                    style: FilledButton.styleFrom(
                      backgroundColor: ColoresApp.turquesaPrincipal,
                      foregroundColor: ColoresApp.blanco,
                      minimumSize: const Size(double.infinity, 52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: _confirmando ? null : _confirmarUbicacion,
                    child: _confirmando
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: ColoresApp.blanco,
                            ),
                          )
                        : const Text('Confirmar ubicación'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _construirMapaInteractivo() {
    if (!_respaldoRuta && _estadoToken == EstadoTokenMapbox.ausente) {
      return const _EstadoMapaRespaldo(
        icono: Icons.map_outlined,
        titulo: 'Mapa interactivo pendiente de token público',
        mensaje:
            'Configura tu token público (pk.) en .env.mapbox. Mientras tanto puedes buscar Riobamba, Quito o Cuenca arriba y confirmar.',
      );
    }

    if (!_respaldoRuta && _estadoToken == EstadoTokenMapbox.privadoNoPermitido) {
      return const _EstadoMapaRespaldo(
        icono: Icons.lock_outline_rounded,
        titulo: 'Token de Mapbox no válido para cliente',
        mensaje:
            'Por seguridad, no se permite usar tokens privados (sk.) en Flutter. Configura únicamente un token público (pk.) en .env.mapbox.',
        esError: true,
      );
    }

    if (!_respaldoRuta && _errorMapa != null) {
      return _EstadoMapaRespaldo(
        icono: Icons.wifi_off_rounded,
        titulo: 'No se pudo cargar el mapa',
        mensaje: _errorMapa!,
        esError: true,
        accion: OutlinedButton.icon(
          onPressed: _reintentarCargaMapa,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Reintentar'),
        ),
      );
    }

    if (_usarMapaPruebas || _respaldoRuta) {
      return Stack(
        children: [
          FlutterMap(
            key: ValueKey('mapa_pruebas_$_intentoMapa'),
            mapController: _controlMapaPruebas,
            options: MapOptions(
              initialCenter: _punto.toLatLng(),
              initialZoom: 14.5,
              minZoom: 4,
              maxZoom: 18,
              onTap: (_, punto) {
                _seleccionarPorToque(
                  _CoordenadaMapa(
                    latitud: punto.latitude,
                    longitud: punto.longitude,
                  ),
                );
              },
              onMapEvent: (evento) {
                if (evento is MapEventMoveEnd) {
                  final c = evento.camera.center;
                  final esManual =
                      evento.source != MapEventSource.mapController;
                  _alEstabilizarCentro(
                    _CoordenadaMapa(
                      latitud: c.latitude,
                      longitud: c.longitude,
                    ),
                    esManual: esManual,
                  );
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.helpi.aplicacion_helpi',
                tileProvider: widget.tileProviderMapa,
              ),
            ],
          ),
          const Positioned(
            left: 10,
            bottom: 8,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0xCCFFFFFF),
                  borderRadius: BorderRadius.all(Radius.circular(6)),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Text(
                    '© Mapbox · © Geoapify · © OpenStreetMap',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: ColoresApp.textoSecundario,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (_usarMapaGlWeb) {
      return Stack(
        children: [
          MapaMapboxWeb(
            key: ValueKey('mapa_gl_web_$_intentoMapa'),
            tokenPublico: _tokenPublico,
            styleUri: _estiloActual,
            fallbackStyleUri: ConfiguracionMapbox.estiloRespaldo,
            latitudInicial: _punto.latitud,
            longitudInicial: _punto.longitud,
            zoomInicial: 14.5,
            controlador: _controlMapaGlWeb,
            alCargarEstilo: (usoRespaldo) {
              _temporizadorCargaMapa?.cancel();
              if (!mounted) return;
              setState(() {
                _estiloCargado = true;
                _cargandoMapa = false;
                _errorMapa = null;
                if (usoRespaldo) _usoRespaldoEstilo = true;
              });
            },
            alUsarRespaldoEstilo: (mensaje) {
              if (!mounted) return;
              setState(() {
                _usoRespaldoEstilo = true;
                _mostrarAviso(mensaje);
              });
            },
            alErrorFatal: (mensaje) {
              _temporizadorCargaMapa?.cancel();
              if (!mounted) return;
              setState(() {
                _cargandoMapa = false;
                _errorMapa = mensaje;
              });
            },
            alDetenerCamara: (lat, lng, _, esManual) {
              _alEstabilizarCentro(
                _CoordenadaMapa(latitud: lat, longitud: lng),
                esManual: esManual,
              );
            },
            alTocarMapa: (lat, lng) {
              _seleccionarPorToque(
                _CoordenadaMapa(latitud: lat, longitud: lng),
              );
            },
          ),
          if (_cargandoMapa)
            const Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(color: Color(0xB8F6F8FA)),
                  child: Center(
                    child: CircularProgressIndicator(
                      color: ColoresApp.turquesaPrincipal,
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    }

    return Stack(
      children: [
        MapWidget(
          key: ValueKey('mapa_nativo_$_intentoMapa'),
          styleUri: _estiloActual,
          viewport: CameraViewportState(
            center: _punto.toMapboxPoint(),
            zoom: 14.5,
          ),
          viewportController: _controladorViewport,
          onMapCreated: _alCrearMapa,
          onStyleLoadedListener: _alCargarEstilo,
          onMapLoadedListener: _alCargarMapa,
          onMapLoadErrorListener: _alFallarCargaMapa,
          onMapIdleListener: _alDetenerMapaNativo,
        ),
        if (_cargandoMapa)
          const Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(color: Color(0xB8F6F8FA)),
                child: Center(
                  child: CircularProgressIndicator(
                    color: ColoresApp.turquesaPrincipal,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _HojaEdicionManualUbicacion extends StatefulWidget {
  const _HojaEdicionManualUbicacion({
    required this.ciudadInicial,
    required this.sectorInicial,
  });

  final String ciudadInicial;
  final String sectorInicial;

  @override
  State<_HojaEdicionManualUbicacion> createState() =>
      _EstadoHojaEdicionManualUbicacion();
}

class _EstadoHojaEdicionManualUbicacion
    extends State<_HojaEdicionManualUbicacion> {
  late final TextEditingController _ctrlCiudad;
  late final TextEditingController _ctrlSector;
  String? _errorLocal;

  @override
  void initState() {
    super.initState();
    _ctrlCiudad = TextEditingController(text: widget.ciudadInicial);
    _ctrlSector = TextEditingController(text: widget.sectorInicial);
  }

  @override
  void dispose() {
    _ctrlCiudad.dispose();
    _ctrlSector.dispose();
    super.dispose();
  }

  void _guardar() {
    final ciudad = _ctrlCiudad.text.trim();
    final sector = _ctrlSector.text.trim();
    if (ciudad.isEmpty || sector.isEmpty) {
      setState(() {
        _errorLocal = 'Ingresa ciudad y sector para continuar.';
      });
      return;
    }
    Navigator.of(context).pop((ciudad: ciudad, sector: sector));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: ColoresApp.bordeSuave,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Editar ciudad y sector',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: ColoresApp.azulMarino,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Ajusta la referencia sin cambiar el punto elegido en el mapa.',
              style: TextStyle(
                fontSize: 13,
                color: ColoresApp.textoSecundario,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('campo_editar_ciudad_manual'),
              controller: _ctrlCiudad,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Ciudad',
                prefixIcon: Icon(
                  Icons.location_city_rounded,
                  color: ColoresApp.turquesaPrincipal,
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('campo_editar_sector_manual'),
              controller: _ctrlSector,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Sector o referencia',
                prefixIcon: Icon(
                  Icons.signpost_rounded,
                  color: ColoresApp.turquesaPrincipal,
                ),
              ),
            ),
            if (_errorLocal != null) ...[
              const SizedBox(height: 8),
              Text(
                _errorLocal!,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: ColoresApp.coral,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('boton_guardar_edicion_manual'),
              style: FilledButton.styleFrom(
                backgroundColor: ColoresApp.turquesaPrincipal,
                foregroundColor: ColoresApp.blanco,
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: _guardar,
              child: const Text(
                'Guardar',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MarcadorCentralHelpi extends StatelessWidget {
  const _MarcadorCentralHelpi();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const Key('marcador_central_ubicacion'),
      width: 56,
      height: 88,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: ColoresApp.turquesaPrincipal.withValues(alpha: 0.18),
              shape: BoxShape.circle,
            ),
          ),
          Transform.translate(
            offset: const Offset(0, -20),
            child: const Icon(
              Icons.location_on_rounded,
              size: 46,
              color: ColoresApp.turquesaPrincipal,
              shadows: [
                Shadow(
                  color: Color(0x33102847),
                  blurRadius: 8,
                  offset: Offset(0, 3),
                ),
              ],
            ),
          ),
          Transform.translate(
            offset: const Offset(0, -25),
            child: Container(
              width: 11,
              height: 11,
              decoration: const BoxDecoration(
                color: ColoresApp.blanco,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BannerFlotante extends StatelessWidget {
  const _BannerFlotante({
    required this.texto,
    this.esError = false,
    this.etiquetaAccion,
    this.accion,
  });

  final String texto;
  final bool esError;
  final String? etiquetaAccion;
  final VoidCallback? accion;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: ColoresApp.blanco.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: esError
              ? ColoresApp.coral.withValues(alpha: 0.55)
              : ColoresApp.bordeSuave,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14102847),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              texto,
              style: TextStyle(
                fontSize: 12.5,
                color: esError
                    ? ColoresApp.azulMarino
                    : ColoresApp.textoSecundario,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (etiquetaAccion != null && accion != null)
            TextButton(
              key: const Key('boton_accion_aviso_gps'),
              style: TextButton.styleFrom(
                foregroundColor: ColoresApp.turquesaPrincipal,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: accion,
              child: Text(
                etiquetaAccion!,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _EstadoMapaRespaldo extends StatelessWidget {
  const _EstadoMapaRespaldo({
    required this.icono,
    required this.titulo,
    required this.mensaje,
    this.esError = false,
    this.accion,
  });

  final IconData icono;
  final String titulo;
  final String mensaje;
  final bool esError;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: ColoresApp.fondoGeneral,
      padding: const EdgeInsets.fromLTRB(24, 80, 24, 24),
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icono,
                size: 40,
                color: esError
                    ? ColoresApp.coral
                    : ColoresApp.turquesaPrincipal,
              ),
              const SizedBox(height: 10),
              Text(
                titulo,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: ColoresApp.azulMarino,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                mensaje,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: ColoresApp.textoSecundario,
                ),
              ),
              if (accion != null) ...[const SizedBox(height: 14), accion!],
            ],
          ),
        ),
      ),
    );
  }
}

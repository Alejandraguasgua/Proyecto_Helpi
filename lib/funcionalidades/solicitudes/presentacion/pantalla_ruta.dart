import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' show TileProvider;
import 'package:latlong2/latlong.dart';

import '../../../nucleo/servicios/coordenadas.dart';
import '../../../nucleo/servicios/rutas_mapa.dart';
import '../../../nucleo/servicios/servicio_gps.dart';
import '../../../nucleo/tema/colores_app.dart';
import '../../inicio/datos/preferencias_prestador.dart';
import '../../inicio/presentacion/pantalla_elegir_ubicacion.dart';
import 'componentes/mapa_ruta.dart';

class PantallaRuta extends StatefulWidget {
  const PantallaRuta({
    super.key,
    required this.uid,
    required this.destino,
    required this.titulo,
    required this.direccion,
    this.gps = const ServicioGps(),
    this.calcular = RutasMapa.calcular,
    this.abrir = RutasMapa.abrirGoogleMaps,
    this.tileProvider,
  });

  final String? uid;
  final LatLng destino;
  final String titulo;
  final String direccion;
  final ServicioGps gps;
  final Future<Recorrido?> Function(LatLng, LatLng) calcular;
  final Future<bool> Function(Uri) abrir;
  final TileProvider? tileProvider;

  @override
  State<PantallaRuta> createState() => _EstadoPantallaRuta();
}

class _EstadoPantallaRuta extends State<PantallaRuta> {
  final _preferencias = PreferenciasPrestador();
  Map<String, dynamic>? _guardada;
  LatLng? _origen;
  Recorrido? _ruta;
  bool _gps = false;
  bool _aproximada = false;
  bool _cargando = true;
  bool _buscandoGps = false;
  String? _error;
  int _version = 0;
  int _encuadre = 0;

  @override
  void initState() {
    super.initState();
    _recuperar();
  }

  @override
  void didUpdateWidget(PantallaRuta anterior) {
    super.didUpdateWidget(anterior);
    if (widget.uid != anterior.uid || widget.destino != anterior.destino) {
      _guardada = null;
      _origen = null;
      _gps = false;
      _buscandoGps = false;
      _recuperar();
    }
  }

  bool _vigente(int version) => mounted && version == _version;

  Future<void> _recuperar() async {
    final version = ++_version;
    setState(() {
      _cargando = true;
      _ruta = null;
      _error = null;
    });
    final datos = await _preferencias.leerUbicacion(widget.uid);
    if (!_vigente(version)) return;
    _guardada = datos;
    final punto = puntoUbicacion(datos);
    if (punto == null) {
      setState(() {
        _cargando = false;
        _origen = null;
      });
      return;
    }
    await _calcular(punto);
  }

  Future<void> _calcular(
    LatLng punto, {
    bool gps = false,
    bool aproximada = false,
  }) async {
    final version = ++_version;
    setState(() {
      _origen = punto;
      _gps = gps;
      _aproximada = aproximada;
      _buscandoGps = false;
      _cargando = true;
      _ruta = null;
      _error = null;
    });
    try {
      final ruta = await widget.calcular(punto, widget.destino);
      if (!_vigente(version)) return;
      setState(() {
        _ruta = ruta;
        _cargando = false;
        if (ruta == null) {
          _error = 'No hay ruta disponible. Inténtalo de nuevo.';
        }
        _encuadre++;
      });
    } catch (_) {
      if (!_vigente(version)) return;
      setState(() {
        _cargando = false;
        _error = 'No pudimos calcular la ruta. Revisa tu conexión.';
      });
    }
  }

  Future<void> _usarGps() async {
    final version = ++_version;
    setState(() {
      _buscandoGps = true;
      _error = null;
    });
    ResultadoGpsHelpi? lectura;
    try {
      lectura = await widget.gps.obtenerUbicacionActual();
    } catch (_) {
      // Se conserva el último origen si el dispositivo no responde.
    }
    if (!_vigente(version)) return;
    final punto = leerPunto(lectura?.latitud, lectura?.longitud);
    if (lectura == null || !lectura.exitoso || punto == null) {
      setState(() {
        _buscandoGps = false;
        _cargando = false;
        _error = lectura?.mensaje ?? 'No pudimos obtener tu ubicación.';
      });
      return;
    }
    await _calcular(punto, gps: true, aproximada: lectura.esAproximada);
  }

  Future<void> _elegir() async {
    final version = ++_version;
    final anterior = puntoUbicacion(_guardada);
    setState(() => _buscandoGps = false);
    final seleccion = await Navigator.of(context).push<Map<String, String>>(
      MaterialPageRoute(
        builder: (_) => PantallaElegirUbicacion(
          ciudad: '${_guardada?['ciudad'] ?? ''}',
          sector: '${_guardada?['sector'] ?? ''}',
          latitud: anterior?.latitude,
          longitud: anterior?.longitude,
          direccionInicial: _guardada?['direccion']?.toString(),
          centroRuta: _origen ?? widget.destino,
          tileProviderMapa: widget.tileProvider,
          forzarMapaWeb: widget.tileProvider != null,
        ),
      ),
    );
    if (!_vigente(version)) return;
    final punto = puntoUbicacion(seleccion);
    if (punto == null || seleccion == null) {
      if (_cargando) _actualizar();
      return;
    }
    _guardada = seleccion;
    await _preferencias.guardarUbicacion(widget.uid, seleccion);
    if (_vigente(version)) await _calcular(punto);
  }

  void _actualizar() {
    if (_gps) {
      _usarGps();
    } else {
      _recuperar();
    }
  }

  Future<void> _abrir() async {
    final uri = RutasMapa.googleMaps(
      widget.destino,
      origenManual: _gps ? null : _origen,
    );
    final abierto = await widget.abrir(uri);
    if (!abierto && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No pudimos abrir Google Maps.')),
      );
    }
  }

  String _tiempo(int segundos) {
    final minutos = (segundos / 60).ceil();
    if (minutos < 60) return '$minutos min';
    return '${minutos ~/ 60} h${minutos % 60 == 0 ? '' : ' ${minutos % 60} min'}';
  }

  String _distancia(int metros) => metros < 1000
      ? '$metros m'
      : '${(metros / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: ColoresApp.fondoGeneral,
    appBar: AppBar(
      backgroundColor: Colors.white,
      foregroundColor: ColoresApp.azulMarino,
      title: const Text('Cómo llegar'),
      actions: [
        IconButton(
          tooltip: 'Actualizar ruta',
          onPressed: _buscandoGps ? null : _actualizar,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    ),
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, limites) {
          final lateral =
              limites.maxWidth >= 850 ||
              (limites.maxWidth >= 530 && limites.maxHeight < 420);
          final panel = _panel(lateral);
          final mapa = Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                MapaRuta(
                  destino: widget.destino,
                  origen: _origen,
                  camino: _ruta?.puntos ?? const [],
                  encuadre: _encuadre,
                  tileProvider: widget.tileProvider,
                ),
                if (_cargando || _buscandoGps)
                  const Positioned(
                    left: 0,
                    top: 0,
                    right: 0,
                    child: LinearProgressIndicator(minHeight: 3),
                  ),
                if (_origen != null)
                  Positioned(
                    right: 12,
                    top: 12,
                    child: Material(
                      elevation: 4,
                      shadowColor: Colors.black26,
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Usar mi ubicación',
                            color: ColoresApp.azulMarino,
                            onPressed: _buscandoGps ? null : _usarGps,
                            icon: const Icon(Icons.my_location),
                          ),
                          IconButton(
                            tooltip: 'Ver ruta completa',
                            color: ColoresApp.turquesaPrincipal,
                            onPressed: () => setState(() => _encuadre++),
                            icon: const Icon(Icons.fit_screen_outlined),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
          if (lateral) {
            return Row(
              children: [
                mapa,
                SizedBox(
                  width: (limites.maxWidth * .39).clamp(265, 390),
                  child: panel,
                ),
              ],
            );
          }
          return Column(
            children: [
              mapa,
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: limites.maxHeight * .53),
                child: panel,
              ),
            ],
          );
        },
      ),
    ),
  );

  Widget _panel(bool lateral) {
    final textoOrigen = _gps
        ? (_aproximada
              ? 'Desde tu ubicación aproximada'
              : 'Desde tu ubicación actual')
        : 'Desde tu ubicación guardada';
    return Material(
      elevation: 12,
      shadowColor: const Color(0x44102847),
      color: Colors.white,
      borderRadius: lateral
          ? BorderRadius.zero
          : const BorderRadius.vertical(top: Radius.circular(26)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  error,
                  style: const TextStyle(color: ColoresApp.textoSecundario),
                ),
              ),
            if (_origen == null) ...[
              Text(
                _cargando
                    ? 'Buscando ubicación…'
                    : 'Selecciona tu ubicación para calcular la ruta.',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: ColoresApp.azulMarino,
                ),
              ),
              if (!_cargando) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: ColoresApp.turquesaPrincipal,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: _buscandoGps ? null : _usarGps,
                      child: const Text('Usar mi ubicación'),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: _elegir,
                      child: const Text('Elegir en mapa'),
                    ),
                  ],
                ),
              ],
            ] else ...[
              Text(
                widget.titulo,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: ColoresApp.azulMarino,
                ),
              ),
              if (widget.direccion.isNotEmpty)
                Text(
                  widget.direccion,
                  style: const TextStyle(
                    fontSize: 14,
                    color: ColoresApp.textoSecundario,
                  ),
                ),
              const SizedBox(height: 10),
              if (_ruta case final ruta?)
                Wrap(
                  spacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      _tiempo(ruta.segundos),
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: ColoresApp.turquesaPrincipal,
                      ),
                    ),
                    Text(
                      '•  ${_distancia(ruta.metros)}',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: ColoresApp.azulMarino,
                      ),
                    ),
                  ],
                ),
              Semantics(
                button: true,
                label: 'Elegir en mapa',
                child: InkWell(
                  onTap: _elegir,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            textoOrigen,
                            style: const TextStyle(
                              fontSize: 13,
                              color: ColoresApp.textoSecundario,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.edit_outlined,
                          size: 16,
                          color: ColoresApp.verdeAzulado,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: ColoresApp.turquesaPrincipal,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 50),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                onPressed: _abrir,
                child: const Text(
                  'Abrir en Google Maps',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

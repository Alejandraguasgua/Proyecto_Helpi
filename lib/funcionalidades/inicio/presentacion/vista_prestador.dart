import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../../nucleo/componentes/componentes_helpi.dart';
import '../../../nucleo/servicios/catalogo_categorias.dart';
import '../../../nucleo/servicios/cliente_api.dart';
import '../../../nucleo/servicios/rutas_mapa.dart';
import '../../../nucleo/tema/colores_app.dart';
import '../../billetera/datos/estado_saldo.dart';
import '../../billetera/datos/repositorio_billetera.dart';
import '../../billetera/presentacion/pantalla_billetera.dart';
import '../../notificaciones/datos/repositorio_notificaciones.dart';
import '../../registro/datos/repositorio_perfil.dart';
import '../../solicitudes/datos/repositorio_solicitudes.dart';
import '../datos/preferencias_prestador.dart';
import 'componentes/banner_bienvenida_helpi.dart';
import 'componentes/buscador_solicitudes.dart';
import 'componentes/hoja_detalle_solicitud_disponible.dart';
import 'componentes/mapa_solicitudes_prestador.dart';
import 'componentes/panel_filtros_prestador.dart';
import 'componentes/tarjeta_solicitud_disponible.dart';
import 'pantalla_elegir_ubicacion.dart';
import 'pantalla_perfil_prestador.dart';

class VistaPrestador extends StatefulWidget {
  const VistaPrestador({
    super.key,
    required this.nombre,
    this.uid,
    this.ciudad = 'Riobamba',
    this.sector = '',
    this.latitud,
    this.longitud,
    this.disponibleParaTrabajar = true,
    this.alCambiarDisponibilidad,
    this.alCambiarUbicacion,
    this.repositorioSolicitudes,
    this.repositorioPerfil,
    this.repositorioNotificaciones,
    this.repositorioBilletera,
    this.preferencias,
    this.tileProviderMapa,
    this.forzarErrorMapa = false,
  });

  final String nombre;
  final String? uid;
  final String ciudad;
  final String sector;
  final double? latitud;
  final double? longitud;
  final bool disponibleParaTrabajar;
  final ValueChanged<bool>? alCambiarDisponibilidad;

  /// Callback centralizado de selección de ubicación (provisto por PantallaInicio).
  final Future<void> Function()? alCambiarUbicacion;

  final RepositorioSolicitudes? repositorioSolicitudes;
  final RepositorioPerfil? repositorioPerfil;
  final RepositorioNotificaciones? repositorioNotificaciones;
  final RepositorioBilletera? repositorioBilletera;
  final PreferenciasPrestador? preferencias;
  final TileProvider? tileProviderMapa;
  final bool forzarErrorMapa;

  @override
  State<VistaPrestador> createState() => _EstadoVistaPrestador();
}

class _EstadoVistaPrestador extends State<VistaPrestador> {
  static const double _anchoMaximoContenido = 960;

  static const List<OpcionOrdenPrestador> _opcionesOrden =
      <OpcionOrdenPrestador>[
        OpcionOrdenPrestador(
          clave: 'recientes',
          etiqueta: 'Más recientes',
          icono: Icons.schedule_rounded,
        ),
        OpcionOrdenPrestador(
          clave: 'cercanas',
          etiqueta: 'Más cercanas',
          icono: Icons.near_me_outlined,
          requierePunto: true,
        ),
        OpcionOrdenPrestador(
          clave: 'mayor_monto',
          etiqueta: 'Mayor monto',
          icono: Icons.trending_up_rounded,
        ),
        OpcionOrdenPrestador(
          clave: 'menor_monto',
          etiqueta: 'Menor monto',
          icono: Icons.trending_down_rounded,
        ),
        OpcionOrdenPrestador(
          clave: 'fecha_servicio',
          etiqueta: 'Fecha de servicio más próxima',
          icono: Icons.event_outlined,
        ),
      ];

  late final RepositorioSolicitudes _repositorio;
  late final RepositorioPerfil _repositorioPerfil;
  late final RepositorioNotificaciones _repositorioNotificaciones;
  late final RepositorioBilletera _repositorioBilletera;
  late final PreferenciasPrestador _preferencias;
  final _busqueda = TextEditingController();

  final List<Map<String, dynamic>> _solicitudes = [];

  static List<String> get _categorias => CatalogoCategorias.conTodas;

  String _categoria = 'Todas';
  String _orden = 'recientes';
  String _busquedaAplicada = '';
  int _radio = PreferenciasPrestador.radioPorDefecto;
  bool? _avisosCercanosHabilitados;
  String? _ultimaFirmaSyncAvisos;
  int _secuenciaSyncAvisos = 0;

  bool get _sincronizacionHabilitada =>
      widget.repositorioNotificaciones != null || Firebase.apps.isNotEmpty;

  late String _ciudad;
  late String _sector;
  double? _latitud;
  double? _longitud;

  late bool _disponibleParaTrabajar;
  bool _guardandoDisponibilidad = false;

  String? _cursor;
  String? _error;

  bool _cargando = false;
  bool _ocupada = false;
  bool _mostrarMapa = false;
  int _versionConsulta = 0;

  bool get _bloqueada => _cargando || _ocupada;

  bool get _tienePunto => _latitud != null && _longitud != null;

  String? get _uidEfectivo {
    final uidWidget = widget.uid?.trim();
    if (uidWidget != null && uidWidget.isNotEmpty) {
      return uidWidget;
    }
    if (Firebase.apps.isNotEmpty) {
      return FirebaseAuth.instance.currentUser?.uid;
    }
    return null;
  }

  /// Cantidad de filtros personalizados activos en el panel de filtros.
  int get _cantidadFiltrosPanelActivos {
    var total = 0;
    if (_categoria != 'Todas') total += 1;
    if (_orden != 'recientes') total += 1;
    if (_tienePunto && _radio != PreferenciasPrestador.radioPorDefecto) {
      total += 1;
    }
    return total;
  }

  bool get _tieneFiltrosActivos =>
      _cantidadFiltrosPanelActivos > 0 ||
      _busquedaAplicada.isNotEmpty ||
      _busqueda.text.trim().isNotEmpty;

  String get _etiquetaOrdenActual {
    for (final opcion in _opcionesOrden) {
      if (opcion.clave == _orden) return opcion.etiqueta;
    }
    return 'Más recientes';
  }

  @override
  void initState() {
    super.initState();
    _repositorio = widget.repositorioSolicitudes ?? RepositorioSolicitudes();
    _repositorioPerfil = widget.repositorioPerfil ?? RepositorioPerfil();
    _repositorioNotificaciones =
        widget.repositorioNotificaciones ?? RepositorioNotificaciones();
    _repositorioBilletera =
        widget.repositorioBilletera ?? RepositorioBilletera();
    _preferencias = widget.preferencias ?? PreferenciasPrestador();
    _disponibleParaTrabajar = widget.disponibleParaTrabajar;
    _copiarUbicacion();
    _inicializarYCargar();
  }

  Future<void> _inicializarYCargar() async {
    final uid = _uidEfectivo;
    final radioGuardado = await _preferencias.leerRadio(uid);
    final avisosLocales = await _preferencias.leerAvisosCercanosHabilitados(uid);
    if (!mounted || uid != _uidEfectivo) return;
    setState(() {
      _radio = radioGuardado;
      _avisosCercanosHabilitados = avisosLocales;
      if (!_tienePunto && _orden == 'cercanas') {
        _orden = 'recientes';
      }
    });

    if (_sincronizacionHabilitada && uid != null) {
      await _restaurarOReintentarSyncAvisos(uid);
    }

    if (!mounted) return;
    await _cargar();
  }

  Future<void> _restaurarOReintentarSyncAvisos(String uid) async {
    final pendiente = await _preferencias.leerSincronizacionPendiente(uid);
    if (!mounted || uid != _uidEfectivo) return;

    if (pendiente != null) {
      await _sincronizarAvisosCercanos(
        habilitadas: pendiente['habilitadas'] == true,
        latitud: (pendiente['latitud'] as num?)?.toDouble(),
        longitud: (pendiente['longitud'] as num?)?.toDouble(),
        radioKm: (pendiente['radioKm'] as num?)?.toInt() ?? _radio,
        silenciosa: true,
      );
      return;
    }

    if (_avisosCercanosHabilitados == null) {
      try {
        final remotas = await _repositorioNotificaciones
            .obtenerPreferenciasCercanas(silenciosa: true);
        if (!mounted || uid != _uidEfectivo || remotas == null) return;
        final hab = remotas['habilitadas'] == true;
        final radioRemoto = (remotas['radioKm'] as num?)?.toInt();
        if (hab || remotas['ultimaActualizacion'] != null) {
          await _preferencias.guardarAvisosCercanosHabilitados(uid, hab);
          if (radioRemoto != null &&
              PreferenciasPrestador.radiosDisponibles.contains(radioRemoto)) {
            await _preferencias.guardarRadio(uid, radioRemoto);
          }
          if (!mounted || uid != _uidEfectivo) return;
          setState(() {
            _avisosCercanosHabilitados = hab;
            if (radioRemoto != null &&
                PreferenciasPrestador.radiosDisponibles.contains(radioRemoto)) {
              _radio = radioRemoto;
            }
          });
        }
      } catch (_) {
        // Sin conexión: se conservan las preferencias locales.
      }
    }
  }

  Future<bool?> _pedirConfirmacionPrimeraSincronizacion() {
    return showDialog<bool>(
      context: context,
      builder: (dialogo) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Activar avisos de trabajos cercanos',
          style: TextStyle(
            color: ColoresApp.azulTitulo,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          'Usaremos tu ubicación seleccionada y tu radio de búsqueda ($_radio km) '
          'para avisarte cuando se publiquen solicitudes cerca de ti. '
          'Tus coordenadas se mantienen privadas y puedes desactivar los avisos en cualquier momento.',
        ),
        actions: [
          TextButton(
            key: const Key('boton_ahora_no_avisos_cercanos'),
            onPressed: () => Navigator.of(dialogo).pop(false),
            child: const Text('Ahora no'),
          ),
          FilledButton(
            key: const Key('boton_activar_avisos_cercanos'),
            style: FilledButton.styleFrom(
              backgroundColor: ColoresApp.verdeAzulado,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogo).pop(true),
            child: const Text('Activar avisos'),
          ),
        ],
      ),
    );
  }

  Future<void> _sincronizarAvisosTrasCambioUbicacion() async {
    if (!_sincronizacionHabilitada || !_tienePunto) return;
    final uid = _uidEfectivo;
    if (uid == null || uid.isEmpty) return;

    if (_avisosCercanosHabilitados == null) {
      final acepto = await _pedirConfirmacionPrimeraSincronizacion();
      if (!mounted || uid != _uidEfectivo || acepto == null) return;
      await _preferencias.guardarAvisosCercanosHabilitados(uid, acepto);
      setState(() => _avisosCercanosHabilitados = acepto);
      if (acepto) {
        await _sincronizarAvisosCercanos(
          habilitadas: true,
          latitud: _latitud,
          longitud: _longitud,
          radioKm: _radio,
        );
      } else {
        await _sincronizarAvisosCercanos(
          habilitadas: false,
          radioKm: _radio,
          silenciosa: true,
        );
      }
      return;
    }

    if (_avisosCercanosHabilitados == true) {
      await _sincronizarAvisosCercanos(
        habilitadas: true,
        latitud: _latitud,
        longitud: _longitud,
        radioKm: _radio,
      );
    }
  }

  Future<void> _sincronizarAvisosCercanos({
    required bool habilitadas,
    double? latitud,
    double? longitud,
    required int radioKm,
    bool silenciosa = false,
  }) async {
    if (!_sincronizacionHabilitada) return;
    final uid = _uidEfectivo;
    if (uid == null || uid.isEmpty) return;

    final payload = <String, dynamic>{
      'habilitadas': habilitadas,
      'radioKm': radioKm,
      if (habilitadas && latitud != null) 'latitud': latitud,
      if (habilitadas && longitud != null) 'longitud': longitud,
    };
    final firma =
        '$uid|${payload['habilitadas']}|${payload['radioKm']}|${payload['latitud']}|${payload['longitud']}';
    if (firma == _ultimaFirmaSyncAvisos) return;

    final secuencia = ++_secuenciaSyncAvisos;

    try {
      await _repositorioNotificaciones.actualizarPreferenciasCercanas(
        habilitadas: habilitadas,
        latitud: habilitadas ? latitud : null,
        longitud: habilitadas ? longitud : null,
        radioKm: radioKm,
      );

      if (uid != _uidEfectivo || secuencia != _secuenciaSyncAvisos) return;

      _ultimaFirmaSyncAvisos = firma;
      await _preferencias.guardarSincronizacionPendiente(uid, null);
    } catch (_) {
      if (uid != _uidEfectivo) return;
      await _preferencias.guardarSincronizacionPendiente(uid, payload);
      if (mounted && !silenciosa) {
        aviso(
          context,
          'Preferencias guardadas en este dispositivo. Se sincronizarán cuando recuperes la conexión.',
        );
      }
    }
  }

  void _copiarUbicacion() {
    _ciudad = widget.ciudad;
    _sector = widget.sector;
    _latitud = widget.latitud;
    _longitud = widget.longitud;
  }

  @override
  void didUpdateWidget(covariant VistaPrestador oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.disponibleParaTrabajar != widget.disponibleParaTrabajar &&
        !_guardandoDisponibilidad) {
      _disponibleParaTrabajar = widget.disponibleParaTrabajar;
    }

    if (oldWidget.uid != widget.uid) {
      _copiarUbicacion();
      _categoria = 'Todas';
      _orden = 'recientes';
      _busqueda.clear();
      _busquedaAplicada = '';
      _avisosCercanosHabilitados = null;
      _ultimaFirmaSyncAvisos = null;
      _secuenciaSyncAvisos += 1;
      _inicializarYCargar();
      return;
    }

    if (oldWidget.ciudad != widget.ciudad ||
        oldWidget.sector != widget.sector ||
        oldWidget.latitud != widget.latitud ||
        oldWidget.longitud != widget.longitud) {
      final cambioCoordenadas =
          oldWidget.latitud != widget.latitud ||
          oldWidget.longitud != widget.longitud;
      _copiarUbicacion();
      if (!_tienePunto && _orden == 'cercanas') {
        _orden = 'recientes';
      }
      _cargar();
      if (cambioCoordenadas && _tienePunto) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _sincronizarAvisosTrasCambioUbicacion();
          }
        });
      }
    }
  }

  Future<void> _cargar({bool mas = false}) async {
    final version = ++_versionConsulta;
    final textoBusqueda = _busqueda.text.trim();
    final ordenConsulta = (!_tienePunto && _orden == 'cercanas')
        ? 'recientes'
        : _orden;

    setState(() {
      _cargando = true;
      _error = null;
      _orden = ordenConsulta;

      if (!mas) {
        _busquedaAplicada = textoBusqueda;
        _solicitudes.clear();
        _cursor = null;
      }
    });

    try {
      final filtros = <String, String>{
        'ciudad': _ciudad,
        'orden': ordenConsulta,
        if (_categoria != 'Todas') 'categoria': _categoria,
        if (_busquedaAplicada.isNotEmpty) 'busqueda': _busquedaAplicada,
        if (_tienePunto) ...{
          'latitud': _latitud.toString(),
          'longitud': _longitud.toString(),
          'radio': _radio.toString(),
        },
        if (mas && _cursor != null) 'cursor': _cursor!,
      };

      final pagina = await _repositorio.listar(filtros);

      if (!mounted || version != _versionConsulta) return;

      final uid = _uidEfectivo;

      setState(() {
        final ids = _solicitudes.map((s) => s['id']).toSet();

        _solicitudes.addAll(
          pagina.datos.where(
            (s) =>
                (uid == null || s['solicitanteUid'] != uid) && ids.add(s['id']),
          ),
        );

        _cursor = pagina.cursor;
        _cargando = false;
      });

      // Si hubo cambios de avisos pendientes sin conexión, reintentarlos al recuperar conectividad.
      if (_sincronizacionHabilitada && uid != null) {
        final pendiente = await _preferencias.leerSincronizacionPendiente(uid);
        if (pendiente != null && mounted && uid == _uidEfectivo) {
          await _sincronizarAvisosCercanos(
            habilitadas: pendiente['habilitadas'] == true,
            latitud: (pendiente['latitud'] as num?)?.toDouble(),
            longitud: (pendiente['longitud'] as num?)?.toDouble(),
            radioKm: (pendiente['radioKm'] as num?)?.toInt() ?? _radio,
            silenciosa: true,
          );
        }
      }
    } catch (error) {
      if (!mounted || version != _versionConsulta) return;

      setState(() {
        _error = _mensajeError(error);
        _cargando = false;
      });
    }
  }

  String _mensajeError(Object error) {
    return error.toString().replaceFirst('Exception: ', '');
  }

  Future<void> _cambiarDisponibilidad(bool nuevoValor) async {
    if (_guardandoDisponibilidad || nuevoValor == _disponibleParaTrabajar) {
      return;
    }

    final anterior = _disponibleParaTrabajar;
    setState(() {
      _disponibleParaTrabajar = nuevoValor;
      _guardandoDisponibilidad = true;
    });

    try {
      await _repositorioPerfil.actualizarCampos({
        'disponibleParaTrabajar': nuevoValor,
      });

      if (!mounted) return;

      widget.alCambiarDisponibilidad?.call(nuevoValor);
      aviso(
        context,
        nuevoValor
            ? 'Ahora estás disponible para trabajar.'
            : 'Estado cambiado a no disponible. Podrás seguir gestionando tus servicios activos.',
      );
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _disponibleParaTrabajar = anterior;
      });
      aviso(
        context,
        'No se pudo actualizar tu disponibilidad. ${_mensajeError(error)}',
      );
    } finally {
      if (mounted) {
        setState(() {
          _guardandoDisponibilidad = false;
        });
      }
    }
  }

  /// Abre el selector unificado de ubicación (delegando a PantallaInicio).
  Future<void> _solicitarCambioUbicacion() async {
    if (widget.alCambiarUbicacion != null) {
      await widget.alCambiarUbicacion!();
      return;
    }

    // Respaldo solo cuando VistaPrestador se instancia aislada (p. ej. en pruebas).
    final uid = _uidEfectivo;
    final resultado = await Navigator.of(context).push<Map<String, String>>(
      MaterialPageRoute(
        builder: (_) => PantallaElegirUbicacion(
          ciudad: _ciudad,
          sector: _sector,
          latitud: _latitud,
          longitud: _longitud,
        ),
      ),
    );

    if (resultado == null || !mounted || uid != _uidEfectivo) return;

    final latitud = double.tryParse(resultado['latitud'] ?? '');
    final longitud = double.tryParse(resultado['longitud'] ?? '');
    final ciudad = resultado['ciudad']?.trim() ?? '';

    if (!MapaSolicitudesPrestador.coordenadasValidas(latitud, longitud) || ciudad.isEmpty) {
      aviso(context, 'Selecciona un punto y una ciudad.');
      return;
    }

    await _preferencias.guardarUbicacion(uid, resultado);
    if (!mounted || uid != _uidEfectivo) return;

    setState(() {
      _ciudad = ciudad;
      _sector = resultado['sector']?.trim() ?? '';
      _latitud = latitud;
      _longitud = longitud;
    });

    await _cargar();
  }

  Future<void> _abrirPanelFiltros() async {
    if (_bloqueada) return;

    final resultado = await mostrarPanelFiltrosPrestador(
      context: context,
      categorias: _categorias,
      opcionesOrden: _opcionesOrden,
      categoriaInicial: _categoria,
      radioInicial: _radio,
      ordenInicial: _orden,
      tienePunto: _tienePunto,
      avisosCercanosInicial: _sincronizacionHabilitada
          ? (_avisosCercanosHabilitados ?? false)
          : null,
    );

    if (resultado == null || !mounted) return;

    if (resultado.solicitarUbicacion) {
      await _solicitarCambioUbicacion();
      return;
    }

    final nuevoOrden = (!_tienePunto && resultado.orden == 'cercanas')
        ? 'recientes'
        : resultado.orden;
    final nuevoRadio = _tienePunto ? resultado.radio : _radio;
    final nuevoAvisos = resultado.avisosCercanosHabilitados;

    final cambioCategoria = resultado.categoria != _categoria;
    final cambioRadio = nuevoRadio != _radio;
    final cambioOrden = nuevoOrden != _orden;
    final cambioAvisos =
        _sincronizacionHabilitada &&
        nuevoAvisos != null &&
        nuevoAvisos != (_avisosCercanosHabilitados ?? false);

    if (!cambioCategoria && !cambioRadio && !cambioOrden && !cambioAvisos) {
      return;
    }

    setState(() {
      _categoria = resultado.categoria;
      _radio = nuevoRadio;
      _orden = nuevoOrden;
      if (cambioAvisos) {
        _avisosCercanosHabilitados = nuevoAvisos;
      }
    });

    if (cambioRadio) {
      await _preferencias.guardarRadio(_uidEfectivo, nuevoRadio);
      if (!mounted) return;
    }

    if (cambioAvisos) {
      await _preferencias.guardarAvisosCercanosHabilitados(
        _uidEfectivo,
        nuevoAvisos,
      );
      if (!mounted) return;
      await _sincronizarAvisosCercanos(
        habilitadas: nuevoAvisos,
        latitud: nuevoAvisos ? _latitud : null,
        longitud: nuevoAvisos ? _longitud : null,
        radioKm: nuevoRadio,
      );
    } else if (cambioRadio &&
        _avisosCercanosHabilitados == true &&
        _tienePunto) {
      await _sincronizarAvisosCercanos(
        habilitadas: true,
        latitud: _latitud,
        longitud: _longitud,
        radioKm: nuevoRadio,
      );
    }

    if (!mounted) return;
    if (cambioCategoria || cambioRadio || cambioOrden) {
      await _cargar();
    }
  }

  Future<void> _quitarCategoria() async {
    if (_bloqueada || _categoria == 'Todas') return;
    setState(() => _categoria = 'Todas');
    await _cargar();
  }

  Future<void> _quitarOrden() async {
    if (_bloqueada || _orden == 'recientes') return;
    setState(() => _orden = 'recientes');
    await _cargar();
  }

  Future<void> _quitarBusqueda() async {
    if (_bloqueada) return;
    setState(() {
      _busqueda.clear();
      _busquedaAplicada = '';
    });
    await _cargar();
  }

  String _fecha(dynamic valor) {
    final fecha = DateTime.tryParse('$valor')?.toLocal();

    if (fecha == null) return 'Sin fecha';

    String dos(int numero) => numero.toString().padLeft(2, '0');

    return '${dos(fecha.day)}/${dos(fecha.month)}/${fecha.year} '
        '${dos(fecha.hour)}:${dos(fecha.minute)}';
  }

  Future<void> _verPerfil(Map<String, dynamic> solicitud) async {
    if (_ocupada) return;

    final uid = solicitud['solicitanteUid']?.toString().trim();

    if (uid == null || uid.isEmpty) {
      aviso(context, 'No se encontró el solicitante.');
      return;
    }

    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PantallaPerfilPrestador(
          uidPrestador: uid,
          rol: RolPerfilPublico.solicitante,
          repositorio: _repositorio,
        ),
      ),
    );
  }

  Future<void> _aceptar(Map<String, dynamic> solicitud) async {
    if (_bloqueada) return;

    if (!_disponibleParaTrabajar) {
      aviso(
        context,
        'Activa "Disponible para trabajar" para aceptar nuevas solicitudes.',
      );
      return;
    }

    setState(() {
      _ocupada = true;
    });

    try {
      // Consulta el saldo y la comisión vigente del backend antes de confirmar.
      num porcentajeVigente = EstadoSaldoHelpi.instancia.comisionPorcentaje;
      int? saldoDisponible = EstadoSaldoHelpi.instancia.saldoCentavos;

      Future<void> cargarResumenBilletera() async {
        if (widget.repositorioBilletera == null && Firebase.apps.isEmpty) {
          return;
        }
        try {
          final billetera = await _repositorioBilletera.obtener(
            silenciosa: true,
          );
          EstadoSaldoHelpi.instancia.actualizarDesdeDatos(billetera);
          final p = billetera['comisionPorcentaje'];
          if (p is num) porcentajeVigente = p;
          final s = billetera['disponibleCentavos'];
          if (s is num) saldoDisponible = s.toInt();
        } catch (_) {
          // Si no se puede consultar antes, el backend valida igualmente al aceptar.
        }
      }

      await cargarResumenBilletera();
      if (!mounted) return;

      while (true) {
        final montoCentavos = (solicitud['montoCentavos'] as num?)?.toInt() ?? 0;
        final comision = RepositorioBilletera.comision(
          montoCentavos,
          porcentaje: porcentajeVigente,
        );
        final gananciaNeta = montoCentavos - comision;
        final saldoDespues = saldoDisponible != null
            ? saldoDisponible! - comision
            : null;
        final textoPorcentaje = RepositorioBilletera.formatearPorcentaje(
          porcentajeVigente,
        );

        final lineas = <String>[
          '${solicitud['titulo']}',
          'Fecha: ${_fecha(solicitud['fechaServicio'])}',
          '',
          'Valor del servicio: ${RepositorioBilletera.dolares(montoCentavos)}',
          'Comisión Helpi ($textoPorcentaje): ${RepositorioBilletera.dolares(comision)}',
          'Ganancia neta estimada: ${RepositorioBilletera.dolares(gananciaNeta)}',
          if (saldoDisponible != null)
            'Saldo disponible: ${RepositorioBilletera.dolares(saldoDisponible)}',
          if (saldoDespues != null)
            'Saldo después de aceptar: ${RepositorioBilletera.dolares(saldoDespues)}',
          '',
          'La comisión se retiene al aceptar, se descuenta al completar y se devuelve si se cancela.',
        ];

        if (!mounted) return;
        final confirmar = await showDialog<bool>(
          context: context,
          builder: (dialogo) => AlertDialog(
            title: const Text('Aceptar solicitud'),
            content: Text(lineas.join('\n')),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogo, false),
                child: const Text('Volver'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogo, true),
                child: const Text('Aceptar servicio'),
              ),
            ],
          ),
        );

        if (confirmar != true || !mounted) return;

        try {
          // El servidor calcula y valida la comisión vigente y el saldo.
          await _repositorio.accion(
            solicitud['id'].toString(),
            'aceptar',
            datos: {'comisionPorcentajeEsperado': porcentajeVigente},
          );
          break;
        } on ErrorApiHelpi catch (error) {
          if (error.codigoEstado == 409 &&
              error.codigoError == 'COMISION_ACTUALIZADA') {
            if (!mounted) return;
            aviso(context, error.mensaje);
            await cargarResumenBilletera();
            if (!mounted) return;
            continue;
          }
          rethrow;
        }
      }

      if (!mounted) return;

      EstadoSaldoHelpi.instancia.notificarCambio();
      aviso(
        context,
        'Servicio aceptado. Puedes verlo en Mis servicios como prestador.',
      );

      await _cargar();
    } catch (error) {
      if (!mounted) return;

      // Sin saldo suficiente: ofrece ir a recargar.
      if (error is ErrorApiHelpi && error.codigoEstado == 402) {
        final recargar = await showDialog<bool>(
          context: context,
          builder: (dialogo) => AlertDialog(
            icon: const Icon(
              Icons.account_balance_wallet_outlined,
              color: ColoresApp.coral,
              size: 40,
            ),
            title: const Text('Saldo insuficiente'),
            content: Text(error.mensaje),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogo, false),
                child: const Text('Ahora no'),
              ),
              FilledButton.icon(
                onPressed: () => Navigator.pop(dialogo, true),
                icon: const Icon(Icons.add_card),
                label: const Text('Recargar saldo'),
              ),
            ],
          ),
        );

        if (recargar == true && mounted) {
          await Navigator.of(context).push<void>(
            MaterialPageRoute<void>(builder: (_) => const PantallaBilletera()),
          );
        }
        return;
      }

      aviso(context, _mensajeError(error));

      final falloConexion = error is ErrorApiHelpi && error.esErrorConexion;
      if (!falloConexion) {
        // Actualiza por si otra persona ya aceptó la solicitud.
        await _cargar();
      }
    } finally {
      if (mounted) {
        setState(() {
          _ocupada = false;
        });
      }
    }
  }

  Future<void> _ocultar(Map<String, dynamic> solicitud) async {
    if (_bloqueada) return;

    setState(() {
      _ocupada = true;
    });

    try {
      await _repositorio.accion(solicitud['id'].toString(), 'ocultar');

      if (!mounted) return;

      setState(() {
        _solicitudes.removeWhere((s) => s['id'] == solicitud['id']);
      });

      aviso(context, 'Solicitud ocultada de tu búsqueda.');
    } catch (error) {
      if (mounted) aviso(context, _mensajeError(error));
    } finally {
      if (mounted) {
        setState(() {
          _ocupada = false;
        });
      }
    }
  }

  void _verDetalle(Map<String, dynamic> solicitud) {
    final punto = RutasMapa.coordenadas(solicitud['ubicacion']);

    mostrarDetalleSolicitudDisponible(
      context,
      solicitud: solicitud,
      disponibleParaTrabajar: _disponibleParaTrabajar,
      bloqueada: _bloqueada,
      alAceptar: () => _aceptar(solicitud),
      alVerSolicitante: () => _verPerfil(solicitud),
      alComoLlegar: punto == null
          ? null
          : () => RutasMapa.abrirComoLlegar(context, solicitud),
    );
  }

  Widget _banner() {
    return BannerBienvenidaHelpi(
      nombre: widget.nombre,
      subtitulo: 'Encuentra oportunidades de trabajo cerca de ti.',
      mostrarDisponibilidad: true,
      disponibleParaTrabajar: _disponibleParaTrabajar,
      guardandoDisponibilidad: _guardandoDisponibilidad,
      alCambiarDisponibilidad: _cambiarDisponibilidad,
    );
  }

  String _textoContador(int total) {
    if (_cursor != null) {
      return 'Solicitudes ($total+)';
    }
    return 'Solicitudes ($total)';
  }

  Widget _barraResumenPrestador(int totalCargadas) {
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // Radio actual (abre el selector de filtros o ubicación)
        Material(
          color: ColoresApp.blanco,
          shape: const StadiumBorder(
            side: BorderSide(color: ColoresApp.bordeSuave),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('boton_radio_rapido_prestador'),
            onTap: _bloqueada
                ? null
                : (_tienePunto ? _abrirPanelFiltros : _solicitarCambioUbicacion),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 16,
                    color: ColoresApp.turquesaPrincipal,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _tienePunto ? '$_radio km' : 'Sin ubicación',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: ColoresApp.azulMarino,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Acción de actualizar
        TextButton.icon(
          key: const Key('boton_actualizar_solicitudes'),
          style: TextButton.styleFrom(
            foregroundColor: ColoresApp.turquesaPrincipal,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: const Size(0, 36),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          onPressed: _bloqueada ? null : () => _cargar(),
          icon: const Icon(Icons.refresh_rounded, size: 17),
          label: const Text('Actualizar'),
        ),

        // Contador real de solicitudes cargadas
        Text(
          _textoContador(totalCargadas),
          key: const Key('contador_solicitudes_prestador'),
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: ColoresApp.textoSecundario,
          ),
        ),
      ],
    );
  }

  Widget _avisoSinUbicacion() {
    return Container(
      key: const Key('aviso_sin_ubicacion_prestador'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: ColoresApp.verdeMenta.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ColoresApp.bordeSuave),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.location_on_outlined,
            size: 18,
            color: ColoresApp.verdeAzulado,
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Selecciona tu ubicación para buscar por distancia.',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: ColoresApp.azulTitulo,
              ),
            ),
          ),
          const SizedBox(width: 4),
          TextButton(
            key: const Key('boton_ubicar_desde_aviso'),
            style: TextButton.styleFrom(
              foregroundColor: ColoresApp.turquesaOscuro,
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              textStyle: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            onPressed: _bloqueada ? null : _solicitarCambioUbicacion,
            child: const Text('Seleccionar'),
          ),
        ],
      ),
    );
  }

  Widget _chipsFiltrosActivos() {
    final chips = <Widget>[];

    if (_categoria != 'Todas') {
      chips.add(
        _ChipFiltroActivo(
          key: const Key('chip_filtro_categoria'),
          etiqueta: _categoria,
          colorTexto: ColoresApp.negroDestacado,
          alEliminar: _bloqueada ? null : _quitarCategoria,
        ),
      );
    }

    if (_orden != 'recientes') {
      chips.add(
        _ChipFiltroActivo(
          key: const Key('chip_filtro_orden'),
          etiqueta: _etiquetaOrdenActual,
          colorTexto: ColoresApp.turquesaOscuro,
          alEliminar: _bloqueada ? null : _quitarOrden,
        ),
      );
    }

    if (_busquedaAplicada.isNotEmpty) {
      chips.add(
        _ChipFiltroActivo(
          key: const Key('chip_filtro_busqueda'),
          etiqueta: '"$_busquedaAplicada"',
          colorTexto: ColoresApp.turquesaOscuro,
          alEliminar: _bloqueada ? null : _quitarBusqueda,
        ),
      );
    }

    if (chips.isEmpty) return const SizedBox.shrink();

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < chips.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            chips[i],
          ],
        ],
      ),
    );
  }

  Widget _mapa(List<Map<String, dynamic>> resultados) {
    return MapaSolicitudesPrestador(
      solicitudes: resultados,
      radioKm: _radio,
      latitud: _latitud,
      longitud: _longitud,
      bloqueada: _bloqueada,
      tileProvider: widget.tileProviderMapa,
      forzarErrorMapa: widget.forzarErrorMapa,
      alVerDetalle: _verDetalle,
      alVolverALista: () {
        if (mounted) {
          setState(() => _mostrarMapa = false);
        }
      },
      alSeleccionarUbicacion: _solicitarCambioUbicacion,
    );
  }

  Widget _estadoError() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ColoresApp.blanco,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFAD1C8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.cloud_off_rounded, color: ColoresApp.coral, size: 22),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'No pudimos cargar las solicitudes.',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: ColoresApp.azulTitulo,
                  ),
                ),
              ),
            ],
          ),
          if (_error != null && _error!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              _error!,
              style: const TextStyle(
                fontSize: 13,
                color: ColoresApp.grisDescripcion,
              ),
            ),
          ],
          const SizedBox(height: 10),
          FilledButton.tonalIcon(
            onPressed: _bloqueada
                ? null
                : () => _cargar(mas: _solicitudes.isNotEmpty),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Reintentar'),
          ),
        ],
      ),
    );
  }

  String _descripcionEstadoVacio() {
    if (!_tienePunto) {
      return 'Selecciona una ubicación para buscar solicitudes cercanas.';
    }
    if (_tieneFiltrosActivos) {
      return 'Prueba ajustando o limpiando los filtros activos.';
    }
    final radioMaximo = PreferenciasPrestador.radiosDisponibles.last;
    if (_radio >= radioMaximo) {
      return 'Por ahora no hay servicios publicados en tu zona.';
    }
    return 'Prueba ampliando el radio de búsqueda.';
  }

  Widget _estadoVacio() {
    return Container(
      key: const Key('estado_vacio_prestador'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: ColoresApp.blanco,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ColoresApp.bordeSuave),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: ColoresApp.verdeMenta,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.search_off_rounded,
              color: ColoresApp.turquesaPrincipal,
              size: 20,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'No hay solicitudes disponibles',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: ColoresApp.azulMarino,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _descripcionEstadoVacio(),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: ColoresApp.textoSecundario,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirTarjetaSolicitud(Map<String, dynamic> solicitud) {
    final punto = RutasMapa.coordenadas(solicitud['ubicacion']);
    return TarjetaSolicitudDisponible(
      solicitud: solicitud,
      bloqueada: _bloqueada,
      disponibleParaTrabajar: _disponibleParaTrabajar,
      alVerDetalle: () => _verDetalle(solicitud),
      alAceptar: () => _aceptar(solicitud),
      alVerSolicitante: () => _verPerfil(solicitud),
      alOcultar: () => _ocultar(solicitud),
      alComoLlegar: punto == null
          ? null
          : () => RutasMapa.abrirComoLlegar(context, solicitud),
    );
  }

  @override
  void dispose() {
    _versionConsulta++;
    _busqueda.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final resultados = _solicitudes;
    final chipsActivos = _chipsFiltrosActivos();
    final tieneChips = chipsActivos is! SizedBox;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _anchoMaximoContenido),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Banner de bienvenida con disponibilidad integrada
            _banner(),

            // 2. Aviso temporal de ubicación solo si faltan coordenadas
            if (!_tienePunto) ...[
              const SizedBox(height: 10),
              _avisoSinUbicacion(),
            ],

            const SizedBox(height: 14),

            // 3. Primera fila de controles: Buscar servicios + Filtros + Lista/Mapa
            BuscadorSolicitudes(
              controlador: _busqueda,
              bloqueada: _bloqueada,
              cantidadFiltrosActivos: _cantidadFiltrosPanelActivos,
              alCambiarTexto: (_) => setState(() {}),
              alBuscar: () => _cargar(),
              alLimpiarTexto: _quitarBusqueda,
              alAbrirFiltros: _abrirPanelFiltros,
              mostrarMapa: _mostrarMapa,
              alCambiarVista: (verMapa) {
                setState(() => _mostrarMapa = verMapa);
              },
            ),

            const SizedBox(height: 10),

            // 4. Segunda fila: Radio + Actualizar + Contador real
            _barraResumenPrestador(resultados.length),

            // 5. Etiquetas de filtros activos (si existen)
            if (tieneChips) ...[const SizedBox(height: 10), chipsActivos],

            const SizedBox(height: 12),

            if (_ocupada) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: const LinearProgressIndicator(minHeight: 3),
              ),
              const SizedBox(height: 12),
            ],

            if (_error != null) ...[
              _estadoError(),
              const SizedBox(height: 12),
            ],

            // 6. Mapa o listado responsive de tarjetas de solicitudes
            if (_mostrarMapa) ...[
              _mapa(resultados),
              const SizedBox(height: 14),
            ] else ...[
              if (!_cargando && _error == null && resultados.isEmpty)
                _estadoVacio(),
              if (resultados.isNotEmpty)
                LayoutBuilder(
                  builder: (_, espacioTarjetas) {
                    final dosColumnas = espacioTarjetas.maxWidth >= 720;
                    if (!dosColumnas) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final solicitud in resultados)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _construirTarjetaSolicitud(solicitud),
                            ),
                        ],
                      );
                    }

                    final filas = <List<Map<String, dynamic>>>[];
                    for (var i = 0; i < resultados.length; i += 2) {
                      final fin = (i + 2).clamp(0, resultados.length);
                      filas.add(resultados.sublist(i, fin));
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final fila in filas)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: _construirTarjetaSolicitud(fila[0]),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: fila.length > 1
                                      ? _construirTarjetaSolicitud(fila[1])
                                      : const SizedBox.shrink(),
                                ),
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                ),
            ],

            if (_cargando)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),

            if (_cursor != null && _error == null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                    foregroundColor: ColoresApp.turquesaOscuro,
                    side: const BorderSide(color: ColoresApp.verdeAzulado),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _bloqueada ? null : () => _cargar(mas: true),
                  icon: const Icon(Icons.expand_more_rounded),
                  label: const Text('Cargar más solicitudes'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ChipFiltroActivo extends StatelessWidget {
  const _ChipFiltroActivo({
    super.key,
    required this.etiqueta,
    required this.colorTexto,
    this.alEliminar,
  });

  final String etiqueta;
  final Color colorTexto;
  final VoidCallback? alEliminar;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(12, 6, alEliminar != null ? 6 : 12, 6),
      decoration: BoxDecoration(
        color: ColoresApp.verdeMenta,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            etiqueta,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: colorTexto,
            ),
          ),
          if (alEliminar != null) ...[
            const SizedBox(width: 4),
            Semantics(
              button: true,
              label: 'Quitar filtro $etiqueta',
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: alEliminar,
                child: const Padding(
                  padding: EdgeInsets.all(2),
                  child: Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: ColoresApp.turquesaOscuro,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

import 'dart:async';
import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../../../nucleo/componentes/componentes_helpi.dart';
import '../../../nucleo/servicios/catalogo_categorias.dart';
import '../../../nucleo/servicios/cliente_api.dart';
import '../../../nucleo/tema/colores_app.dart';
import '../../inicio/presentacion/pantalla_elegir_ubicacion.dart';
import '../datos/repositorio_borrador_solicitud.dart';
import '../datos/repositorio_solicitudes.dart';
import '../modelos/borrador_solicitud.dart';
import 'componentes/dialogo_recuperar_borrador.dart';

enum ModoFormularioSolicitud { crear, editar, duplicar }

enum _EstadoGuardadoBorrador { oculto, guardando, guardado, error, sinConexion }

class PantallaSolicitud extends StatefulWidget {
  const PantallaSolicitud({
    super.key,
    this.modo = ModoFormularioSolicitud.crear,
    this.solicitudInicial,
    this.categoriaInicial,
    this.repositorio,
    this.repositorioBorrador,
    this.obtenerUidActual,
    this.debounceGuardado = const Duration(milliseconds: 700),
    this.reloj,
    this.selectorUbicacionPrueba,
  });

  final ModoFormularioSolicitud modo;
  final Map<String, dynamic>? solicitudInicial;
  final String? categoriaInicial;
  final RepositorioSolicitudes? repositorio;
  final RepositorioBorradorSolicitud? repositorioBorrador;
  final String? Function()? obtenerUidActual;
  final Duration debounceGuardado;
  final DateTime Function()? reloj;
  final Future<Map<String, String>?> Function()? selectorUbicacionPrueba;

  @override
  State<PantallaSolicitud> createState() => _EstadoPantallaSolicitud();
}

class _EstadoPantallaSolicitud extends State<PantallaSolicitud>
    with WidgetsBindingObserver {
  final _formulario = GlobalKey<FormState>();
  late final RepositorioSolicitudes _repositorio;
  late final RepositorioBorradorSolicitud _repoBorrador;

  final _titulo = TextEditingController();
  final _descripcion = TextEditingController();
  final _horario = TextEditingController();
  final _monto = TextEditingController();

  static List<String> get _categorias => CatalogoCategorias.lista;

  String _categoria = CatalogoCategorias.lista.first;
  bool _categoriaModificada = false;
  bool _categoriaNoDisponible = false;
  String _ciudad = '';
  String _sector = '';

  double? _latitud;
  double? _longitud;
  DateTime? _fechaServicio;

  // Valores iniciales para detectar cambios sin guardar
  String _tituloInicial = '';
  String _descripcionInicial = '';
  String _categoriaInicial = CatalogoCategorias.lista.first;
  String _horarioInicial = '';
  String _montoInicial = '';
  String _ciudadInicial = '';
  String _sectorInicial = '';
  double? _latitudInicial;
  double? _longitudInicial;
  DateTime? _fechaInicial;

  late String _claveIdempotencia;
  bool _fechaOriginalVencida = false;
  bool _coordenadasInvalidasRecuperadas = false;
  bool _guardando = false;

  // Gestión de borrador local (exclusiva del modo creación)
  Timer? _temporizadorBorrador;
  String? _uidPropietario;
  int _secuenciaEscritura = 0;
  bool _restaurandoBorrador = false;
  bool _borradorBloqueadoPorAccion = false;
  bool _borradorExistenteSinRestaurar = false;
  bool _hayBorradorPersistido = false;
  String? _ultimaFirmaGuardada;
  _EstadoGuardadoBorrador _estadoBorrador = _EstadoGuardadoBorrador.oculto;

  bool get _esCreacion => widget.modo == ModoFormularioSolicitud.crear;
  bool get _esEdicion => widget.modo == ModoFormularioSolicitud.editar;
  bool get _esDuplicacion => widget.modo == ModoFormularioSolicitud.duplicar;

  DateTime _ahora() => widget.reloj?.call() ?? DateTime.now();

  String? _resolverUidActual() {
    if (widget.obtenerUidActual != null) {
      final uid = widget.obtenerUidActual!()?.trim();
      return (uid != null && uid.isNotEmpty) ? uid : null;
    }
    try {
      if (Firebase.apps.isEmpty) return null;
      final uid = FirebaseAuth.instance.currentUser?.uid.trim();
      return (uid != null && uid.isNotEmpty) ? uid : null;
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _repositorio = widget.repositorio ?? RepositorioSolicitudes();
    _repoBorrador = widget.repositorioBorrador ?? RepositorioBorradorSolicitud();
    _claveIdempotencia = _generarClaveIdempotencia();
    _uidPropietario = _resolverUidActual();
    _precargarDatos();

    if (_esCreacion) {
      _titulo.addListener(_alCambiarCampoTexto);
      _descripcion.addListener(_alCambiarCampoTexto);
      _horario.addListener(_alCambiarCampoTexto);
      _monto.addListener(_alCambiarCampoTexto);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _inicializarBorradorSiCorresponde();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_esCreacion) return;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      _guardarBorradorAhora(motivoInmediato: true);
    }
  }

  String _generarClaveIdempotencia() {
    final random = Random();
    final bytes = List<int>.generate(12, (_) => random.nextInt(36));
    final sufijo = bytes.map((v) => v.toRadixString(36)).join();
    return 'op_${_ahora().millisecondsSinceEpoch}_$sufijo';
  }

  void _precargarDatos() {
    final inicial = widget.solicitudInicial;

    if (inicial == null) {
      if (widget.categoriaInicial != null &&
          _categorias.contains(widget.categoriaInicial)) {
        _categoria = widget.categoriaInicial!;
        _categoriaInicial = _categoria;
      }
      return;
    }

    _titulo.text = (inicial['titulo'] ?? '').toString().trim();
    _descripcion.text = (inicial['descripcion'] ?? '').toString().trim();
    _horario.text = (inicial['horario'] ?? '').toString().trim();

    final cat = (inicial['categoria'] ?? '').toString().trim();
    if (cat.isNotEmpty) {
      _categoria = cat;
      _categoriaInicial = cat;
    }

    final centavos = inicial['montoCentavos'];
    if (centavos is num && centavos > 0) {
      final valorUsd = centavos / 100;
      _monto.text = (centavos % 100 == 0)
          ? valorUsd.toInt().toString()
          : valorUsd.toStringAsFixed(2);
    }

    _ciudad = (inicial['ciudad'] ?? '').toString().trim();
    _sector = (inicial['sector'] ?? '').toString().trim();

    final ubicacion = inicial['ubicacion'];
    if (ubicacion is Map) {
      final lat = ubicacion['latitud'];
      final lng = ubicacion['longitud'];
      if (lat is num) _latitud = lat.toDouble();
      if (lng is num) _longitud = lng.toDouble();
    }

    final fechaParseada = DateTime.tryParse(
      (inicial['fechaServicio'] ?? '').toString(),
    )?.toLocal();

    if (fechaParseada != null) {
      if (_esDuplicacion && !fechaParseada.isAfter(_ahora())) {
        // En duplicación no se reutiliza automáticamente una fecha vencida
        _fechaServicio = null;
        _fechaOriginalVencida = true;
      } else {
        _fechaServicio = fechaParseada;
      }
    }

    _tituloInicial = _titulo.text;
    _descripcionInicial = _descripcion.text;
    _categoriaInicial = _categoria;
    _horarioInicial = _horario.text;
    _montoInicial = _monto.text;
    _ciudadInicial = _ciudad;
    _sectorInicial = _sector;
    _latitudInicial = _latitud;
    _longitudInicial = _longitud;
    _fechaInicial = _fechaServicio;
  }

  Future<void> _inicializarBorradorSiCorresponde() async {
    final uid = _uidPropietario;
    if (uid == null || uid.isEmpty) return;

    // En edición nunca se interfiere con el borrador de creación.
    if (_esEdicion) return;

    // En duplicación, si ya existe un borrador de creación, se informa y confirma
    // sin sobrescribirlo silenciosamente.
    if (_esDuplicacion) {
      final existente = await _repoBorrador.obtenerBorrador(uid);
      if (!mounted || existente == null) return;
      final continuar = await mostrarDialogoConflictoDuplicacionBorrador(
        context,
        existente,
      );
      if (!continuar && mounted) {
        Navigator.of(context).pop(false);
      }
      return;
    }

    // En creación: consultar borrador local (sin bloquear por red).
    final lectura = await _repoBorrador.leerBorradorConEstado(uid);
    if (!mounted) return;

    if (lectura.estado == EstadoLecturaBorrador.danado) {
      final eliminar = await mostrarDialogoBorradorDanado(context);
      if (eliminar) {
        await _repoBorrador.eliminarBorrador(uid);
      }
      return;
    }

    final borrador = lectura.borrador;
    if (lectura.estado != EstadoLecturaBorrador.valido || borrador == null) {
      return;
    }

    final accion = await mostrarPanelRecuperarBorrador(
      context: context,
      borrador: borrador,
      ahora: _ahora(),
    );
    if (!mounted) return;

    if (accion == AccionRecuperarBorrador.continuar) {
      _aplicarBorradorRecuperado(borrador);
    } else if (accion == AccionRecuperarBorrador.descartar) {
      final confirmar = await mostrarDialogoConfirmarDescarteBorrador(context);
      if (!mounted) return;
      if (confirmar) {
        await _descartarBorradorConfirmado();
      } else {
        setState(() {
          _borradorExistenteSinRestaurar = true;
          _hayBorradorPersistido = true;
        });
      }
    } else {
      // Cerró sin elegir: conservar borrador sin sobrescribirlo con un formulario vacío.
      setState(() {
        _borradorExistenteSinRestaurar = true;
        _hayBorradorPersistido = true;
      });
    }
  }

  void _aplicarBorradorRecuperado(BorradorSolicitud borrador) {
    _restaurandoBorrador = true;
    try {
      _titulo.text = borrador.titulo;
      _descripcion.text = borrador.descripcion;
      _horario.text = borrador.horario;
      _monto.text = borrador.montoTexto;

      var fechaVencida = false;
      final fechaRec = borrador.fechaServicioLocal;
      if (fechaRec != null) {
        if (!fechaRec.isAfter(_ahora())) {
          _fechaServicio = null;
          fechaVencida = true;
        } else {
          _fechaServicio = fechaRec;
        }
      } else {
        _fechaServicio = null;
      }

      var categoriaInvalida = false;
      final catRec = borrador.categoria.trim();
      if (catRec.isNotEmpty) {
        if (_categorias.contains(catRec)) {
          _categoria = catRec;
          _categoriaModificada = borrador.categoriaModificada;
        } else {
          _categoria = _categorias.first;
          _categoriaModificada = false;
          categoriaInvalida = true;
        }
      }

      _ciudad = borrador.ciudad;
      _sector = borrador.sector;

      var coordsInvalidas = false;
      if (borrador.coordenadasValidas) {
        _latitud = borrador.latitud;
        _longitud = borrador.longitud;
      } else {
        _latitud = null;
        _longitud = null;
        coordsInvalidas = borrador.tieneCoordenadasIncompletasOInvalidas;
      }

      if (borrador.claveIdempotencia != null &&
          borrador.claveIdempotencia!.trim().isNotEmpty) {
        _claveIdempotencia = borrador.claveIdempotencia!.trim();
      }

      _borradorBloqueadoPorAccion = false;
      _borradorExistenteSinRestaurar = false;
      _hayBorradorPersistido = true;
      _ultimaFirmaGuardada = _construirBorradorActual(borrador.uid).firmaContenido();

      setState(() {
        _fechaOriginalVencida = fechaVencida;
        _categoriaNoDisponible = categoriaInvalida;
        _coordenadasInvalidasRecuperadas = coordsInvalidas;
        _estadoBorrador = _EstadoGuardadoBorrador.guardado;
      });
    } finally {
      _restaurandoBorrador = false;
    }
  }

  BorradorSolicitud _construirBorradorActual(String uid) {
    final montoParsed = _intentarMontoCentavos();
    return BorradorSolicitud(
      uid: uid,
      titulo: _titulo.text,
      descripcion: _descripcion.text,
      categoria: _categoria,
      categoriaModificada: _categoriaModificada,
      fechaServicioIso: _fechaServicio?.toUtc().toIso8601String(),
      horario: _horario.text,
      montoTexto: _monto.text,
      montoCentavos: montoParsed,
      ciudad: _ciudad,
      sector: _sector,
      latitud: _latitud,
      longitud: _longitud,
      claveIdempotencia: _claveIdempotencia,
      ultimaModificacion: _ahora(),
    );
  }

  int? _intentarMontoCentavos() {
    final texto = _monto.text.trim().replaceAll(',', '.');
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(texto)) return null;
    final partes = texto.split('.');
    final enteros = int.tryParse(partes[0]);
    if (enteros == null) return null;
    final decimales = partes.length == 2
        ? (int.tryParse(partes[1].padRight(2, '0')) ?? 0)
        : 0;
    return enteros * 100 + decimales;
  }

  void _alCambiarCampoTexto() {
    if (!_esCreacion || _restaurandoBorrador || _guardando) return;
    _borradorBloqueadoPorAccion = false;
    _borradorExistenteSinRestaurar = false;
    _programarGuardadoBorrador();
  }

  void _programarGuardadoBorrador() {
    if (!_esCreacion || _restaurandoBorrador || _borradorBloqueadoPorAccion) {
      return;
    }
    final uid = _uidPropietario;
    if (uid == null || uid.isEmpty) return;

    final borrador = _construirBorradorActual(uid);
    if (!borrador.tieneContenido) {
      _temporizadorBorrador?.cancel();
      return;
    }

    _temporizadorBorrador?.cancel();
    _temporizadorBorrador = Timer(widget.debounceGuardado, () {
      _guardarBorradorAhora();
    });
  }

  Future<bool> _guardarBorradorAhora({
    bool motivoInmediato = false,
    bool esModoSinConexion = false,
  }) async {
    if (!_esCreacion || _restaurandoBorrador || _borradorBloqueadoPorAccion) {
      return false;
    }
    _temporizadorBorrador?.cancel();

    final uidPropietario = _uidPropietario;
    final uidActual = _resolverUidActual();
    if (uidPropietario == null ||
        uidPropietario.isEmpty ||
        uidActual != uidPropietario) {
      // Evita escribir si no hay sesión o si cambió la cuenta activa.
      return false;
    }

    final borrador = _construirBorradorActual(uidPropietario);
    if (!borrador.tieneContenido) {
      // Nunca guarda borradores completamente vacíos ni sobrescribe uno existente sin restaurar.
      return false;
    }
    if (_borradorExistenteSinRestaurar && !motivoInmediato) {
      return false;
    }

    final firma = borrador.firmaContenido();
    if (!esModoSinConexion &&
        firma == _ultimaFirmaGuardada &&
        _estadoBorrador == _EstadoGuardadoBorrador.guardado) {
      return true;
    }

    final secuencia = ++_secuenciaEscritura;
    if (mounted) {
      setState(() {
        _estadoBorrador = _EstadoGuardadoBorrador.guardando;
      });
    }

    try {
      // Segunda verificación justo antes de escribir ante cambios de cuenta concurrentes.
      if (_borradorBloqueadoPorAccion || _resolverUidActual() != uidPropietario) {
        return false;
      }

      await _repoBorrador.guardarBorrador(borrador);

      if (_borradorBloqueadoPorAccion ||
          secuencia != _secuenciaEscritura ||
          _resolverUidActual() != uidPropietario) {
        return false;
      }

      _ultimaFirmaGuardada = firma;
      _hayBorradorPersistido = true;
      if (mounted) {
        setState(() {
          _estadoBorrador = esModoSinConexion
              ? _EstadoGuardadoBorrador.sinConexion
              : _EstadoGuardadoBorrador.guardado;
        });
      }
      return true;
    } catch (_) {
      if (mounted && secuencia == _secuenciaEscritura) {
        setState(() {
          _estadoBorrador = _EstadoGuardadoBorrador.error;
        });
      }
      return false;
    }
  }

  Future<void> _descartarBorradorManual() async {
    if (!_esCreacion || _guardando) return;
    final confirmar = await mostrarDialogoConfirmarDescarteBorrador(context);
    if (!confirmar || !mounted) return;
    await _descartarBorradorConfirmado();
  }

  Future<void> _descartarBorradorConfirmado() async {
    _temporizadorBorrador?.cancel();
    _secuenciaEscritura++;
    _borradorBloqueadoPorAccion = true;
    _borradorExistenteSinRestaurar = false;

    final uid = _uidPropietario;
    if (uid != null && uid.isNotEmpty && _resolverUidActual() == uid) {
      try {
        await _repoBorrador.eliminarBorrador(uid);
      } catch (_) {
        // Si falla la eliminación local, igual limpiamos el estado en memoria.
      }
    }

    _restaurandoBorrador = true;
    try {
      _titulo.clear();
      _descripcion.clear();
      _horario.clear();
      _monto.clear();
      _categoria =
          (widget.categoriaInicial != null &&
              _categorias.contains(widget.categoriaInicial))
          ? widget.categoriaInicial!
          : _categorias.first;
      _categoriaModificada = false;
      _categoriaNoDisponible = false;
      _ciudad = '';
      _sector = '';
      _latitud = null;
      _longitud = null;
      _fechaServicio = null;
      _fechaOriginalVencida = false;
      _coordenadasInvalidasRecuperadas = false;
      _claveIdempotencia = _generarClaveIdempotencia();
      _ultimaFirmaGuardada = null;
      _hayBorradorPersistido = false;
      if (mounted) {
        setState(() {
          _estadoBorrador = _EstadoGuardadoBorrador.oculto;
        });
      }
    } finally {
      _restaurandoBorrador = false;
    }
  }

  bool get _hayCambiosSinGuardar {
    if (_esDuplicacion) {
      return true;
    }

    return _titulo.text.trim() != _tituloInicial ||
        _descripcion.text.trim() != _descripcionInicial ||
        _categoria != _categoriaInicial ||
        _horario.text.trim() != _horarioInicial ||
        _monto.text.trim() != _montoInicial ||
        _ciudad != _ciudadInicial ||
        _sector != _sectorInicial ||
        _latitud != _latitudInicial ||
        _longitud != _longitudInicial ||
        _fechaServicio?.toIso8601String() != _fechaInicial?.toIso8601String();
  }

  Future<void> _intentarSalir() async {
    if (_guardando) return;

    if (_esCreacion) {
      final uid = _uidPropietario;
      if (uid != null &&
          uid.isNotEmpty &&
          !_borradorBloqueadoPorAccion &&
          _construirBorradorActual(uid).tieneContenido) {
        await _guardarBorradorAhora(motivoInmediato: true);
      }
      if (mounted) {
        Navigator.of(context).pop(false);
      }
      return;
    }

    if (!_hayCambiosSinGuardar) {
      Navigator.of(context).pop(false);
      return;
    }

    final descartar = await showDialog<bool>(
      context: context,
      builder: (dialogo) => AlertDialog(
        title: Text(
          _esEdicion ? '¿Descartar cambios?' : '¿Salir sin publicar?',
        ),
        content: Text(
          _esEdicion
              ? 'Tienes modificaciones sin guardar en esta solicitud. Si sales ahora, se perderán los cambios realizados.'
              : 'Los datos ingresados en este formulario aún no se han publicado.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogo, false),
            child: const Text('Seguir editando'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ColoresApp.coral),
            onPressed: () => Navigator.pop(dialogo, true),
            child: const Text('Salir sin guardar'),
          ),
        ],
      ),
    );

    if (descartar == true && mounted) {
      Navigator.of(context).pop(false);
    }
  }

  String _mostrarFecha(DateTime fecha) {
    String dos(int numero) => numero.toString().padLeft(2, '0');

    return '${dos(fecha.day)}/${dos(fecha.month)}/${fecha.year} '
        '${dos(fecha.hour)}:${dos(fecha.minute)}';
  }

  Future<void> _elegirFecha() async {
    final ahora = _ahora();
    final fechaBase = (_fechaServicio != null && _fechaServicio!.isAfter(ahora))
        ? _fechaServicio!
        : ahora.add(const Duration(hours: 2));

    final fecha = await showDatePicker(
      context: context,
      initialDate: fechaBase,
      firstDate: DateTime(ahora.year, ahora.month, ahora.day),
      lastDate: DateTime(ahora.year + 2, 12, 31),
    );

    if (fecha == null || !mounted) return;

    final hora = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(fechaBase),
    );

    if (hora == null || !mounted) return;

    final seleccion = DateTime(
      fecha.year,
      fecha.month,
      fecha.day,
      hora.hour,
      hora.minute,
    );

    if (!seleccion.isAfter(_ahora())) {
      aviso(context, 'Selecciona una fecha y hora futuras.');
      return;
    }

    setState(() {
      _fechaServicio = seleccion;
      _fechaOriginalVencida = false;
    });

    if (_esCreacion) {
      _borradorBloqueadoPorAccion = false;
      _borradorExistenteSinRestaurar = false;
      await _guardarBorradorAhora(motivoInmediato: true);
    }
  }

  Future<void> _elegirUbicacion() async {
    final resultado = widget.selectorUbicacionPrueba != null
        ? await widget.selectorUbicacionPrueba!()
        : await Navigator.of(context).push<Map<String, String>>(
            MaterialPageRoute(
              builder: (_) => PantallaElegirUbicacion(
                ciudad: _ciudad.isEmpty ? 'Riobamba' : _ciudad,
                sector: _sector,
                latitud: _latitud,
                longitud: _longitud,
              ),
            ),
          );

    if (resultado == null || !mounted) return;

    setState(() {
      _ciudad = resultado['ciudad']?.trim() ?? '';
      _sector = resultado['sector']?.trim() ?? '';
      _latitud = double.tryParse(resultado['latitud'] ?? '');
      _longitud = double.tryParse(resultado['longitud'] ?? '');
      _coordenadasInvalidasRecuperadas = false;
    });

    if (_esCreacion) {
      _borradorBloqueadoPorAccion = false;
      _borradorExistenteSinRestaurar = false;
      await _guardarBorradorAhora(motivoInmediato: true);
    }
  }

  int _montoCentavos() {
    final texto = _monto.text.trim().replaceAll(',', '.');
    final partes = texto.split('.');
    final enteros = int.parse(partes[0]);

    final decimales = partes.length == 2
        ? int.parse(partes[1].padRight(2, '0'))
        : 0;

    return enteros * 100 + decimales;
  }

  String? _validarMonto(String? valor) {
    final texto = (valor ?? '').trim().replaceAll(',', '.');

    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(texto)) {
      return 'Escribe un monto con máximo dos decimales.';
    }

    final numero = double.tryParse(texto);

    if (numero == null || numero < 1 || numero > 10000) {
      return 'El monto debe estar entre USD 1 y USD 10.000.';
    }

    return null;
  }

  bool _esErrorDeConexion(Object error, String mensaje) {
    if (error is ErrorApiHelpi) {
      return error.esErrorConexion || error.esTiempoAgotado;
    }
    final texto = mensaje.toLowerCase();
    return texto.contains('sin conexión') ||
        texto.contains('no tienes conexión') ||
        texto.contains('no se pudo conectar') ||
        texto.contains('tiempo de espera') ||
        texto.contains('socketexception') ||
        texto.contains('clientexception') ||
        texto.contains('timeout');
  }

  Future<void> _mostrarConflictoEdicion(String mensaje) async {
    final actualizar = await showDialog<bool>(
      context: context,
      builder: (dialogo) => AlertDialog(
        title: const Text('No se pudo guardar la edición'),
        content: Text(
          '$mensaje\n\n'
          'Puedes volver al detalle para actualizar el estado actual de la solicitud, '
          'o permanecer aquí si deseas copiar lo que escribiste.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogo, false),
            child: const Text('Permanecer aquí'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogo, true),
            child: const Text('Actualizar detalle'),
          ),
        ],
      ),
    );

    if (actualizar == true && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _guardar() async {
    if (_guardando) return;

    FocusScope.of(context).unfocus();

    if (!_formulario.currentState!.validate()) return;

    if (!_esEdicion && !_categorias.contains(_categoria)) {
      aviso(context, 'Selecciona una categoría disponible para continuar.');
      return;
    }

    final fecha = _fechaServicio;

    if (fecha == null || !fecha.isAfter(_ahora())) {
      aviso(context, 'Selecciona una fecha y hora futuras.');
      return;
    }

    if (_ciudad.length < 2 ||
        _sector.length < 2 ||
        _latitud == null ||
        _longitud == null) {
      aviso(context, 'Selecciona el punto, la ciudad y el sector.');
      return;
    }

    final datos = <String, dynamic>{
      'titulo': _titulo.text.trim(),
      'descripcion': _descripcion.text.trim(),
      'categoria': _categoria,
      'fechaServicio': fecha.toUtc().toIso8601String(),
      'horario': _horario.text.trim(),
      'montoCentavos': _montoCentavos(),
      'ciudad': _ciudad,
      'sector': _sector,
      'ubicacion': {'latitud': _latitud, 'longitud': _longitud},
    };

    setState(() {
      _guardando = true;
    });

    try {
      final confirmar = await showDialog<bool>(
        context: context,
        builder: (contextoDialogo) => AlertDialog(
          title: Text(
            _esEdicion
                ? 'Confirmar cambios'
                : (_esDuplicacion
                      ? 'Publicar solicitud similar'
                      : 'Revisar solicitud'),
          ),
          content: SingleChildScrollView(
            child: Text(
              '${datos['titulo']}\n\n'
              'Categoría: $_categoria\n'
              'Ubicación: $_ciudad · $_sector\n'
              'Fecha: ${_mostrarFecha(fecha)}\n'
              'Horario: ${_horario.text.trim()}\n'
              'Monto ofrecido: USD '
              '${((datos['montoCentavos'] as int) / 100).toStringAsFixed(2)}',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(contextoDialogo, false),
              child: const Text('Volver'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(contextoDialogo, true),
              child: Text(_esEdicion ? 'Guardar cambios' : 'Publicar'),
            ),
          ],
        ),
      );

      if (confirmar != true || !mounted) return;

      if (_esEdicion) {
        final id = widget.solicitudInicial?['id']?.toString() ?? '';
        final version = widget.solicitudInicial?['version'];
        await _repositorio.guardar({
          ...datos,
          'version': version is int ? version : 1,
        }, id: id);
      } else if (_esDuplicacion) {
        final idOrigen = widget.solicitudInicial?['id']?.toString() ?? '';
        await _repositorio.duplicar(idOrigen, {
          ...datos,
          'claveIdempotencia': _claveIdempotencia,
        });
      } else {
        await _repositorio.guardar({
          ...datos,
          'claveIdempotencia': _claveIdempotencia,
        });

        // Publicación confirmada: cancelar escrituras pendientes y limpiar borrador.
        _temporizadorBorrador?.cancel();
        _secuenciaEscritura++;
        _borradorBloqueadoPorAccion = true;
        final uid = _uidPropietario;
        if (uid != null && uid.isNotEmpty && _resolverUidActual() == uid) {
          try {
            await _repoBorrador.eliminarBorrador(uid);
          } catch (_) {}
        }
        _restaurandoBorrador = true;
        _titulo.clear();
        _descripcion.clear();
        _horario.clear();
        _monto.clear();
        _ultimaFirmaGuardada = null;
        _hayBorradorPersistido = false;
        _estadoBorrador = _EstadoGuardadoBorrador.oculto;
        _restaurandoBorrador = false;
      }

      if (!mounted) return;

      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      final mensaje = error.toString().replaceFirst('Exception: ', '');

      if (_esEdicion &&
          (mensaje.contains('cambió') ||
              mensaje.contains('aceptada') ||
              mensaje.contains('Solo puedes editar'))) {
        await _mostrarConflictoEdicion(mensaje);
      } else if (_esCreacion && _esErrorDeConexion(error, mensaje)) {
        final guardadoLocal = await _guardarBorradorAhora(
          motivoInmediato: true,
          esModoSinConexion: true,
        );
        if (!mounted) return;
        if (guardadoLocal) {
          final esTimeout = error is ErrorApiHelpi && error.esTiempoAgotado;
          aviso(
            context,
            esTimeout
                ? 'No se recibió respuesta del servidor. Tu solicitud se conservó como borrador; verifica en Mis servicios o reintenta con conexión sin riesgo de duplicarla.'
                : 'No tienes conexión a Internet. Tu solicitud se ha guardado como borrador. Podrás publicarla cuando recuperes la conexión.',
          );
        } else {
          aviso(
            context,
            'No tienes conexión y no se pudo guardar el borrador en este dispositivo. Mantén esta pantalla abierta para no perder tus datos.',
          );
        }
      } else {
        aviso(context, mensaje);
      }
    } finally {
      if (mounted) {
        setState(() {
          _guardando = false;
        });
      }
    }
  }

  Widget _indicadorBorrador() {
    if (!_esCreacion) return const SizedBox.shrink();

    final mostrarIndicador =
        _estadoBorrador != _EstadoGuardadoBorrador.oculto ||
        _hayBorradorPersistido;
    if (!mostrarIndicador) return const SizedBox.shrink();

    IconData icono;
    String texto;
    Color fondo;
    Color colorIconoTexto;

    switch (_estadoBorrador) {
      case _EstadoGuardadoBorrador.guardando:
        icono = Icons.sync;
        texto = 'Guardando borrador...';
        fondo = ColoresApp.verdeMenta;
        colorIconoTexto = ColoresApp.turquesaOscuro;
      case _EstadoGuardadoBorrador.guardado:
        icono = Icons.check_circle_outline;
        texto = 'Borrador guardado';
        fondo = ColoresApp.verdeMenta;
        colorIconoTexto = ColoresApp.turquesaOscuro;
      case _EstadoGuardadoBorrador.error:
        icono = Icons.error_outline;
        texto = 'No se pudo guardar el borrador.';
        fondo = const Color(0xFFFFEFEA);
        colorIconoTexto = const Color(0xFFB43C24);
      case _EstadoGuardadoBorrador.sinConexion:
        icono = Icons.cloud_off_outlined;
        texto = 'Sin conexión. Tus cambios se guardan en este dispositivo.';
        fondo = ColoresApp.verdeMenta;
        colorIconoTexto = ColoresApp.azulMarino;
      case _EstadoGuardadoBorrador.oculto:
        icono = Icons.description_outlined;
        texto = 'Borrador disponible';
        fondo = ColoresApp.verdeMenta;
        colorIconoTexto = ColoresApp.turquesaOscuro;
    }

    final uid = _uidPropietario;
    final puedeDescartar =
        !_guardando &&
        (_hayBorradorPersistido ||
            (uid != null && _construirBorradorActual(uid).tieneContenido));

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: fondo,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(icono, size: 17, color: colorIconoTexto),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                texto,
                key: const Key('texto_indicador_borrador'),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: colorIconoTexto,
                ),
              ),
            ),
            if (puedeDescartar)
              TextButton(
                key: const Key('boton_descartar_borrador_formulario'),
                style: TextButton.styleFrom(
                  foregroundColor: ColoresApp.grisOscuro,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: _descartarBorradorManual,
                child: const Text(
                  'Descartar',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _avisoValidacionRecuperada(String mensaje, {IconData icono = Icons.info_outline}) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: ColoresApp.naranjaPrecioFondo,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(icono, color: ColoresApp.naranjaPrecio, size: 19),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                mensaje,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: ColoresApp.azulMarino,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _campo({
    required String etiqueta,
    required TextEditingController controlador,
    required int minimo,
    required int maximo,
    int lineas = 1,
    TextInputType? teclado,
    String? Function(String?)? validar,
    Key? campoKey,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        key: campoKey,
        controller: controlador,
        enabled: !_guardando,
        maxLength: maximo,
        maxLines: lineas,
        keyboardType: teclado,
        decoration: InputDecoration(labelText: etiqueta),
        validator:
            validar ??
            (valor) {
              if ((valor?.trim().length ?? 0) < minimo) {
                return 'Escribe al menos $minimo caracteres.';
              }

              return null;
            },
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _temporizadorBorrador?.cancel();
    if (_esCreacion && !_borradorBloqueadoPorAccion) {
      final uid = _uidPropietario;
      if (uid != null && uid.isNotEmpty && _resolverUidActual() == uid) {
        final borrador = _construirBorradorActual(uid);
        if (borrador.tieneContenido &&
            !_borradorExistenteSinRestaurar &&
            borrador.firmaContenido() != _ultimaFirmaGuardada) {
          unawaited(
            _repoBorrador.guardarBorrador(borrador).catchError((_) {}),
          );
        }
      }
    }
    _titulo.removeListener(_alCambiarCampoTexto);
    _descripcion.removeListener(_alCambiarCampoTexto);
    _horario.removeListener(_alCambiarCampoTexto);
    _monto.removeListener(_alCambiarCampoTexto);
    _titulo.dispose();
    _descripcion.dispose();
    _horario.dispose();
    _monto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tituloAppBar = _esEdicion
        ? 'Editar solicitud'
        : (_esDuplicacion ? 'Crear solicitud similar' : 'Solicitar ayuda');

    final subtituloFormulario = _esEdicion
        ? 'Modifica los datos de tu solicitud publicada'
        : (_esDuplicacion
              ? 'Revisa los datos precargados para la nueva solicitud'
              : '¿Qué ayuda necesitas?');

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _intentarSalir();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: _guardando ? null : _intentarSalir,
          ),
          title: Text(tituloAppBar),
        ),
        body: FondoHelpi(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Form(
                  key: _formulario,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        subtituloFormulario,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      _indicadorBorrador(),
                      if (_esCreacion && _fechaOriginalVencida)
                        _avisoValidacionRecuperada(
                          'La fecha guardada ya pasó. Selecciona una nueva fecha para continuar.',
                          icono: Icons.event_busy_outlined,
                        ),
                      if (_esCreacion && _categoriaNoDisponible)
                        _avisoValidacionRecuperada(
                          'La categoría guardada ya no está disponible. Selecciona una categoría vigente.',
                          icono: Icons.category_outlined,
                        ),
                      if (_esCreacion && _coordenadasInvalidasRecuperadas)
                        _avisoValidacionRecuperada(
                          'Las coordenadas guardadas no son válidas. Vuelve a seleccionar la ubicación.',
                          icono: Icons.location_off_outlined,
                        ),
                      if (_esDuplicacion) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: ColoresApp.verdeMenta,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.copy_all_outlined,
                                color: ColoresApp.verdeAzulado,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _fechaOriginalVencida
                                      ? 'La fecha original ya pasó. Selecciona una nueva fecha y hora futuras para publicar esta solicitud similar.'
                                      : 'Se creará una solicitud nueva e independiente sin modificar la solicitud original.',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: ColoresApp.azulMarino,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      _campo(
                        campoKey: const Key('campo_titulo_solicitud'),
                        etiqueta: 'Título',
                        controlador: _titulo,
                        minimo: 5,
                        maximo: 100,
                      ),
                      DropdownButtonFormField<String>(
                        key: ValueKey(_categoria),
                        initialValue: _categoria,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Categoría',
                        ),
                        // Incluye la categoría actual aunque el administrador
                        // la haya quitado, para poder editar solicitudes antiguas.
                        items: {..._categorias, _categoria}.map((categoria) {
                          return DropdownMenuItem(
                            value: categoria,
                            child: Text(categoria),
                          );
                        }).toList(),
                        onChanged: _guardando
                            ? null
                            : (valor) {
                                if (valor == null) return;

                                setState(() {
                                  _categoria = valor;
                                  _categoriaModificada = true;
                                  _categoriaNoDisponible = false;
                                });

                                if (_esCreacion) {
                                  _borradorBloqueadoPorAccion = false;
                                  _borradorExistenteSinRestaurar = false;
                                  _guardarBorradorAhora(motivoInmediato: true);
                                }
                              },
                      ),
                      const SizedBox(height: 20),
                      _campo(
                        campoKey: const Key('campo_descripcion_solicitud'),
                        etiqueta: 'Describe la ayuda que necesitas',
                        controlador: _descripcion,
                        minimo: 15,
                        maximo: 1000,
                        lineas: 4,
                      ),
                      OutlinedButton(
                        key: const Key('boton_fecha_solicitud'),
                        onPressed: _guardando ? null : _elegirFecha,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.calendar_month_outlined, size: 20),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                _fechaServicio == null
                                    ? 'Seleccionar fecha y hora futuras'
                                    : _mostrarFecha(_fechaServicio!),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      _campo(
                        campoKey: const Key('campo_horario_solicitud'),
                        etiqueta: 'Horario o duración acordada',
                        controlador: _horario,
                        minimo: 3,
                        maximo: 100,
                      ),
                      _campo(
                        campoKey: const Key('campo_monto_solicitud'),
                        etiqueta: 'Monto ofrecido en USD',
                        controlador: _monto,
                        minimo: 1,
                        maximo: 8,
                        teclado: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        validar: _validarMonto,
                      ),
                      OutlinedButton(
                        key: const Key('boton_ubicacion_solicitud'),
                        onPressed: _guardando ? null : _elegirUbicacion,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.location_on_outlined, size: 20),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                _ciudad.isEmpty
                                    ? 'Seleccionar ubicación'
                                    : '$_ciudad · $_sector',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        key: const Key('boton_publicar_solicitud'),
                        onPressed: _guardando ? null : _guardar,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (_guardando)
                                const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              else
                                Icon(
                                  _esEdicion
                                      ? Icons.save_outlined
                                      : Icons.publish_outlined,
                                  size: 20,
                                ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  _guardando
                                      ? 'Procesando…'
                                      : (_esEdicion
                                            ? 'Guardar cambios'
                                            : 'Revisar y publicar solicitud'),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: _guardando ? null : _intentarSalir,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(vertical: 10),
                          child: Text('Cancelar'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

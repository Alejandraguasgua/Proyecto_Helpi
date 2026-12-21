import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../nucleo/componentes/componentes_helpi.dart';
import '../../../nucleo/servicios/cliente_api.dart';
import '../../../nucleo/servicios/servicio_enlaces_pago.dart';
import '../../../nucleo/servicios/servicio_notificaciones.dart';
import '../../../nucleo/tema/colores_app.dart';
import '../../registro/datos/repositorio_perfil.dart';
import '../../../nucleo/servicios/coordenadas.dart';
import '../datos/preferencias_prestador.dart';

import 'componentes/banner_bienvenida_helpi.dart';
import 'componentes/barra_superior_helpi.dart';
import 'componentes/selector_categorias.dart';
import 'componentes/vista_mi_perfil.dart';
import 'pantalla_editar_perfil.dart';
import 'pantalla_elegir_ubicacion.dart';
import 'pantalla_perfil_prestador.dart';
import 'vista_prestador.dart';
import '../../notificaciones/datos/repositorio_notificaciones.dart';
import '../../notificaciones/presentacion/vista_notificaciones.dart';
import '../../solicitudes/datos/repositorio_borrador_solicitud.dart';
import '../../solicitudes/presentacion/pantalla_solicitud.dart';
import '../../solicitudes/presentacion/vista_mis_servicios.dart';
import '../../terminos/presentacion/pantalla_terminos.dart';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../bienvenida/presentacion/pantalla_bienvenida.dart';
import '../../administrador/datos/repositorio_admin.dart';
import '../../administrador/presentacion/pantalla_admin.dart';
import '../../proveedor/presentacion/pantalla_solicitud_proveedor.dart';
import '../../billetera/datos/estado_saldo.dart';
import '../../billetera/datos/repositorio_billetera.dart';
import '../../billetera/presentacion/pantalla_billetera.dart';
import '../../chat/datos/repositorio_chat.dart';
import '../../chat/presentacion/pantalla_mis_chats.dart';

import '../../../nucleo/servicios/catalogo_categorias.dart';
import '../../soporte/presentacion/dialogo_verificar_telefono.dart';
import '../../soporte/presentacion/pantalla_ayuda.dart';

class PantallaInicio extends StatefulWidget {
  const PantallaInicio({super.key, required this.perfil});

  final Map<String, dynamic> perfil;

  @override
  State<PantallaInicio> createState() => _EstadoPantallaInicio();
}

class _EstadoPantallaInicio extends State<PantallaInicio> {
  final _preferencias = PreferenciasPrestador();

  late Map<String, dynamic> _perfil;

  int _seccion = 0;

  bool _guardandoRol = false;
  bool _guardandoFoto = false;
  bool _abriendoUbicacion = false;
  bool _cerrandoSesion = false;
  bool _eliminandoCuenta = false;
  bool _cargandoPerfil = false;
  String? _errorPerfil;

  /// Solo quien tiene la claim `admin: true` ve la opción "Administrador".
  bool _esAdmin = false;
  bool _adminVerificado = false;
  Future<bool>? _verificacionAdminEnCurso;

  /// Las alertas del administrador se revisan una vez al abrir la app.
  bool _avisosRevisados = false;
  bool _revisandoAvisos = false;

  /// Número de la campanita; se actualiza cada 30 segundos.
  int _notificacionesSinLeer = 0;

  /// Mensajes de chat sin leer (botón de mensajes de la barra superior).
  int _chatsSinLeer = 0;

  /// Saldo disponible que se muestra arriba en el rol de prestador.
  int? _saldoCentavos;
  Timer? _temporizadorNotificaciones;
  StreamSubscription<EventoNotificacionPush>? _subPush;
  StreamSubscription<ResultadoRetornoPago>? _subEnlacesPago;

  String _ciudad = 'Riobamba';
  String _sector = '';
  String _categoria = 'Todas';

  double? _latitud;
  double? _longitud;

  Uint8List? _foto;

  bool get _esPrestador => _perfil['rol'] == 'prestador';

  /// pendiente | aprobado | rechazado | revocado | '' (nunca lo pidió)
  String get _estadoProveedor =>
      (_perfil['estadoProveedor'] ?? '').toString();

  /// Puede usar el rol Prestador: proveedor aprobado por un administrador,
  /// o un administrador (tiene acceso a todo sin verificarse).
  bool get _proveedorAprobado => _estadoProveedor == 'aprobado' || _esAdmin;

  String get _nombre {
    return (_perfil['nombre'] ?? '').toString().trim();
  }

  String get _uidActual {
    final uidPerfil = (_perfil['uid'] ?? '').toString().trim();
    if (uidPerfil.isNotEmpty) return uidPerfil;
    if (Firebase.apps.isNotEmpty) {
      return FirebaseAuth.instance.currentUser?.uid ?? '';
    }
    return '';
  }

  int _ultimaSolicitudSaldo = 0;

  @override
  void initState() {
    super.initState();

    _perfil = Map<String, dynamic>.from(widget.perfil);
    _cambiosUbicacion = PreferenciasPrestador.cambiosUbicacion.listen((uid) {
      if (mounted && uid == _uidActual && !_abriendoUbicacion) {
        _cargarPreferencias();
      }
    });
    _ultimaSolicitudSaldo = EstadoSaldoHelpi.instancia.solicitudesPendientes;
    EstadoSaldoHelpi.instancia.addListener(_alCambiarEstadoSaldo);
    _subEnlacesPago = ServicioEnlacesPago.eventos.listen(
      _alRecibirRetornoPago,
    );

    final ciudad = (_perfil['ciudad'] ?? '').toString().trim();

    if (ciudad.isNotEmpty) {
      _ciudad = ciudad;
    }

    final foto = _perfil['foto'];

    if (foto is Uint8List) {
      _foto = foto;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _cargarPreferencias();
        _verificarAdmin();
        _mostrarAvisosPendientes();
        _iniciarContadorNotificaciones();
        if (Firebase.apps.isNotEmpty) {
          CatalogoCategorias.cargar().then((cambiaron) {
            if (cambiaron && mounted) setState(() {});
          });
          unawaited(
            ServicioNotificaciones.alIniciarSesionEnInicio(
              context,
              uid: _uidActual,
            ),
          );
        }
        final retornoPendiente = ServicioEnlacesPago.consumirPendiente();
        if (retornoPendiente != null) {
          _alRecibirRetornoPago(retornoPendiente);
        }
      }
    });
  }

  void _alRecibirRetornoPago(ResultadoRetornoPago resultado) {
    if (!mounted) return;
    // Si PantallaBilletera ya está abierta, ella misma escucha el evento y sincroniza.
    if (PantallaBilletera.estaAbierta) return;
    Navigator.of(context)
        .push<void>(
          MaterialPageRoute<void>(
            builder: (_) => PantallaBilletera(retornoInicial: resultado),
          ),
        )
        .then((_) {
          if (mounted) _actualizarSaldo();
        });
  }

  @override
  void dispose() {
    EstadoSaldoHelpi.instancia.removeListener(_alCambiarEstadoSaldo);
    _temporizadorNotificaciones?.cancel();
    _cambiosUbicacion.cancel();
    _subPush?.cancel();
    _subEnlacesPago?.cancel();
    super.dispose();
  }

  void _alCambiarEstadoSaldo() {
    if (!mounted) return;
    final saldoCompartido = EstadoSaldoHelpi.instancia.saldoCentavos;
    if (saldoCompartido != null && saldoCompartido != _saldoCentavos) {
      setState(() => _saldoCentavos = saldoCompartido);
    }
    final pendientes = EstadoSaldoHelpi.instancia.solicitudesPendientes;
    if (pendientes != _ultimaSolicitudSaldo) {
      _ultimaSolicitudSaldo = pendientes;
      _actualizarSaldo();
    }
  }

  void _iniciarContadorNotificaciones() {
    if (Firebase.apps.isEmpty) return;

    _actualizarNotificacionesSinLeer();
    _actualizarChatsSinLeer();
    _actualizarSaldo();
    _subPush?.cancel();
    _subPush = ServicioNotificaciones.eventosActualizacion.listen((_) {
      if (mounted) {
        _actualizarNotificacionesSinLeer();
        _actualizarChatsSinLeer();
        _actualizarSaldo();
      }
    });
    _temporizadorNotificaciones = Timer.periodic(
      const Duration(seconds: 30),
      (_) {
        _actualizarNotificacionesSinLeer();
        _actualizarChatsSinLeer();
        _actualizarSaldo();
      },
    );
  }

  /// Consulta el saldo solo si está en el rol de prestador.
  Future<void> _actualizarSaldo() async {
    if (Firebase.apps.isEmpty || !_esPrestador) return;

    final saldo = await EstadoSaldoHelpi.instancia.sincronizar(
      RepositorioBilletera(),
      silenciosa: true,
    );
    if (mounted && saldo != null && saldo != _saldoCentavos) {
      setState(() => _saldoCentavos = saldo);
    }
  }

  Future<void> _actualizarChatsSinLeer() async {
    if (Firebase.apps.isEmpty) return;

    try {
      final resultado = await RepositorioChat().misChats(silenciosa: true);
      if (mounted && resultado.totalNoLeidos != _chatsSinLeer) {
        setState(() => _chatsSinLeer = resultado.totalNoLeidos);
      }
    } catch (_) {
      // Sin conexión: se deja el número anterior.
    }
  }

  Future<void> _abrirChats() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const PantallaMisChats()),
    );
    _actualizarChatsSinLeer();
  }

  Future<void> _abrirSaldo() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const PantallaBilletera()),
    );
    _actualizarSaldo();
  }

  Future<void> _actualizarNotificacionesSinLeer() async {
    if (Firebase.apps.isEmpty) return;

    try {
      final total = await RepositorioNotificaciones().contarSinLeer(
        silenciosa: true,
      );
      if (mounted && total != _notificacionesSinLeer) {
        setState(() => _notificacionesSinLeer = total);
      }
      if (mounted && !_avisosRevisados) {
        unawaited(_mostrarAvisosPendientes());
      }
    } catch (_) {
      // Sin conexión: se deja el número anterior.
    }
  }

  /// Muestra en ventanas flotantes, una por una, las alertas que el
  /// administrador envió y que el usuario aún no ha visto.
  Future<void> _mostrarAvisosPendientes() async {
    if (_avisosRevisados || _revisandoAvisos || Firebase.apps.isEmpty) return;
    _revisandoAvisos = true;

    final repositorio = RepositorioNotificaciones();
    List<Map<String, dynamic>> avisos;

    try {
      avisos = await repositorio.avisosPendientes(silenciosa: true);
      _avisosRevisados = true;
    } catch (_) {
      // Sin conexión con el servidor: se mostrarán cuando vuelva la conexión.
      return;
    } finally {
      _revisandoAvisos = false;
    }

    for (var i = 0; i < avisos.length; i++) {
      if (!mounted) return;

      await _ventanaAviso(avisos[i], i + 1, avisos.length);

      final id = avisos[i]['id']?.toString() ?? '';
      if (id.isEmpty) continue;

      try {
        await repositorio.marcarLeida(id);
      } catch (_) {
        // Si no se pudo marcar, volverá a salir la próxima vez.
      }
    }

    _actualizarNotificacionesSinLeer();
  }

  Future<void> _ventanaAviso(
    Map<String, dynamic> aviso,
    int numero,
    int total,
  ) {
    final titulo = (aviso['titulo'] ?? 'Aviso del equipo de Helpi').toString();
    final mensaje = (aviso['mensaje'] ?? '').toString();

    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogo) => AlertDialog(
        icon: const Icon(
          Icons.warning_amber_rounded,
          color: ColoresApp.coral,
          size: 44,
        ),
        title: Text(titulo, textAlign: TextAlign.center),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(mensaje, textAlign: TextAlign.center),
                const SizedBox(height: 14),
                Text(
                  total > 1
                      ? 'Equipo de Helpi · Alerta $numero de $total'
                      : 'Equipo de Helpi',
                  style: const TextStyle(
                    fontSize: 12,
                    color: ColoresApp.grisOscuro,
                  ),
                ),
              ],
            ),
          ),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogo),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }

  /// Consulta si el usuario tiene permiso de administrador para mostrar
  /// (u ocultar) la opción "Administrador" en Mi perfil.
  Future<bool> _verificarAdmin({bool forzar = false}) async {
    if (Firebase.apps.isEmpty) return false;
    if (_adminVerificado && !forzar) return _esAdmin;

    final enCurso = _verificacionAdminEnCurso;
    if (enCurso != null) return enCurso;

    final futuro = RepositorioAdmin()
        .esAdministrador()
        .timeout(const Duration(seconds: 10))
        .catchError((_) => false);
    _verificacionAdminEnCurso = futuro;

    try {
      final esAdmin = await futuro;
      _adminVerificado = true;
      if (mounted && esAdmin != _esAdmin) {
        setState(() => _esAdmin = esAdmin);
      }
      return esAdmin;
    } finally {
      if (identical(_verificacionAdminEnCurso, futuro)) {
        _verificacionAdminEnCurso = null;
      }
    }
  }

  void _abrirAdministrador() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const PantallaAdmin()));
  }

  late final StreamSubscription<String> _cambiosUbicacion;
  int _versionUbicacion = 0;

  Future<void> _cargarPreferencias() async {
    final uid = _uidActual;
    final version = ++_versionUbicacion;
    final ubicacion = await _preferencias.leerUbicacion(uid);
    if (!mounted || version != _versionUbicacion || uid != _uidActual) return;
    final punto = puntoUbicacion(ubicacion);
    final ciudad = ubicacion?['ciudad']?.toString().trim() ?? '';
    setState(() {
      if (ciudad.isNotEmpty) _ciudad = ciudad;
      _sector = ubicacion?['sector']?.toString() ?? '';
      _latitud = punto?.latitude;
      _longitud = punto?.longitude;
    });
  }

  Future<void> _abrirSolicitudProveedor() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const PantallaSolicitudProveedor(),
      ),
    );

    // Al volver, relee el perfil para ver el nuevo estado de la solicitud.
    if (mounted) _cargarPerfil();
  }

  Future<void> _cambiarRol(String rol) async {
    if (_guardandoRol || rol == _perfil['rol']) return;

    setState(() => _guardandoRol = true);
    var abrirSolicitud = false;

    try {
      if (rol == 'prestador' && !_proveedorAprobado) {
        final esAdmin = await _verificarAdmin();
        if (!mounted) return;

        if (!esAdmin && Firebase.apps.isNotEmpty) {
          try {
            final perfilFresco = await RepositorioPerfil().leer();
            if (!mounted) return;
            if (perfilFresco != null) {
              setState(() {
                _perfil = <String, dynamic>{
                  ..._perfil,
                  ...perfilFresco,
                  if (perfilFresco['foto'] is! Uint8List && _foto != null)
                    'foto': _foto,
                };
              });
            }
          } catch (_) {
            // Si no se pudo releer el perfil remoto, continúa con el estado conocido.
          }
        }

        if (!_proveedorAprobado) {
          abrirSolicitud = true;
          return;
        }
      }

      Map<String, dynamic> actualizado;
      try {
        actualizado = await RepositorioPerfil().actualizarCampos({'rol': rol});
      } on ErrorApiHelpi catch (error) {
        if (error.codigoEstado == 403 && rol == 'prestador') {
          unawaited(_cargarPerfil());
        }
        rethrow;
      } catch (_) {
        // El cambio a prestador siempre lo valida el servidor.
        if (rol == 'prestador') rethrow;
        actualizado = <String, dynamic>{..._perfil, 'rol': rol};
        await RepositorioPerfil().guardar(actualizado);
      }

      if (!mounted) return;

      setState(() {
        _perfil = <String, dynamic>{
          ..._perfil,
          ...actualizado,
          'rol': rol,
          if (_foto != null) 'foto': _foto,
        };
      });
      _actualizarSaldo();
    } catch (error) {
      if (mounted) {
        final mensaje = error.toString().replaceFirst('Exception: ', '').trim();
        aviso(
          context,
          rol == 'prestador' && mensaje.isNotEmpty
              ? mensaje
              : error is ErrorApiHelpi && error.mensaje.isNotEmpty
              ? error.mensaje
              : 'No pudimos guardar el cambio de rol.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _guardandoRol = false);
      }
    }

    if (abrirSolicitud && mounted) {
      await _abrirSolicitudProveedor();
    }
  }

  Future<void> _editarPerfil() async {
    final resultado = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute<Map<String, dynamic>>(
        builder: (_) => PantallaEditarPerfil(perfil: _perfil),
      ),
    );

    if (!mounted || resultado == null) return;

    final nuevaCiudad = (resultado['ciudad'] ?? '').toString().trim();
    final nuevoSector = (resultado['sector'] ?? '').toString().trim();

    setState(() {
      _perfil = <String, dynamic>{
        ..._perfil,
        ...resultado,
        if (_foto != null) 'foto': _foto,
      };
      if (nuevaCiudad.isNotEmpty) {
        _ciudad = nuevaCiudad;
      }
      if (nuevoSector.isNotEmpty) {
        _sector = nuevoSector;
      }
    });

    aviso(context, 'Tu perfil se actualizó correctamente.');
  }

  Future<void> _eliminarCuenta() async {
    if (_eliminandoCuenta || _cerrandoSesion) return;

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogo) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: ColoresApp.coral),
            SizedBox(width: 8),
            Expanded(child: Text('Eliminar cuenta de Helpi')),
          ],
        ),
        content: const SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Esta acción es permanente e irreversible:',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: ColoresApp.azulMarino,
                ),
              ),
              SizedBox(height: 10),
              Text(
                '• Se eliminarán tu cuenta de autenticación y los datos personales de tu perfil (nombre, teléfono, correo, ubicación y presentación).\n'
                '• Si tienes servicios activos (publicados, aceptados o en proceso), deberás cancelarlos o finalizarlos antes de poder eliminar tu cuenta.\n'
                '• Las calificaciones emitidas en servicios completados se conservarán de forma anónima ("Usuario eliminado") para mantener la integridad del historial de la comunidad sin exponer tus datos personales.\n'
                '• Se te pedirá verificar nuevamente tu identidad con Google para confirmar la operación.',
                style: TextStyle(
                  fontSize: 13,
                  color: ColoresApp.grisOscuro,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogo, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ColoresApp.coral),
            onPressed: () => Navigator.pop(dialogo, true),
            child: const Text('Verificar identidad y eliminar'),
          ),
        ],
      ),
    );

    if (confirmado != true || !mounted) return;

    setState(() {
      _eliminandoCuenta = true;
    });

    try {
      final uidEliminado =
          _perfil['uid']?.toString() ?? FirebaseAuth.instance.currentUser?.uid;
      await ServicioNotificaciones.quitarToken();
      await RepositorioPerfil().eliminarCuenta();
      if (uidEliminado != null && uidEliminado.isNotEmpty) {
        await RepositorioBorradorSolicitud().eliminarBorrador(uidEliminado);
      }

      if (!mounted) return;

      aviso(context, 'Tu cuenta y tus datos personales fueron eliminados.');

      Navigator.of(context).pushAndRemoveUntil<void>(
        MaterialPageRoute<void>(builder: (_) => const PantallaBienvenida()),
        (ruta) => false,
      );
    } catch (error) {
      if (!mounted) return;

      final mensaje = error.toString().replaceFirst('Exception: ', '');
      aviso(
        context,
        mensaje.isNotEmpty
            ? mensaje
            : 'No se pudo completar la eliminación de la cuenta.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _eliminandoCuenta = false;
        });
      }
    }
  }

  Future<void> _cambiarUbicacion() async {
    if (_abriendoUbicacion) return;
    final uid = _uidActual;

    setState(() => _abriendoUbicacion = true);

    try {
      final ubicacion = await Navigator.of(context).push<Map<String, String>>(
        MaterialPageRoute(
          builder: (_) => PantallaElegirUbicacion(
            ciudad: _ciudad,
            sector: _sector,
            latitud: _latitud,
            longitud: _longitud,
          ),
        ),
      );

      if (ubicacion == null || !mounted || uid != _uidActual) return;

      final nuevaCiudad = (ubicacion['ciudad'] ?? '').trim();
      final punto = puntoUbicacion(ubicacion);
      if (nuevaCiudad.isEmpty || punto == null) {
        aviso(context, 'Selecciona un punto y una ciudad.');
        return;
      }

      _versionUbicacion++;
      await _preferencias.guardarUbicacion(uid, ubicacion);

      if (!mounted || uid != _uidActual) return;

      setState(() {
        _ciudad = nuevaCiudad;
        _sector = (ubicacion['sector'] ?? '').trim();
        _latitud = punto.latitude;
        _longitud = punto.longitude;
        _seccion = 0;
      });
    } catch (_) {
      if (mounted) {
        aviso(context, 'No pudimos abrir o guardar la ubicación.');
      }
    } finally {
      if (mounted) {
        setState(() => _abriendoUbicacion = false);
      }
    }
  }

  Future<void> _elegirFoto() async {
    if (_guardandoFoto || _cargandoPerfil) return;

    setState(() => _guardandoFoto = true);

    try {
      final archivo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 75,
        requestFullMetadata: true,
      );

      if (archivo == null) return;

      final bytes = await archivo.readAsBytes();

      if (bytes.length > 512 * 1024) {
        if (mounted) {
          aviso(context, 'Selecciona una imagen menor de 512 KB.');
        }

        return;
      }

      final imagen = await decodeImageFromList(bytes);
      imagen.dispose();

      await RepositorioPerfil().guardarFoto(bytes);

      if (!mounted) return;

      setState(() {
        _foto = bytes;
        _perfil['foto'] = bytes;
        _perfil['fotoBase64'] = base64Encode(bytes);
      });
    } catch (_) {
      if (mounted) {
        aviso(context, 'No pudimos guardar la foto. Prueba con JPG o PNG.');
      }
    } finally {
      if (mounted) {
        setState(() => _guardandoFoto = false);
      }
    }
  }

  Future<void> _quitarFoto() async {
    if (_guardandoFoto || _cargandoPerfil) return;

    setState(() => _guardandoFoto = true);

    try {
      await RepositorioPerfil().guardarFoto(null);

      if (!mounted) return;

      setState(() {
        _foto = null;
        _perfil.remove('foto');
        _perfil.remove('fotoBase64');
      });
    } catch (_) {
      if (mounted) {
        aviso(context, 'No pudimos quitar la foto.');
      }
    } finally {
      if (mounted) {
        setState(() => _guardandoFoto = false);
      }
    }
  }

  Widget _inicioSolicitante() {
    return LayoutBuilder(
      builder: (_, espacio) {
        final ancho = espacio.maxWidth;
        final compacto = ancho < 600;

        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BannerBienvenidaHelpi(
                  nombre: _nombre,
                  subtitulo: '¿En qué podemos ayudarte?',
                ),

                SizedBox(height: compacto ? 18 : 22),

                const Text(
                  'Categorías de servicios',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: ColoresApp.azulMarino,
                  ),
                ),

                const SizedBox(height: 12),

                SelectorCategorias(
                  seleccionada: _categoria,
                  alSeleccionar: (categoria) {
                    setState(() => _categoria = categoria);
                  },
                ),

                SizedBox(height: compacto ? 18 : 24),

                Align(
                  alignment: ancho >= 640
                      ? Alignment.centerLeft
                      : Alignment.center,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: ancho >= 640 ? 260 : double.infinity,
                      maxWidth: ancho >= 640 ? 340 : double.infinity,
                    ),
                    child: FilledButton.icon(
                      key: const Key('boton_crear_solicitud_inicio'),
                      style: FilledButton.styleFrom(
                        backgroundColor: ColoresApp.turquesaPrincipal,
                        foregroundColor: ColoresApp.blanco,
                        minimumSize: const Size(double.infinity, 50),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onPressed: () async {
                        final publicada = await Navigator.of(context)
                            .push<bool>(
                              MaterialPageRoute(
                                builder: (_) => PantallaSolicitud(
                                  categoriaInicial: _categoria == 'Todas'
                                      ? null
                                      : _categoria,
                                ),
                              ),
                            );

                        if (!mounted) return;

                        if (publicada == true) {
                          aviso(
                            context,
                            'Tu solicitud se publicó correctamente.',
                          );
                        }
                      },
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: const Text('Crear solicitud'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _misServicios() {
    return VistaMisServicios(
      esPrestador: _esPrestador,
      alActualizarPerfil: (perfilActualizado) {
        if (!mounted) return;
        setState(() {
          _perfil = <String, dynamic>{
            ..._perfil,
            ...perfilActualizado,
            if (_foto != null) 'foto': _foto,
          };
        });
      },
    );
  }

  Widget _notificaciones() {
    return VistaNotificaciones(
      alCambiarSinLeer: _actualizarNotificacionesSinLeer,
    );
  }

  Future<void> _verificarTelefono() async {
    final verificado = await mostrarDialogoVerificarTelefono(context);
    if (!verificado || !mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('¡Listo! Tu teléfono quedó verificado.')),
    );
    await _cargarPerfil();
  }

  Future<void> _cerrarSesion() async {
    if (_cerrandoSesion) return;

    setState(() {
      _cerrandoSesion = true;
    });

    try {
      await ServicioNotificaciones.quitarToken(); // <-- nueva
      await ClienteApi.limpiarCache();
      await FirebaseAuth.instance.signOut();

      if (!mounted) return;

      // Elimina las pantallas anteriores del historial de navegación.
      Navigator.of(context).pushAndRemoveUntil<void>(
        MaterialPageRoute<void>(builder: (_) => const PantallaBienvenida()),
        (ruta) => false,
      );
    } catch (_) {
      if (!mounted) return;

      aviso(context, 'No se pudo cerrar la sesión. Inténtalo otra vez.');
    } finally {
      if (mounted) {
        setState(() {
          _cerrandoSesion = false;
        });
      }
    }
  }

  Future<void> _cargarPerfil({bool mostrarAvisoExito = false}) async {
    if (_cargandoPerfil || _guardandoFoto) return;

    setState(() {
      _cargandoPerfil = true;
      _errorPerfil = null;
    });

    try {
      final perfilRemoto = await RepositorioPerfil().leer();

      if (!mounted) return;

      if (perfilRemoto != null) {
        final nuevaCiudad = (perfilRemoto['ciudad'] ?? '').toString().trim();
        final nuevoSector = (perfilRemoto['sector'] ?? '').toString().trim();

        setState(() {
          _perfil = <String, dynamic>{..._perfil, ...perfilRemoto};
          _perfil.remove('foto');
          _perfil.remove('fotoBase64');
          final fotoRemota = perfilRemoto['foto'];
          _foto = fotoRemota is Uint8List ? fotoRemota : null;
          if (_foto != null) _perfil['foto'] = _foto;
          if (perfilRemoto.containsKey('fotoBase64')) {
            _perfil['fotoBase64'] = perfilRemoto['fotoBase64'];
          }
          if (nuevaCiudad.isNotEmpty) {
            _ciudad = nuevaCiudad;
          }
          if (nuevoSector.isNotEmpty) {
            _sector = nuevoSector;
          }
          _cargandoPerfil = false;
        });

        if (mostrarAvisoExito) {
          aviso(context, 'Perfil actualizado.');
        }
      } else {
        setState(() {
          _cargandoPerfil = false;
          if (_perfil.isEmpty) {
            _errorPerfil = 'No encontramos los datos de tu perfil.';
          }
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cargandoPerfil = false;
        _errorPerfil =
            'No pudimos sincronizar tu perfil desde el servidor. '
            'Revisa tu conexión e inténtalo nuevamente.';
      });
    }
  }

  void _seleccionarSeccion(int indice) {
    setState(() => _seccion = indice);
    _actualizarNotificacionesSinLeer();
    _actualizarSaldo();
    if (indice == 3) {
      _cargarPerfil();
      _verificarAdmin();
    }
  }

  Widget _perfilUsuario() {
    final uidActual = _uidActual;

    return VistaMiPerfil(
      perfil: _perfil,
      nombre: _nombre,
      uidActual: uidActual,
      foto: _foto,
      esPrestador: _esPrestador,
      estadoProveedor: _estadoProveedor,
      proveedorAprobado: _proveedorAprobado,
      esAdmin: _esAdmin,
      saldoCentavos: _saldoCentavos,
      cargandoPerfil: _cargandoPerfil,
      errorPerfil: _errorPerfil,
      guardandoFoto: _guardandoFoto,
      guardandoRol: _guardandoRol,
      cerrandoSesion: _cerrandoSesion,
      eliminandoCuenta: _eliminandoCuenta,
      alActualizarPerfil: () => _cargarPerfil(mostrarAvisoExito: true),
      alReintentarCarga: () => _cargarPerfil(),
      alEditarPerfil: _editarPerfil,
      alElegirFoto: _elegirFoto,
      alQuitarFoto: _quitarFoto,
      alVerResenas: () {
        if (uidActual.isEmpty) return;
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => PantallaPerfilPrestador(
              uidPrestador: uidActual,
              rol: _esPrestador
                  ? RolPerfilPublico.prestador
                  : RolPerfilPublico.solicitante,
              perfilInicial: _perfil,
            ),
          ),
        );
      },
      alVerificarTelefono: _verificarTelefono,
      alCambiarRol: _cambiarRol,
      alAbrirSolicitudProveedor: _abrirSolicitudProveedor,
      alAbrirSaldo: _abrirSaldo,
      alAbrirAdministrador: _abrirAdministrador,
      alAbrirTerminos: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const PantallaTerminos(
              modo: ModoTerminos.consulta,
              pestanaInicial: 0,
            ),
          ),
        );
      },
      alAbrirPrivacidad: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const PantallaTerminos(
              modo: ModoTerminos.consulta,
              pestanaInicial: 1,
            ),
          ),
        );
      },
      alAbrirAyuda: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const PantallaAyuda()),
        );
      },
      alCerrarSesion: _cerrarSesion,
      alEliminarCuenta: _eliminarCuenta,
    );
  }

  Widget _contenidoSeccion() {
    switch (_seccion) {
      case 1:
        return _misServicios();

      case 2:
        return _notificaciones();

      case 3:
        return _perfilUsuario();

      default:
        if (_esPrestador) {
          return VistaPrestador(
            key: ValueKey('prestador_$_uidActual'),
            uid: _uidActual,
            nombre: _nombre,
            ciudad: _ciudad,
            sector: _sector,
            latitud: _latitud,
            longitud: _longitud,
            disponibleParaTrabajar:
                RepositorioPerfil.estaDisponibleParaTrabajar(_perfil),
            alCambiarUbicacion: _cambiarUbicacion,
            alCambiarDisponibilidad: (valor) {
              if (!mounted) return;
              setState(() {
                _perfil = <String, dynamic>{
                  ..._perfil,
                  'disponibleParaTrabajar': valor,
                };
              });
            },
          );
        }

        return _inicioSolicitante();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ColoresApp.fondoGeneral,

      bottomNavigationBar: _BarraNavegacionInferiorHelpi(
        seccionActual: _seccion,
        notificacionesSinLeer: _notificacionesSinLeer,
        alSeleccionar: _seleccionarSeccion,
      ),

      body: SafeArea(
        child: Column(
          children: [
            BarraSuperiorHelpi(
              seccion: _seccion,
              rol: _esPrestador ? 'prestador' : 'solicitante',
              ciudad: _ciudad,
              sector: _sector,
              nombre: _nombre,
              foto: _foto,
              guardandoRol: _guardandoRol,
              notificacionesSinLeer: _notificacionesSinLeer,
              saldoCentavos: _saldoCentavos,
              alAbrirSaldo: _abrirSaldo,
              chatsSinLeer: _chatsSinLeer,
              alAbrirChats: Firebase.apps.isEmpty ? null : _abrirChats,
              alCambiarSeccion: _seleccionarSeccion,
              alCambiarRol: _cambiarRol,
              alCambiarUbicacion: _cambiarUbicacion,
              compactoUbicacion: _esPrestador,
            ),

            Expanded(
              child: LayoutBuilder(
                builder: (context, espacio) {
                  final compacto = espacio.maxWidth < 600;
                  final margen = compacto ? 16.0 : 20.0;

                  return SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      margen,
                      compacto ? 14 : 20,
                      margen,
                      margen,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _contenidoSeccion(),

                            const SizedBox(height: 24),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BarraNavegacionInferiorHelpi extends StatelessWidget {
  const _BarraNavegacionInferiorHelpi({
    required this.seccionActual,
    required this.notificacionesSinLeer,
    required this.alSeleccionar,
  });

  final int seccionActual;
  final int notificacionesSinLeer;
  final ValueChanged<int> alSeleccionar;

  @override
  Widget build(BuildContext context) {
    final destinos = <(IconData, IconData, String, bool)>[
      (Icons.home_outlined, Icons.home_rounded, 'Inicio', false),
      (Icons.work_outline_rounded, Icons.work_rounded, 'Mis servicios', false),
      (
        Icons.notifications_none_rounded,
        Icons.notifications_rounded,
        'Notificaciones',
        true,
      ),
      (Icons.person_outline_rounded, Icons.person_rounded, 'Mi perfil', false),
    ];

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: ColoresApp.blanco,
        border: Border(top: BorderSide(color: ColoresApp.bordeSuave)),
        boxShadow: [
          BoxShadow(
            color: Color(0x0A102847),
            blurRadius: 10,
            offset: Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 66,
          child: Row(
            children: [
              for (var i = 0; i < destinos.length; i++)
                Expanded(
                  child: _ItemNavegacionInferior(
                    icono: destinos[i].$1,
                    iconoActivo: destinos[i].$2,
                    etiqueta: destinos[i].$3,
                    activo: seccionActual == i,
                    contadorBadge: destinos[i].$4 ? notificacionesSinLeer : 0,
                    alTocar: () => alSeleccionar(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemNavegacionInferior extends StatelessWidget {
  const _ItemNavegacionInferior({
    required this.icono,
    required this.iconoActivo,
    required this.etiqueta,
    required this.activo,
    required this.contadorBadge,
    required this.alTocar,
  });

  final IconData icono;
  final IconData iconoActivo;
  final String etiqueta;
  final bool activo;
  final int contadorBadge;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final color = activo
        ? ColoresApp.turquesaPrincipal
        : ColoresApp.textoSecundario;

    return Semantics(
      button: true,
      selected: activo,
      label: contadorBadge > 0
          ? '$etiqueta ($contadorBadge sin leer)'
          : etiqueta,
      child: InkWell(
        onTap: alTocar,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(activo ? iconoActivo : icono, size: 23, color: color),
                  if (contadorBadge > 0)
                    Positioned(
                      top: -5,
                      right: -8,
                      child: Container(
                        key: const Key('badge_notificaciones_inferior'),
                        constraints: const BoxConstraints(
                          minWidth: 18,
                          minHeight: 18,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: ColoresApp.azulMarino,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: ColoresApp.blanco,
                            width: 1.5,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          contadorBadge > 9 ? '9+' : '$contadorBadge',
                          style: const TextStyle(
                            color: ColoresApp.blanco,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                etiqueta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: activo ? FontWeight.w700 : FontWeight.w500,
                  color: color,
                ),
              ),
              const SizedBox(height: 3),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: activo ? 24 : 0,
                height: 3,
                decoration: BoxDecoration(
                  color: ColoresApp.turquesaPrincipal,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

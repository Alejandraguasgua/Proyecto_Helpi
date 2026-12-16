import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../funcionalidades/notificaciones/datos/repositorio_notificaciones.dart';
import '../../funcionalidades/solicitudes/datos/repositorio_solicitudes.dart';
import '../tema/colores_app.dart';
import 'cliente_api.dart';
import 'configuracion_push.dart';
import 'navegacion_notificaciones.dart';

/// Manejador de nivel superior para mensajes FCM en segundo plano (Android).
/// Conserva el punto de entrada en compilaciones release y nunca usa BuildContext.
@pragma('vm:entry-point')
Future<void> manejadorSegundoPlanoHelpi(RemoteMessage mensaje) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {
    // Si ya está inicializado o no aplica en pruebas, continúa sin fallar.
  }
  // Cuando el mensaje incluye `notification`, Android muestra automáticamente el aviso
  // en el canal `helpi_notificaciones`, evitando duplicados.
}

/// Estado normalizado de permisos y soporte de notificaciones push.
enum EstadoPermisoPush {
  desconocido,
  pendiente,
  concedido,
  rechazado,
  bloqueado,
  incompatible,
  sinVapid,
}

/// Evento emitido cuando llega o se actualiza una notificación push en primer plano.
class EventoNotificacionPush {
  const EventoNotificacionPush({
    required this.datos,
    this.titulo,
    this.cuerpo,
  });

  final Map<String, dynamic> datos;
  final String? titulo;
  final String? cuerpo;
}

/// Mensaje normalizado independiente de Firebase para facilitar pruebas unitarias y de widgets.
class MensajePushHelpi {
  const MensajePushHelpi({
    this.titulo,
    this.cuerpo,
    this.datos = const <String, dynamic>{},
  });

  factory MensajePushHelpi.desdeRemoteMessage(RemoteMessage mensaje) {
    return MensajePushHelpi(
      titulo: mensaje.notification?.title ?? mensaje.data['titulo']?.toString(),
      cuerpo: mensaje.notification?.body ?? mensaje.data['mensaje']?.toString(),
      datos: Map<String, dynamic>.from(mensaje.data),
    );
  }

  final String? titulo;
  final String? cuerpo;
  final Map<String, dynamic> datos;

  String get notificacionId =>
      (datos['notificacionId'] ?? datos['id'] ?? '').toString().trim();

  String get solicitudId => (datos['solicitudId'] ?? '').toString().trim();

  String get tipo => (datos['tipo'] ?? '').toString().trim();

  String get destinatarioUid =>
      (datos['destinatarioUid'] ?? datos['uid'] ?? '').toString().trim();
}

/// Abstracción del cliente FCM para pruebas deterministas sin Firebase real.
abstract class AdaptadorFcm {
  Future<bool> esCompatible();
  Future<AuthorizationStatus> obtenerEstadoPermiso();
  Future<AuthorizationStatus> solicitarPermiso();
  Future<void> registrar({String? vapidKey, String? serviceWorkerScriptPath});
  Future<void> desregistrar();
  Stream<String> get alRegistrarToken;
  Stream<MensajePushHelpi> get alRecibirEnPrimerPlano;
  Stream<MensajePushHelpi> get alAbrirDesdeSegundoPlano;
  Future<MensajePushHelpi?> obtenerMensajeInicial();
  Future<bool> abrirAjustesSistema();
}

class AdaptadorFcmFirebase implements AdaptadorFcm {
  static const MethodChannel _canalAndroid = MethodChannel(
    ConfiguracionPush.canalMetodoAndroid,
  );

  @override
  Future<bool> esCompatible() async {
    try {
      return await FirebaseMessaging.instance.isSupported();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<AuthorizationStatus> obtenerEstadoPermiso() async {
    final settings = await FirebaseMessaging.instance.getNotificationSettings();
    return settings.authorizationStatus;
  }

  @override
  Future<AuthorizationStatus> solicitarPermiso() async {
    final settings = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    return settings.authorizationStatus;
  }

  @override
  Future<void> registrar({
    String? vapidKey,
    String? serviceWorkerScriptPath,
  }) {
    return FirebaseMessaging.instance.register(
      vapidKey: vapidKey,
      serviceWorkerScriptPath: serviceWorkerScriptPath,
    );
  }

  @override
  Future<void> desregistrar() {
    return FirebaseMessaging.instance.unregister();
  }

  @override
  Stream<String> get alRegistrarToken => FirebaseMessaging.instance.onRegistered;

  @override
  Stream<MensajePushHelpi> get alRecibirEnPrimerPlano =>
      FirebaseMessaging.onMessage.map(MensajePushHelpi.desdeRemoteMessage);

  @override
  Stream<MensajePushHelpi> get alAbrirDesdeSegundoPlano =>
      FirebaseMessaging.onMessageOpenedApp.map(
        MensajePushHelpi.desdeRemoteMessage,
      );

  @override
  Future<MensajePushHelpi?> obtenerMensajeInicial() async {
    final inicial = await FirebaseMessaging.instance.getInitialMessage();
    return inicial == null
        ? null
        : MensajePushHelpi.desdeRemoteMessage(inicial);
  }

  @override
  Future<bool> abrirAjustesSistema() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    try {
      final resultado = await _canalAndroid.invokeMethod<bool>(
        'abrirAjustesNotificaciones',
      );
      return resultado == true;
    } catch (_) {
      return false;
    }
  }
}

/// Abstracción del registro/desvinculación de tokens en el backend autenticado.
abstract class RepositorioDispositivos {
  Future<void> registrarDispositivo({
    required String token,
    required String plataforma,
    String? tokenAnterior,
  });

  Future<void> desvincularDispositivo({required String token});
}

class RepositorioDispositivosApi implements RepositorioDispositivos {
  RepositorioDispositivosApi({ClienteApi? api}) : _api = api ?? ClienteApi();

  final ClienteApi _api;

  @override
  Future<void> registrarDispositivo({
    required String token,
    required String plataforma,
    String? tokenAnterior,
  }) async {
    await _api.enviar(
      'POST',
      '/dispositivos',
      datos: <String, dynamic>{
        'token': token,
        'plataforma': plataforma,
        if (tokenAnterior != null && tokenAnterior.isNotEmpty)
          'tokenAnterior': tokenAnterior,
      },
    );
  }

  @override
  Future<void> desvincularDispositivo({required String token}) async {
    await _api.enviar(
      'DELETE',
      '/dispositivos',
      datos: <String, dynamic>{'token': token},
    );
  }
}

class ServicioNotificaciones {
  /// Se conectan en MaterialApp (ver main.dart).
  static final navegador = GlobalKey<NavigatorState>();
  static final mensajes = GlobalKey<ScaffoldMessengerState>();

  /// Estado reactivo del permiso de notificaciones para la interfaz.
  static final ValueNotifier<EstadoPermisoPush> estadoPermiso =
      ValueNotifier<EstadoPermisoPush>(EstadoPermisoPush.desconocido);

  static final StreamController<EventoNotificacionPush> _controladorEventos =
      StreamController<EventoNotificacionPush>.broadcast();

  /// Eventos de llegada en primer plano para actualizar campanita y lista interna.
  static Stream<EventoNotificacionPush> get eventosActualizacion =>
      _controladorEventos.stream;

  static const String _claveTokenUltimo = 'helpi_fcm_token_ultimo';
  static const String _claveUidUltimo = 'helpi_fcm_uid_ultimo';
  static const String _clavePendienteBorrar = 'helpi_fcm_desvinculacion_pendiente';
  static const String _prefijoPromptMostrado = 'helpi_fcm_prompt_visto_';

  static AdaptadorFcm _adaptador = AdaptadorFcmFirebase();
  static RepositorioDispositivos _dispositivos = RepositorioDispositivosApi();
  static RepositorioSolicitudes? _repoSolicitudesPrueba;
  static RepositorioNotificaciones? _repoNotifPrueba;
  static bool _esWeb = kIsWeb;
  static TargetPlatform _plataforma = defaultTargetPlatform;
  static String? Function()? _proveedorUid;
  static Stream<String?>? _flujoAuthPrueba;

  static bool _iniciado = false;
  static int _generacionSesion = 0;
  static String? _tokenActual;
  static String? _uidActivo;
  static MensajePushHelpi? _notificacionPendiente;
  static final Set<String> _idsProcesados = <String>{};

  static StreamSubscription<String?>? _subAuth;
  static StreamSubscription<String>? _subToken;
  static StreamSubscription<MensajePushHelpi>? _subPrimerPlano;
  static StreamSubscription<MensajePushHelpi>? _subApertura;

  @visibleForTesting
  static void configurarParaPruebas({
    required AdaptadorFcm adaptador,
    required RepositorioDispositivos dispositivos,
    RepositorioSolicitudes? repositorioSolicitudes,
    RepositorioNotificaciones? repositorioNotificaciones,
    bool esWeb = false,
    TargetPlatform plataforma = TargetPlatform.android,
    String? Function()? proveedorUid,
    Stream<String?>? flujoAuth,
  }) {
    _cancelarSuscripciones();
    _adaptador = adaptador;
    _dispositivos = dispositivos;
    _repoSolicitudesPrueba = repositorioSolicitudes;
    _repoNotifPrueba = repositorioNotificaciones;
    _esWeb = esWeb;
    _plataforma = plataforma;
    _proveedorUid = proveedorUid;
    _flujoAuthPrueba = flujoAuth;
    _iniciado = false;
    _generacionSesion = 0;
    _tokenActual = null;
    _uidActivo = null;
    _notificacionPendiente = null;
    _idsProcesados.clear();
    estadoPermiso.value = EstadoPermisoPush.desconocido;
    NavegacionNotificaciones.reiniciarEstado();
  }

  static void _cancelarSuscripciones() {
    _subAuth?.cancel();
    _subToken?.cancel();
    _subPrimerPlano?.cancel();
    _subApertura?.cancel();
    _subAuth = null;
    _subToken = null;
    _subPrimerPlano = null;
    _subApertura = null;
  }

  static String get _nombrePlataforma {
    if (_esWeb) return 'web';
    switch (_plataforma) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.iOS:
        return 'ios';
      default:
        return 'desconocida';
    }
  }

  static String? _obtenerUidActual() {
    if (_proveedorUid != null) return _proveedorUid!();
    if (Firebase.apps.isEmpty) return null;
    return FirebaseAuth.instance.currentUser?.uid;
  }

  /// Inicializa listeners de FCM (Android y Web) sin bloquear la app si falta VAPID
  /// o si el navegador no es compatible. En Web nunca solicita permiso automáticamente.
  static Future<void> iniciar() async {
    if (_iniciado) return;
    _iniciado = true;

    try {
      final compatible = await _adaptador.esCompatible();
      if (!compatible) {
        estadoPermiso.value = EstadoPermisoPush.incompatible;
        return;
      }

      if (_esWeb && !ConfiguracionPush.tieneVapidWeb) {
        estadoPermiso.value = EstadoPermisoPush.sinVapid;
        debugPrint(
          '[Push] Clave pública VAPID no configurada (HELPI_FCM_VAPID_KEY). '
          'Las notificaciones push web permanecen en espera sin afectar el resto de Helpi.',
        );
        // Aun sin VAPID, capturamos posible navegación desde parámetros de URL web.
        _capturarNotificacionDesdeUrlWeb();
        return;
      }

      await _actualizarEstadoPermiso();

      // Escucha de tokens (inicial y renovaciones) sin duplicar suscripciones.
      _subToken = _adaptador.alRegistrarToken.listen((nuevoToken) {
        _sincronizarTokenConBackend(nuevoToken);
      });

      // Escucha de sesión autenticada.
      final flujoUid =
          _flujoAuthPrueba ??
          (Firebase.apps.isNotEmpty
              ? FirebaseAuth.instance.authStateChanges().map((u) => u?.uid)
              : const Stream<String?>.empty());

      _subAuth = flujoUid.listen((uid) {
        _manejarCambioSesion(uid);
      });

      // App abierta (primer plano).
      _subPrimerPlano = _adaptador.alRecibirEnPrimerPlano.listen(
        _enPrimerPlano,
      );

      // App en segundo plano y el usuario toca la notificación.
      _subApertura = _adaptador.alAbrirDesdeSegundoPlano.listen(
        _alTocarNotificacion,
      );

      // App cerrada y el usuario toca la notificación.
      final inicial = await _adaptador.obtenerMensajeInicial();
      if (inicial != null) {
        _notificacionPendiente = inicial;
      }

      if (_esWeb) {
        _capturarNotificacionDesdeUrlWeb();
      }

      // Si ya hay usuario autenticado y permiso concedido, registra el token ahora.
      final uidActual = _obtenerUidActual();
      if (uidActual != null && uidActual.isNotEmpty) {
        await _manejarCambioSesion(uidActual);
      }
    } catch (error) {
      debugPrint('[Push] Inicialización omitida por entorno: $error');
    }
  }

  static void _capturarNotificacionDesdeUrlWeb() {
    if (!_esWeb) return;
    try {
      final params = Uri.base.queryParameters;
      final solicitudId = (params['solicitudId'] ?? '').trim();
      final notifTipo = (params['notifTipo'] ?? '').trim();
      final notificacionId = (params['notificacionId'] ?? '').trim();
      if (solicitudId.isNotEmpty || notificacionId.isNotEmpty) {
        _notificacionPendiente = MensajePushHelpi(
          datos: <String, dynamic>{
            if (notifTipo.isNotEmpty) 'tipo': notifTipo,
            if (solicitudId.isNotEmpty) 'solicitudId': solicitudId,
            if (notificacionId.isNotEmpty) 'notificacionId': notificacionId,
          },
        );
      }
    } catch (_) {
      // Ignora si Uri.base no tiene parámetros.
    }
  }

  static Future<EstadoPermisoPush> _actualizarEstadoPermiso() async {
    if (_esWeb && !ConfiguracionPush.tieneVapidWeb) {
      estadoPermiso.value = EstadoPermisoPush.sinVapid;
      return estadoPermiso.value;
    }

    try {
      final compatible = await _adaptador.esCompatible();
      if (!compatible) {
        estadoPermiso.value = EstadoPermisoPush.incompatible;
        return estadoPermiso.value;
      }

      final estado = await _adaptador.obtenerEstadoPermiso();
      estadoPermiso.value = _mapearAutorizacion(estado);
    } catch (_) {
      estadoPermiso.value = EstadoPermisoPush.pendiente;
    }

    return estadoPermiso.value;
  }

  static EstadoPermisoPush _mapearAutorizacion(AuthorizationStatus estado) {
    switch (estado) {
      case AuthorizationStatus.authorized:
      case AuthorizationStatus.provisional:
        return EstadoPermisoPush.concedido;
      case AuthorizationStatus.deniedPermanently:
        return EstadoPermisoPush.bloqueado;
      case AuthorizationStatus.denied:
        return EstadoPermisoPush.rechazado;
      case AuthorizationStatus.notDetermined:
        return EstadoPermisoPush.pendiente;
    }
  }

  static Future<void> _manejarCambioSesion(String? uid) async {
    final limpio = uid?.trim() ?? '';
    if (limpio == (_uidActivo ?? '')) return;

    _generacionSesion += 1;
    final generacion = _generacionSesion;

    if (limpio.isEmpty) {
      _uidActivo = null;
      _notificacionPendiente = null;
      _idsProcesados.clear();
      return;
    }

    _uidActivo = limpio;
    await _procesarDesvinculacionPendiente();

    if (generacion != _generacionSesion) return;

    final permiso = await _actualizarEstadoPermiso();
    if (generacion != _generacionSesion) return;

    if (permiso == EstadoPermisoPush.concedido) {
      await _registrarDispositivoActual(generacion);
    }
  }

  /// Solicita permisos de notificaciones (como consecuencia de una acción explícita
  /// en Web o tras confirmar el diálogo explicativo en Android 13+).
  static Future<EstadoPermisoPush> solicitarPermisoYRegistrar() async {
    if (_esWeb && !ConfiguracionPush.tieneVapidWeb) {
      estadoPermiso.value = EstadoPermisoPush.sinVapid;
      return estadoPermiso.value;
    }

    final compatible = await _adaptador.esCompatible();
    if (!compatible) {
      estadoPermiso.value = EstadoPermisoPush.incompatible;
      return estadoPermiso.value;
    }

    final estadoPrevio = await _adaptador.obtenerEstadoPermiso();
    final resultado = await _adaptador.solicitarPermiso();

    if (resultado == AuthorizationStatus.authorized ||
        resultado == AuthorizationStatus.provisional) {
      estadoPermiso.value = EstadoPermisoPush.concedido;
      await _registrarDispositivoActual(_generacionSesion);
    } else if (resultado == AuthorizationStatus.deniedPermanently ||
        (estadoPrevio == AuthorizationStatus.denied &&
            resultado == AuthorizationStatus.denied)) {
      // Ya había sido denegado permanentemente o repetidamente: el sistema lo bloquea.
      estadoPermiso.value = EstadoPermisoPush.bloqueado;
    } else {
      estadoPermiso.value = EstadoPermisoPush.rechazado;
    }

    return estadoPermiso.value;
  }

  /// Muestra el diálogo explicativo de Helpi antes de pedir el permiso del sistema.
  /// En Android se muestra como máximo una vez por cuenta (a menos que `forzar: true`).
  /// En Web solo debe invocarse por acción explícita del usuario (`forzar: true`).
  static Future<EstadoPermisoPush> mostrarDialogoPermisoSiCorresponde(
    BuildContext context, {
    required String? uid,
    bool forzar = false,
  }) async {
    final permisoActual = await _actualizarEstadoPermiso();
    if (permisoActual == EstadoPermisoPush.concedido ||
        permisoActual == EstadoPermisoPush.incompatible ||
        permisoActual == EstadoPermisoPush.sinVapid) {
      return permisoActual;
    }

    if (!forzar && _esWeb) {
      // En Web nunca pedimos permisos automáticamente al cargar la página.
      return permisoActual;
    }

    final idUsuario = (uid ?? _obtenerUidActual() ?? '').trim();
    if (!forzar && idUsuario.isNotEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        if (prefs.getBool('$_prefijoPromptMostrado$idUsuario') == true) {
          return permisoActual;
        }
        await prefs.setBool('$_prefijoPromptMostrado$idUsuario', true);
      } catch (_) {}
    }

    if (!context.mounted) return permisoActual;

    final activar = await showDialog<bool>(
      context: context,
      builder: (dialogo) => AlertDialog(
        icon: const Icon(
          Icons.notifications_active_outlined,
          color: ColoresApp.verdeAzulado,
          size: 40,
        ),
        title: const Text('Activa las notificaciones'),
        content: const Text(
          'Recibe avisos sobre tus servicios, nuevas solicitudes cercanas '
          'y actualizaciones importantes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogo, false),
            child: const Text('Ahora no'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogo, true),
            child: const Text('Activar notificaciones'),
          ),
        ],
      ),
    );

    if (activar != true) {
      return estadoPermiso.value;
    }

    return solicitarPermisoYRegistrar();
  }

  /// Abre los ajustes de notificaciones del dispositivo Android cuando el usuario
  /// bloqueó los permisos y desea habilitarlos posteriormente.
  static Future<bool> abrirAjustesDispositivo() {
    return _adaptador.abrirAjustesSistema();
  }

  /// Llamado desde `PantallaInicio` una vez restaurada la sesión autenticada.
  static Future<void> alIniciarSesionEnInicio(
    BuildContext context, {
    required String? uid,
  }) async {
    final idUsuario = (uid ?? '').trim();
    if (idUsuario.isEmpty) return;

    await _manejarCambioSesion(idUsuario);
    if (!context.mounted) return;

    await procesarPendienteSiCorresponde(context, uidAutenticado: idUsuario);
    if (!context.mounted) return;

    if (!_esWeb) {
      await mostrarDialogoPermisoSiCorresponde(context, uid: idUsuario);
    }
  }

  /// Procesa una notificación que abrió la app (desde cerrada, segundo plano o URL web).
  static Future<ResultadoNavegacionNotificacion?> procesarPendienteSiCorresponde(
    BuildContext context, {
    required String? uidAutenticado,
  }) async {
    final pendiente = _notificacionPendiente;
    if (pendiente == null) return null;

    _notificacionPendiente = null;
    return NavegacionNotificaciones.abrir(
      context: context,
      datos: <String, dynamic>{
        ...pendiente.datos,
        if (pendiente.titulo != null) 'titulo': pendiente.titulo,
        if (pendiente.cuerpo != null) 'mensaje': pendiente.cuerpo,
      },
      uidAutenticado: uidAutenticado,
      repositorioSolicitudes: _repoSolicitudesPrueba,
      repositorioNotificaciones: _repoNotifPrueba,
      alActualizarLectura: () {
        _controladorEventos.add(EventoNotificacionPush(datos: pendiente.datos));
      },
    );
  }

  static Future<void> _registrarDispositivoActual(int generacion) async {
    if (generacion != _generacionSesion) return;
    if (_esWeb && !ConfiguracionPush.tieneVapidWeb) return;

    try {
      await _adaptador.registrar(
        vapidKey: _esWeb ? ConfiguracionPush.vapidKeyWeb : null,
        serviceWorkerScriptPath: _esWeb ? '/firebase-messaging-sw.js' : null,
      );
    } catch (error) {
      debugPrint('[Push] No se pudo solicitar el registro del dispositivo: $error');
    }
  }

  static Future<void> _sincronizarTokenConBackend(String nuevoToken) async {
    final token = nuevoToken.trim();
    if (token.length < 20) return;

    final uid = _obtenerUidActual()?.trim() ?? _uidActivo ?? '';
    if (uid.isEmpty) return;

    final generacion = _generacionSesion;
    String? tokenAnterior;

    try {
      final prefs = await SharedPreferences.getInstance();
      final guardado = prefs.getString(_claveTokenUltimo);
      final uidGuardado = prefs.getString(_claveUidUltimo);
      if (guardado != null && guardado != token && uidGuardado == uid) {
        tokenAnterior = guardado;
      }
    } catch (_) {}

    if (generacion != _generacionSesion) return;

    // Reintento controlado (máximo 2 intentos) para errores transitorios.
    for (var intento = 0; intento < 2; intento += 1) {
      if (generacion != _generacionSesion) return;
      try {
        await _dispositivos.registrarDispositivo(
          token: token,
          plataforma: _nombrePlataforma,
          tokenAnterior: tokenAnterior,
        );
        if (generacion != _generacionSesion) return;

        _tokenActual = token;
        debugPrint(
          '[Push] Dispositivo $_nombrePlataforma registrado '
          '(${ConfiguracionPush.enmascararToken(token)})',
        );
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_claveTokenUltimo, token);
          await prefs.setString(_claveUidUltimo, uid);
          await prefs.remove(_clavePendienteBorrar);
        } catch (_) {}
        return;
      } catch (error) {
        if (intento == 1) {
          debugPrint('[Push] No se pudo registrar el token en el servidor: $error');
        }
      }
    }
  }

  static Future<void> _procesarDesvinculacionPendiente() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final pendiente = prefs.getString(_clavePendienteBorrar);
      if (pendiente == null || pendiente.length < 20) return;
      await _dispositivos.desvincularDispositivo(token: pendiente);
      await prefs.remove(_clavePendienteBorrar);
    } catch (_) {
      // Si sigue sin conexión, se reintentará en el próximo inicio de sesión.
    }
  }

  /// Llamar antes de cerrar sesión o eliminar la cuenta:
  /// desvincula este dispositivo del usuario actual, limpia navegación pendiente
  /// e invalida el token local sin afectar los demás dispositivos del usuario.
  static Future<void> quitarToken() async {
    _generacionSesion += 1;
    _uidActivo = null;
    _notificacionPendiente = null;
    _idsProcesados.clear();

    String? tokenADesvincular = _tokenActual;
    try {
      final prefs = await SharedPreferences.getInstance();
      tokenADesvincular ??= prefs.getString(_claveTokenUltimo);
      await prefs.remove(_claveTokenUltimo);
      await prefs.remove(_claveUidUltimo);
    } catch (_) {}

    _tokenActual = null;

    if (tokenADesvincular != null && tokenADesvincular.length >= 20) {
      try {
        await _dispositivos.desvincularDispositivo(token: tokenADesvincular);
      } catch (_) {
        // Sin conexión: guarda para desvincular apenas recupere conectividad.
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_clavePendienteBorrar, tokenADesvincular);
        } catch (_) {}
      }
    }

    if (_esWeb && !ConfiguracionPush.tieneVapidWeb) return;

    try {
      final compatible = await _adaptador.esCompatible();
      if (compatible) {
        await _adaptador.desregistrar();
      }
    } catch (error) {
      debugPrint('[Push] No se pudo desregistrar el token local: $error');
    }
  }

  static void _enPrimerPlano(MensajePushHelpi mensaje) {
    final uidActual = (_obtenerUidActual() ?? _uidActivo ?? '').trim();
    if (uidActual.isEmpty) return;

    // Protección contra avisos dirigidos a otra cuenta.
    if (mensaje.destinatarioUid.isNotEmpty &&
        mensaje.destinatarioUid != uidActual) {
      return;
    }

    // Deduplicación por identificador de notificación.
    final idDedup = mensaje.notificacionId;
    if (idDedup.isNotEmpty) {
      if (!_idsProcesados.add(idDedup)) return;
      if (_idsProcesados.length > 100) {
        _idsProcesados.remove(_idsProcesados.first);
      }
    }

    // Actualiza campanita y lista interna de notificaciones.
    _controladorEventos.add(
      EventoNotificacionPush(
        datos: mensaje.datos,
        titulo: mensaje.titulo,
        cuerpo: mensaje.cuerpo,
      ),
    );

    final titulo = (mensaje.titulo ?? '').trim();
    final cuerpo = (mensaje.cuerpo ?? '').trim();
    if (titulo.isEmpty && cuerpo.isEmpty) return;

    mensajes.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: ColoresApp.azulMarino,
          duration: const Duration(seconds: 5),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (titulo.isNotEmpty)
                Text(
                  titulo,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              if (cuerpo.isNotEmpty)
                Text(cuerpo, style: const TextStyle(color: Colors.white)),
            ],
          ),
          action: SnackBarAction(
            label: 'Ver',
            textColor: ColoresApp.verdeMenta,
            onPressed: () => _alTocarNotificacion(mensaje),
          ),
        ),
      );
  }

  static void _alTocarNotificacion(MensajePushHelpi mensaje) {
    final contexto = navegador.currentContext;
    final uidActual = (_obtenerUidActual() ?? _uidActivo ?? '').trim();

    if (contexto == null || !contexto.mounted || uidActual.isEmpty) {
      _notificacionPendiente = mensaje;
      return;
    }

    NavegacionNotificaciones.abrir(
      context: contexto,
      datos: <String, dynamic>{
        ...mensaje.datos,
        if (mensaje.titulo != null) 'titulo': mensaje.titulo,
        if (mensaje.cuerpo != null) 'mensaje': mensaje.cuerpo,
      },
      uidAutenticado: uidActual,
      repositorioSolicitudes: _repoSolicitudesPrueba,
      repositorioNotificaciones: _repoNotifPrueba,
      alActualizarLectura: () {
        _controladorEventos.add(EventoNotificacionPush(datos: mensaje.datos));
      },
    );
  }
}

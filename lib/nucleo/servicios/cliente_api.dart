import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'configuracion_api.dart';
import 'servicio_notificaciones.dart';

class ErrorApiHelpi implements Exception {
  const ErrorApiHelpi({
    required this.mensaje,
    this.codigoEstado,
    this.codigoError,
    this.ruta,
    this.esErrorConexion = false,
    this.esTiempoAgotado = false,
  });

  final String mensaje;
  final int? codigoEstado;
  final String? codigoError;
  final String? ruta;
  final bool esErrorConexion;
  final bool esTiempoAgotado;

  bool get esFaltaAceptacionTerminos =>
      codigoEstado == 403 &&
      mensaje.contains('Debes aceptar los Términos y condiciones');

  @override
  String toString() => mensaje;
}

typedef ProveedorClienteHttp = http.Client Function();
typedef ProveedorTokenApi = Future<String?> Function({bool forzarRefresco});
typedef RelojApi = DateTime Function();

class ClienteApi {
  ClienteApi({
    ProveedorClienteHttp? crearCliente,
    this._obtenerToken,
    this._urlBase,
    RelojApi? reloj,
  }) : _crearCliente = crearCliente ?? http.Client.new,
       _reloj = reloj ?? DateTime.now;

  static String get base => ConfiguracionApi.urlBase;

  static int _fallosConsecutivos = 0;
  static DateTime? _pausaHasta;

  final ProveedorClienteHttp _crearCliente;
  final ProveedorTokenApi? _obtenerToken;
  final String? _urlBase;
  final RelojApi _reloj;

  String get _baseActiva => _urlBase ?? ConfiguracionApi.urlBase;

  @visibleForTesting
  static void reiniciarEstadoConexion() {
    _fallosConsecutivos = 0;
    _pausaHasta = null;
    _avisoSinConexionMostrado = false;
  }

  // ---------------------------------------------------------------------------
  // Modo sin conexión
  //
  // Cada respuesta correcta de un GET se guarda en el dispositivo
  // (shared_preferences), separada por usuario. Si luego no hay internet o el
  // servidor no responde, se devuelve la última copia guardada con
  // `_sinConexion: true`, y se avisa una vez con una barra inferior.
  // Las acciones (POST, PATCH, DELETE) necesitan conexión.
  // ---------------------------------------------------------------------------

  static const _prefijoCache = 'helpi_cache_api|';
  static const _maximoBytesCache = 300 * 1024;
  static bool _avisoSinConexionMostrado = false;

  static String _claveCache(
    String uid,
    String ruta,
    Map<String, String>? consulta,
  ) {
    final parametros = (consulta?.entries.toList() ?? [])
      ..sort((a, b) => a.key.compareTo(b.key));
    final textoConsulta = parametros.map((e) => '${e.key}=${e.value}').join('&');
    return '$_prefijoCache$uid|$ruta?$textoConsulta';
  }

  static Future<void> _guardarCache(String clave, String cuerpo) async {
    if (cuerpo.length > _maximoBytesCache) return;
    try {
      final preferencias = await SharedPreferences.getInstance();
      await preferencias.setString(
        clave,
        jsonEncode({
          'guardado': DateTime.now().toIso8601String(),
          'cuerpo': cuerpo,
        }),
      );
    } catch (_) {
      // El almacenamiento local es opcional.
    }
  }

  static Future<Map<String, dynamic>?> _leerCache(String clave) async {
    try {
      final preferencias = await SharedPreferences.getInstance();
      final texto = preferencias.getString(clave);
      if (texto == null) return null;

      final envoltura = jsonDecode(texto) as Map<String, dynamic>;
      final contenido = jsonDecode(envoltura['cuerpo'] as String);
      if (contenido is! Map<String, dynamic>) return null;

      return {
        ...contenido,
        '_sinConexion': true,
        '_guardadoEn': envoltura['guardado'],
      };
    } catch (_) {
      return null;
    }
  }

  /// Borra las copias locales (por ejemplo, al cerrar sesión).
  static Future<void> limpiarCache() async {
    try {
      final preferencias = await SharedPreferences.getInstance();
      for (final clave in preferencias.getKeys().toList()) {
        if (clave.startsWith(_prefijoCache)) await preferencias.remove(clave);
      }
    } catch (_) {}
  }

  static void _avisarSinConexion() {
    if (_avisoSinConexionMostrado) return;
    _avisoSinConexionMostrado = true;

    ServicioNotificaciones.mensajes.currentState?.showSnackBar(
      const SnackBar(
        duration: Duration(seconds: 6),
        content: Text(
          'Sin conexión: estás viendo la última información guardada. '
          'Las acciones se podrán hacer cuando vuelva la conexión.',
        ),
      ),
    );
  }

  /// Si es un GET con copia guardada, la devuelve; si no, lanza el error.
  Future<Map<String, dynamic>> _respaldoSinConexion(
    String metodo,
    String? claveCache,
    ErrorApiHelpi error,
  ) async {
    if (metodo == 'GET' && claveCache != null) {
      final guardado = await _leerCache(claveCache);
      if (guardado != null) {
        _avisarSinConexion();
        return guardado;
      }
    }
    throw error;
  }

  String? _uidActualSeguro() {
    if (_obtenerToken != null) return null;
    try {
      if (Firebase.apps.isEmpty) return null;
      return FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> enviar(
    String metodo,
    String ruta, {
    Map<String, dynamic>? datos,
    Map<String, String>? consulta,
    bool silenciosa = false,
    bool permitirReintento = true,
  }) async {
    final ahora = _reloj();
    final metodoNormalizado = metodo.toUpperCase();
    final uid = _uidActualSeguro();
    final claveCache = metodoNormalizado == 'GET' && uid != null
        ? _claveCache(uid, ruta, consulta)
        : null;

    // En consultas automáticas en segundo plano, evita saturar con peticiones
    // repetitivas mientras el servidor acaba de fallar por conexión.
    if (silenciosa && _pausaHasta != null && ahora.isBefore(_pausaHasta!)) {
      return await _respaldoSinConexion(
        metodoNormalizado,
        claveCache,
        ErrorApiHelpi(
          mensaje:
              'No se pudo conectar con el servidor en este momento. '
              'Revisa tu conexión e inténtalo nuevamente.',
          ruta: ruta,
          esErrorConexion: true,
        ),
      );
    }

    final urlBase = _baseActiva;
    final esLocal = ConfiguracionApi.esUrlLocal(urlBase);
    final tiempoEspera = silenciosa
        ? Duration(seconds: esLocal ? 8 : 20)
        : Duration(seconds: esLocal ? 15 : 45);

    String token;
    try {
      token = await _solicitarToken(
        forzarRefresco: false,
        metodo: metodoNormalizado,
        claveCache: claveCache,
        ruta: ruta,
      );
    } on _ErrorConRespaldoCache catch (respaldo) {
      return respaldo.datos;
    }

    var tokenRenovado = false;
    var intento = 0;

    while (true) {
      intento += 1;

      try {
        final resultado = await _ejecutarPeticion(
          metodo: metodoNormalizado,
          urlBase: urlBase,
          ruta: ruta,
          token: token,
          tiempoEspera: tiempoEspera,
          claveCache: claveCache,
          datos: datos,
          consulta: consulta,
        );
        _registrarExitoConexion();
        return resultado;
      } on ErrorApiHelpi catch (error) {
        // Si el servidor devolvió cualquier respuesta HTTP válida, está alcanzable.
        if (error.codigoEstado != null) {
          _registrarExitoConexion();
        }

        // Ante 401, renueva el token una vez (ej. expirado o claim recién asignada).
        if (error.codigoEstado == 401 && !tokenRenovado) {
          tokenRenovado = true;
          try {
            token = await _solicitarToken(
              forzarRefresco: true,
              metodo: metodoNormalizado,
              claveCache: claveCache,
              ruta: ruta,
            );
          } on _ErrorConRespaldoCache catch (respaldo) {
            return respaldo.datos;
          }
          continue;
        }

        // Reintento controlado solo para lecturas GET frente a 502/503/504 transitorios.
        final puedeReintentar5xx =
            permitirReintento &&
            !silenciosa &&
            metodoNormalizado == 'GET' &&
            intento == 1 &&
            (error.codigoEstado == 502 ||
                error.codigoEstado == 503 ||
                error.codigoEstado == 504);

        if (puedeReintentar5xx) {
          await Future<void>.delayed(const Duration(seconds: 2));
          continue;
        }

        rethrow;
      } on TimeoutException {
        final puedeReintentarTimeout =
            permitirReintento &&
            !silenciosa &&
            metodoNormalizado == 'GET' &&
            intento == 1;

        if (puedeReintentarTimeout) {
          await Future<void>.delayed(const Duration(seconds: 2));
          continue;
        }

        _registrarFalloConexion();
        debugPrint('[ClienteApi] Tiempo agotado en $metodoNormalizado $ruta');
        return await _respaldoSinConexion(
          metodoNormalizado,
          claveCache,
          ErrorApiHelpi(
            mensaje:
                'El servidor tardó demasiado en responder. '
                'Revisa tu conexión e inténtalo nuevamente.',
            ruta: ruta,
            esErrorConexion: true,
            esTiempoAgotado: true,
          ),
        );
      } on http.ClientException {
        _registrarFalloConexion();
        _registrarDiagnosticoRed(urlBase, ruta);
        return await _respaldoSinConexion(
          metodoNormalizado,
          claveCache,
          ErrorApiHelpi(
            mensaje:
                'No se pudo conectar con el servidor de Helpi. '
                'Comprueba tu conexión e inténtalo nuevamente.',
            ruta: ruta,
            esErrorConexion: true,
          ),
        );
      }
    }
  }

  Future<String> _solicitarToken({
    required bool forzarRefresco,
    required String metodo,
    required String? claveCache,
    required String ruta,
  }) async {
    if (_obtenerToken != null) {
      final tokenPersonalizado = await _obtenerToken(
        forzarRefresco: forzarRefresco,
      );
      if (tokenPersonalizado == null || tokenPersonalizado.isEmpty) {
        throw const ErrorApiHelpi(
          mensaje: 'No se pudo validar tu sesión. Vuelve a iniciar sesión.',
          codigoEstado: 401,
        );
      }
      return tokenPersonalizado;
    }

    final usuario = FirebaseAuth.instance.currentUser;

    if (usuario == null) {
      throw const ErrorApiHelpi(
        mensaje: 'Inicia sesión para continuar.',
        codigoEstado: 401,
      );
    }

    String? token;
    try {
      token = await usuario.getIdToken(forzarRefresco);
    } catch (_) {
      // Sin internet Firebase no puede renovar la sesión: usa la copia guardada si existe.
      if (metodo == 'GET' && claveCache != null) {
        final guardado = await _leerCache(claveCache);
        if (guardado != null) {
          _avisarSinConexion();
          throw _ErrorConRespaldoCache(guardado);
        }
      }
      throw ErrorApiHelpi(
        mensaje:
            'Sin conexión a internet. Revisa tu conexión e inténtalo nuevamente.',
        ruta: ruta,
        esErrorConexion: true,
      );
    }

    if (token == null || token.isEmpty) {
      throw const ErrorApiHelpi(
        mensaje: 'No se pudo validar tu sesión. Vuelve a iniciar sesión.',
        codigoEstado: 401,
      );
    }

    return token;
  }

  Future<Map<String, dynamic>> _ejecutarPeticion({
    required String metodo,
    required String urlBase,
    required String ruta,
    required String token,
    required Duration tiempoEspera,
    required String? claveCache,
    Map<String, dynamic>? datos,
    Map<String, String>? consulta,
  }) async {
    final uri = Uri.parse(
      '$urlBase$ruta',
    ).replace(queryParameters: consulta);

    final cliente = _crearCliente();

    try {
      final peticion = http.Request(metodo, uri);

      peticion.headers.addAll({
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      });

      if (datos != null) {
        peticion.body = jsonEncode(datos);
      }

      final flujo = await cliente.send(peticion).timeout(tiempoEspera);
      final respuesta = await http.Response.fromStream(
        flujo,
      ).timeout(tiempoEspera);

      final Object? contenido;

      try {
        contenido = jsonDecode(respuesta.body);
      } on FormatException {
        debugPrint(
          '[ClienteApi] Respuesta no JSON en $metodo $ruta '
          '(HTTP ${respuesta.statusCode})',
        );
        throw ErrorApiHelpi(
          mensaje: respuesta.statusCode >= 500
              ? 'El servidor no está disponible en este momento. Inténtalo nuevamente.'
              : 'El servidor devolvió una respuesta inesperada. Inténtalo nuevamente.',
          codigoEstado: respuesta.statusCode,
          ruta: ruta,
        );
      }

      if (contenido is! Map<String, dynamic>) {
        throw ErrorApiHelpi(
          mensaje: 'La respuesta del servidor tiene un formato incorrecto.',
          codigoEstado: respuesta.statusCode,
          ruta: ruta,
        );
      }

      if (respuesta.statusCode < 200 || respuesta.statusCode >= 300) {
        final mensajeServidor = contenido['mensaje']?.toString().trim();
        final mensajeFinal =
            (mensajeServidor != null && mensajeServidor.isNotEmpty)
            ? mensajeServidor
            : respuesta.statusCode >= 500
            ? 'El servidor no pudo completar la solicitud en este momento. Inténtalo nuevamente.'
            : 'No se pudo completar la solicitud. Inténtalo nuevamente.';

        debugPrint(
          '[ClienteApi] Error en $metodo $ruta -> '
          'HTTP ${respuesta.statusCode}: $mensajeFinal',
        );

        throw ErrorApiHelpi(
          mensaje: mensajeFinal,
          codigoEstado: respuesta.statusCode,
          codigoError: contenido['codigo']?.toString(),
          ruta: ruta,
        );
      }

      // Volvió la conexión: se puede avisar de nuevo la próxima vez que se pierda.
      _avisoSinConexionMostrado = false;
      if (claveCache != null) {
        unawaited(_guardarCache(claveCache, respuesta.body));
      }

      return contenido;
    } finally {
      cliente.close();
    }
  }

  void _registrarExitoConexion() {
    _fallosConsecutivos = 0;
    _pausaHasta = null;
  }

  void _registrarFalloConexion() {
    _fallosConsecutivos += 1;
    final segundos = _fallosConsecutivos == 1
        ? 15
        : _fallosConsecutivos == 2
        ? 30
        : 60;
    _pausaHasta = _reloj().add(Duration(seconds: segundos));
  }

  void _registrarDiagnosticoRed(String urlBase, String ruta) {
    debugPrint('[ClienteApi] Fallo de red al conectar con $urlBase$ruta');
    if (kDebugMode &&
        kIsWeb &&
        !ConfiguracionApi.esUrlLocal(urlBase) &&
        Uri.base.port != 5000) {
      debugPrint(
        '[ClienteApi] Pista CORS Web: estás ejecutando en '
        '${Uri.base.origin} contra $urlBase. Usa --web-port=5000 o '
        '--dart-define=HELPI_ENTORNO=local con el servidor local.',
      );
    }
  }
}

class _ErrorConRespaldoCache implements Exception {
  const _ErrorConRespaldoCache(this.datos);

  final Map<String, dynamic> datos;
}

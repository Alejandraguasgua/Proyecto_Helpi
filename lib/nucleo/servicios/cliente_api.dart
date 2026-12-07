import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'servicio_notificaciones.dart';

class ErrorApiHelpi implements Exception {
  const ErrorApiHelpi({
    required this.mensaje,
    this.codigoEstado,
    this.codigoError,
    this.ruta,
  });

  final String mensaje;
  final int? codigoEstado;
  final String? codigoError;
  final String? ruta;

  bool get esFaltaAceptacionTerminos =>
      codigoEstado == 403 &&
      mensaje.contains('Debes aceptar los Términos y condiciones');

  @override
  String toString() => mensaje;
}

class ClienteApi {
  static const base = String.fromEnvironment(
    'HELPI_API_BASE_URL',
    defaultValue: 'https://servidor-helpi.onrender.com/api',
  );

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

  static String _claveCache(String uid, String ruta, Map<String, String>? consulta) {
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
        jsonEncode({'guardado': DateTime.now().toIso8601String(), 'cuerpo': cuerpo}),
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

  Future<Map<String, dynamic>> enviar(
    String metodo,
    String ruta, {
    Map<String, dynamic>? datos,
    Map<String, String>? consulta,
  }) async {
    final usuario = FirebaseAuth.instance.currentUser;

    if (usuario == null) {
      throw const ErrorApiHelpi(
        mensaje: 'Inicia sesión para continuar.',
        codigoEstado: 401,
      );
    }

    String? token;
    try {
      token = await usuario.getIdToken();
    } catch (_) {
      // Sin internet Firebase no puede renovar la sesión: usa la copia guardada.
      return await _respaldoSinConexion(
        metodo,
        metodo == 'GET' ? _claveCache(usuario.uid, ruta, consulta) : null,
        const ErrorApiHelpi(
          mensaje: 'Sin conexión a internet. Revisa tu conexión y pulsa Reintentar.',
        ),
      );
    }

    if (token == null || token.isEmpty) {
      throw const ErrorApiHelpi(
        mensaje: 'No se pudo validar tu sesión. Vuelve a iniciar sesión.',
        codigoEstado: 401,
      );
    }

    final uri = Uri.parse('$base$ruta').replace(queryParameters: consulta);
    final claveCache = metodo == 'GET'
        ? _claveCache(usuario.uid, ruta, consulta)
        : null;

    final cliente = http.Client();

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

      final flujo = await cliente
          .send(peticion)
          .timeout(const Duration(seconds: 30));

      final respuesta = await http.Response.fromStream(flujo)
          .timeout(const Duration(seconds: 30));

      final Object? contenido;

      try {
        contenido = jsonDecode(respuesta.body);
      } on FormatException {
        debugPrint(
          '[ClienteApi] Respuesta no JSON en $metodo $ruta '
          '(HTTP ${respuesta.statusCode})',
        );
        throw ErrorApiHelpi(
          mensaje:
              'El servidor devolvió una respuesta inesperada '
              '(HTTP ${respuesta.statusCode}). Pulsa Reintentar.',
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
            : 'El servidor no pudo completar la solicitud '
                  '(HTTP ${respuesta.statusCode}). Pulsa Reintentar.';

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
    } on TimeoutException {
      debugPrint('[ClienteApi] Tiempo agotado en $metodo $ruta');
      return await _respaldoSinConexion(
        metodo,
        claveCache,
        ErrorApiHelpi(
          mensaje:
              'El servidor tardó demasiado en responder. '
              'Revisa tu conexión y pulsa Reintentar.',
          ruta: ruta,
        ),
      );
    } on http.ClientException {
      debugPrint('[ClienteApi] Fallo de red al conectar con $base$ruta');
      return await _respaldoSinConexion(
        metodo,
        claveCache,
        ErrorApiHelpi(
          mensaje:
              'No se pudo conectar con el servidor de Helpi ($base). '
              'Comprueba que el servidor esté ejecutándose y pulsa Reintentar.',
          ruta: ruta,
        ),
      );
    } finally {
      cliente.close();
    }
  }
}

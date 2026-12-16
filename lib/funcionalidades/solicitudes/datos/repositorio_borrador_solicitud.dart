import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../modelos/borrador_solicitud.dart';

/// Abstracción de almacenamiento clave-valor local persistente.
///
/// Permite intercambiar la implementación subyacente (p. ej.
/// `SharedPreferencesAsync`, Hive o SQLite) sin afectar al modelo ni a la UI,
/// y facilita pruebas deterministas en memoria.
abstract class AlmacenLocalBorrador {
  Future<String?> leer(String clave);
  Future<void> escribir(String clave, String valor);
  Future<void> eliminar(String clave);
}

/// Implementación persistente multiplataforma (Android y Flutter Web)
/// basada en `SharedPreferencesAsync` (incluido en `shared_preferences ^2.5`).
class AlmacenSharedPreferencesAsync implements AlmacenLocalBorrador {
  AlmacenSharedPreferencesAsync({SharedPreferencesAsync? preferencias})
    : _preferencias = preferencias ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _preferencias;

  @override
  Future<String?> leer(String clave) => _preferencias.getString(clave);

  @override
  Future<void> escribir(String clave, String valor) =>
      _preferencias.setString(clave, valor);

  @override
  Future<void> eliminar(String clave) => _preferencias.remove(clave);
}

enum EstadoLecturaBorrador { inexistente, valido, danado }

class ResultadoLecturaBorrador {
  const ResultadoLecturaBorrador({
    required this.estado,
    this.borrador,
    this.error,
  });

  final EstadoLecturaBorrador estado;
  final BorradorSolicitud? borrador;
  final String? error;
}

/// Repositorio local de borradores de creación de solicitudes,
/// aislado estrictamente por `uid` de usuario autenticado.
class RepositorioBorradorSolicitud {
  RepositorioBorradorSolicitud({AlmacenLocalBorrador? almacen})
    : _almacen = almacen ?? AlmacenSharedPreferencesAsync();

  static const String prefijoClave = 'helpi_borrador_solicitud_';

  final AlmacenLocalBorrador _almacen;

  static String claveUsuario(String uid) => '$prefijoClave${uid.trim()}';

  Future<void> guardarBorrador(BorradorSolicitud borrador) async {
    final uid = borrador.uid.trim();
    if (uid.isEmpty) {
      throw StateError('No se puede guardar un borrador sin usuario activo.');
    }
    if (!borrador.tieneContenido) {
      return;
    }
    final serializado = jsonEncode(borrador.toJson());
    await _almacen.escribir(claveUsuario(uid), serializado);
  }

  Future<void> actualizarBorrador(BorradorSolicitud borrador) =>
      guardarBorrador(borrador);

  Future<ResultadoLecturaBorrador> leerBorradorConEstado(String uid) async {
    final id = uid.trim();
    if (id.isEmpty) {
      return const ResultadoLecturaBorrador(
        estado: EstadoLecturaBorrador.inexistente,
      );
    }

    try {
      final raw = await _almacen.leer(claveUsuario(id));
      if (raw == null || raw.trim().isEmpty) {
        return const ResultadoLecturaBorrador(
          estado: EstadoLecturaBorrador.inexistente,
        );
      }

      final decodificado = jsonDecode(raw);
      if (decodificado is! Map<String, dynamic>) {
        return const ResultadoLecturaBorrador(
          estado: EstadoLecturaBorrador.danado,
          error: 'El formato del borrador guardado está dañado.',
        );
      }

      final borrador = BorradorSolicitud.fromJson(decodificado);
      if (borrador.uid != id) {
        return const ResultadoLecturaBorrador(
          estado: EstadoLecturaBorrador.inexistente,
        );
      }

      if (!borrador.tieneContenido) {
        return const ResultadoLecturaBorrador(
          estado: EstadoLecturaBorrador.inexistente,
        );
      }

      return ResultadoLecturaBorrador(
        estado: EstadoLecturaBorrador.valido,
        borrador: borrador,
      );
    } on FormatException catch (e) {
      return ResultadoLecturaBorrador(
        estado: EstadoLecturaBorrador.danado,
        error: e.message,
      );
    } catch (e) {
      return ResultadoLecturaBorrador(
        estado: EstadoLecturaBorrador.danado,
        error: e.toString(),
      );
    }
  }

  Future<BorradorSolicitud?> obtenerBorrador(String uid) async {
    final resultado = await leerBorradorConEstado(uid);
    if (resultado.estado == EstadoLecturaBorrador.valido) {
      return resultado.borrador;
    }
    return null;
  }

  Future<bool> existeBorrador(String uid) async {
    final borrador = await obtenerBorrador(uid);
    return borrador != null && borrador.tieneContenido;
  }

  Future<void> eliminarBorrador(String uid) async {
    final id = uid.trim();
    if (id.isEmpty) return;
    await _almacen.eliminar(claveUsuario(id));
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../nucleo/servicios/coordenadas.dart';

/// Persistencia local de preferencias de búsqueda del prestador,
/// aislada estrictamente por `uid` para evitar compartir configuración
/// entre cuentas distintas en el mismo dispositivo.
class PreferenciasPrestador {
  PreferenciasPrestador({Future<SharedPreferences> Function()? proveedor})
    : _proveedor = proveedor ?? SharedPreferences.getInstance;

  static final _cambios = StreamController<String>.broadcast();
  static Stream<String> get cambiosUbicacion => _cambios.stream;

  static const List<int> radiosDisponibles = <int>[2, 5, 10, 25, 50, 100];
  static const int radioPorDefecto = 5;

  static const String _prefijoRadio = 'helpi_prestador_radio_';
  static const String _prefijoUbicacion = 'helpi_ubicacion_exploracion_';
  static const String _prefijoAvisosCercanos = 'helpi_avisos_cercanos_';
  static const String _prefijoSyncPendiente = 'helpi_avisos_sync_pendiente_';

  final Future<SharedPreferences> Function() _proveedor;

  static String claveRadio(String uid) => '$_prefijoRadio${uid.trim()}';

  static String claveUbicacion(String uid) => '$_prefijoUbicacion${uid.trim()}';

  static String claveAvisosCercanos(String uid) =>
      '$_prefijoAvisosCercanos${uid.trim()}';

  static String claveSyncPendiente(String uid) =>
      '$_prefijoSyncPendiente${uid.trim()}';

  Future<int> leerRadio(String? uid) async {
    final id = uid?.trim() ?? '';
    if (id.isEmpty) return radioPorDefecto;

    try {
      final prefs = await _proveedor();
      final guardado = prefs.getInt(claveRadio(id));
      if (guardado != null && radiosDisponibles.contains(guardado)) {
        return guardado;
      }
    } catch (_) {
      // Si falla la lectura local, se usa el valor por defecto.
    }

    return radioPorDefecto;
  }

  Future<void> guardarRadio(String? uid, int radio) async {
    final id = uid?.trim() ?? '';
    if (id.isEmpty || !radiosDisponibles.contains(radio)) return;

    try {
      final prefs = await _proveedor();
      await prefs.setInt(claveRadio(id), radio);
    } catch (_) {
      // El almacenamiento local de preferencias no debe bloquear la búsqueda.
    }
  }

  Future<Map<String, dynamic>?> leerUbicacion(String? uid) async {
    final id = uid?.trim() ?? '';
    if (id.isEmpty) return null;

    try {
      final prefs = await _proveedor();
      final raw = prefs.getString(claveUbicacion(id));
      if (raw == null || raw.isEmpty) return null;

      final decodificado = jsonDecode(raw);
      if (decodificado is Map && puntoUbicacion(decodificado) != null) {
        return Map<String, dynamic>.from(decodificado);
      }
    } catch (_) {
      return null;
    }

    return null;
  }

  Future<void> guardarUbicacion(
    String? uid,
    Map<String, String> ubicacion,
  ) async {
    final id = uid?.trim() ?? '';
    if (id.isEmpty || puntoUbicacion(ubicacion) == null) return;

    try {
      final prefs = await _proveedor();
      if (await prefs.setString(claveUbicacion(id), jsonEncode(ubicacion))) {
        _cambios.add(id);
      }
    } catch (_) {
      // Silencioso si no hay soporte de almacenamiento local.
    }
  }

  /// Devuelve `null` si el usuario aún no ha decidido sobre los avisos cercanos.
  Future<bool?> leerAvisosCercanosHabilitados(String? uid) async {
    final id = uid?.trim() ?? '';
    if (id.isEmpty) return null;

    try {
      final prefs = await _proveedor();
      if (!prefs.containsKey(claveAvisosCercanos(id))) return null;
      return prefs.getBool(claveAvisosCercanos(id));
    } catch (_) {
      return null;
    }
  }

  Future<void> guardarAvisosCercanosHabilitados(
    String? uid,
    bool habilitadas,
  ) async {
    final id = uid?.trim() ?? '';
    if (id.isEmpty) return;

    try {
      final prefs = await _proveedor();
      await prefs.setBool(claveAvisosCercanos(id), habilitadas);
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> leerSincronizacionPendiente(String? uid) async {
    final id = uid?.trim() ?? '';
    if (id.isEmpty) return null;

    try {
      final prefs = await _proveedor();
      final raw = prefs.getString(claveSyncPendiente(id));
      if (raw == null || raw.isEmpty) return null;
      final decodificado = jsonDecode(raw);
      if (decodificado is Map) {
        return Map<String, dynamic>.from(decodificado);
      }
    } catch (_) {}
    return null;
  }

  Future<void> guardarSincronizacionPendiente(
    String? uid,
    Map<String, dynamic>? pendiente,
  ) async {
    final id = uid?.trim() ?? '';
    if (id.isEmpty) return;

    try {
      final prefs = await _proveedor();
      if (pendiente == null) {
        await prefs.remove(claveSyncPendiente(id));
      } else {
        await prefs.setString(claveSyncPendiente(id), jsonEncode(pendiente));
      }
    } catch (_) {}
  }
}

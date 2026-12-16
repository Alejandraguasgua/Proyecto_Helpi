import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cliente_api.dart';

/// Categorías de servicios. El administrador las edita desde el panel
/// (Configuración); la app las carga del servidor al abrir el inicio y,
/// mientras tanto o sin conexión, usa las últimas válidas guardadas localmente
/// o las predeterminadas.
class CatalogoCategorias {
  CatalogoCategorias._();

  static const _claveLocal = 'helpi_catalogo_categorias_v1';

  static const predeterminadas = [
    'Soporte técnico',
    'Tutorías',
    'Reparaciones',
    'Hogar',
    'Mascotas',
    'Mudanzas',
  ];

  static List<String> _lista = List.of(predeterminadas);

  static List<String> get lista => List.unmodifiable(_lista);

  /// Lista con la opción "Todas" al inicio (para filtros).
  static List<String> get conTodas => ['Todas', ..._lista];

  /// Carga el último catálogo válido guardado localmente (útil sin conexión).
  static Future<void> cargarLocal() async {
    try {
      final prefs = SharedPreferencesAsync();
      final raw = await prefs.getString(_claveLocal);
      if (raw == null || raw.isEmpty) return;
      final decodificado = jsonDecode(raw);
      if (decodificado is List) {
        final locales = decodificado
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList();
        if (locales.isNotEmpty) {
          _lista = locales;
        }
      }
    } catch (_) {
      // Sin almacenamiento local disponible: se conservan las categorías actuales.
    }
  }

  /// Descarga las categorías vigentes. Devuelve true si cambiaron.
  static Future<bool> cargar() async {
    await cargarLocal();
    try {
      final respuesta = await ClienteApi().enviar('GET', '/categorias');
      final datos = respuesta['datos'];

      if (datos is List && datos.isNotEmpty) {
        final nuevas = datos
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList();

        if (nuevas.isNotEmpty) {
          try {
            final prefs = SharedPreferencesAsync();
            await prefs.setString(_claveLocal, jsonEncode(nuevas));
          } catch (_) {}

          if (nuevas.join('|') != _lista.join('|')) {
            _lista = nuevas;
            return true;
          }
        }
      }
    } catch (_) {
      // Sin conexión: se mantienen las últimas locales válidas o predeterminadas.
    }
    return false;
  }

  static IconData icono(String? categoria) {
    switch (categoria) {
      case 'Todas':
        return Icons.apps_rounded;
      case 'Soporte técnico':
        return Icons.computer_outlined;
      case 'Tutorías':
        return Icons.menu_book_outlined;
      case 'Reparaciones':
        return Icons.handyman_outlined;
      case 'Hogar':
        return Icons.chair_outlined;
      case 'Mascotas':
        return Icons.pets_outlined;
      case 'Mudanzas':
        return Icons.local_shipping_outlined;
      default:
        return Icons.work_outline;
    }
  }
}

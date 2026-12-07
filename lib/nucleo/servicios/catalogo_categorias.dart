import 'package:flutter/material.dart';

import 'cliente_api.dart';

/// Categorías de servicios. El administrador las edita desde el panel
/// (Configuración); la app las carga del servidor al abrir el inicio y,
/// mientras tanto o sin conexión, usa las predeterminadas.
class CatalogoCategorias {
  CatalogoCategorias._();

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

  /// Descarga las categorías vigentes. Devuelve true si cambiaron.
  static Future<bool> cargar() async {
    try {
      final respuesta = await ClienteApi().enviar('GET', '/categorias');
      final datos = respuesta['datos'];

      if (datos is List && datos.isNotEmpty) {
        final nuevas = datos
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList();

        if (nuevas.isNotEmpty && nuevas.join('|') != _lista.join('|')) {
          _lista = nuevas;
          return true;
        }
      }
    } catch (_) {
      // Sin conexión: se mantienen las que ya había.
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

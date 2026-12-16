import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aplicacion_helpi/funcionalidades/inicio/datos/preferencias_prestador.dart';
import 'package:aplicacion_helpi/funcionalidades/inicio/presentacion/vista_prestador.dart';
import 'package:aplicacion_helpi/funcionalidades/notificaciones/datos/repositorio_notificaciones.dart';
import 'package:aplicacion_helpi/funcionalidades/registro/datos/repositorio_perfil.dart';
import 'package:aplicacion_helpi/funcionalidades/solicitudes/datos/repositorio_solicitudes.dart';
import 'package:aplicacion_helpi/funcionalidades/solicitudes/presentacion/pantalla_detalle_servicio.dart';
import 'package:aplicacion_helpi/nucleo/tema/tema_app.dart';

class _RepositorioSolicitudesFalso extends RepositorioSolicitudes {
  _RepositorioSolicitudesFalso({this.detalle});

  Map<String, dynamic>? detalle;

  @override
  Future<PaginaSolicitudes> listar(Map<String, String> filtros) async {
    return const PaginaSolicitudes([], null);
  }

  @override
  Future<Map<String, dynamic>> consultarPerfilPublico(
    String uid, {
    String? rol,
  }) async {
    return {
      'uid': uid,
      'nombre': 'Ana Solicitante',
      'ciudad': 'Riobamba',
      'serviciosCompletados': 2,
    };
  }

  @override
  Future<Map<String, dynamic>> obtener(String id) async {
    return detalle ??
        {
          'id': id,
          'titulo': 'Mantenimiento de PC',
          'descripcion': 'Limpieza interna.',
          'categoria': 'Soporte técnico',
          'ciudad': 'Riobamba',
          'sector': 'ESPOCH',
          'horario': '14:00',
          'fechaServicio': '2026-12-20T14:00:00.000Z',
          'montoCentavos': 2500,
          'estado': 'Aceptada',
          'solicitanteUid': 'u_sol',
          'prestadorUid': 'otro_prestador',
        };
  }
}

class _RepositorioPerfilFalso extends RepositorioPerfil {
  @override
  Future<Map<String, dynamic>> actualizarCampos(
    Map<String, dynamic> cambios,
  ) async {
    return cambios;
  }
}

class _RepositorioNotificacionesFalso extends RepositorioNotificaciones {
  Map<String, dynamic>? remotasIniciales;
  bool fallarSync = false;
  final List<Map<String, dynamic>> llamadasSync = [];

  @override
  Future<Map<String, dynamic>?> obtenerPreferenciasCercanas({
    bool silenciosa = true,
  }) async {
    return remotasIniciales;
  }

  @override
  Future<Map<String, dynamic>> actualizarPreferenciasCercanas({
    required bool habilitadas,
    double? latitud,
    double? longitud,
    int? radioKm,
  }) async {
    final carga = {
      'habilitadas': habilitadas,
      'latitud': latitud,
      'longitud': longitud,
      'radioKm': radioKm,
    };
    llamadasSync.add(carga);
    if (fallarSync) {
      throw Exception('Sin conexión al servidor');
    }
    return carga;
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'Sincroniza al confirmar ubicación (primera vez), al aplicar radio, ignora cancelación, desactiva borrando coords y reintenta al reconectar',
    (tester) async {
      final repoNotif = _RepositorioNotificacionesFalso();
      final prefs = PreferenciasPrestador();
      final repoSol = _RepositorioSolicitudesFalso();
      final repoPerfil = _RepositorioPerfilFalso();

      double? lat;
      double? lng;
      String uidActual = 'uid_a';
      late StateSetter actualizarPadre;

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) {
                  actualizarPadre = setState;
                  return VistaPrestador(
                    nombre: 'Pedro',
                    uid: uidActual,
                    ciudad: 'Riobamba',
                    sector: 'ESPOCH',
                    latitud: lat,
                    longitud: lng,
                    repositorioSolicitudes: repoSol,
                    repositorioPerfil: repoPerfil,
                    repositorioNotificaciones: repoNotif,
                    preferencias: prefs,
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Primera vez que selecciona ubicación -> solicita confirmación antes de sincronizar
      actualizarPadre(() {
        lat = -1.654;
        lng = -78.678;
      });
      await tester.pumpAndSettle();

      expect(find.text('Activar avisos de trabajos cercanos'), findsOneWidget);
      await tester.tap(find.byKey(const Key('boton_activar_avisos_cercanos')));
      await tester.pumpAndSettle();

      expect(repoNotif.llamadasSync.length, 1);
      expect(repoNotif.llamadasSync.last['habilitadas'], isTrue);
      expect(repoNotif.llamadasSync.last['latitud'], -1.654);
      expect(repoNotif.llamadasSync.last['radioKm'], 5);

      // 3. Abrir panel de filtros y cancelar -> NO sincroniza
      await tester.tap(find.byKey(const Key('boton_abrir_filtros_prestador')));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(repoNotif.llamadasSync.length, 1);

      // 2. Aplicar nuevo radio (10 km) -> sincroniza nuevo radio
      await tester.tap(find.byKey(const Key('boton_abrir_filtros_prestador')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('chip_radio_10_km')));
      await tester.tap(find.byKey(const Key('chip_radio_10_km')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('boton_aplicar_panel_filtros')));
      await tester.pumpAndSettle();

      expect(repoNotif.llamadasSync.length, 2);
      expect(repoNotif.llamadasSync.last['radioKm'], 10);

      // 7 y 6. Error de sincronización guarda pendiente y reintenta al recargar con conexión
      repoNotif.fallarSync = true;
      await tester.tap(find.byKey(const Key('boton_abrir_filtros_prestador')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('chip_radio_25_km')));
      await tester.tap(find.byKey(const Key('chip_radio_25_km')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('boton_aplicar_panel_filtros')));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Preferencias guardadas en este dispositivo. Se sincronizarán cuando recuperes la conexión.',
        ),
        findsOneWidget,
      );
      expect(await prefs.leerSincronizacionPendiente('uid_a'), isNotNull);

      // Recupera conexión y recarga -> reintenta y limpia pendiente
      repoNotif.fallarSync = false;
      await tester.tap(find.byKey(const Key('boton_actualizar_solicitudes')));
      await tester.pumpAndSettle();
      expect(await prefs.leerSincronizacionPendiente('uid_a'), isNull);
      expect(repoNotif.llamadasSync.last['radioKm'], 25);

      // 8. Desactivar avisos en el panel -> envía habilitadas: false y coordenadas nulas
      await tester.tap(find.byKey(const Key('boton_abrir_filtros_prestador')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('switch_avisos_cercanos_panel')),
      );
      await tester.tap(find.byKey(const Key('switch_avisos_cercanos_panel')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('boton_aplicar_panel_filtros')));
      await tester.pumpAndSettle();

      expect(repoNotif.llamadasSync.last['habilitadas'], isFalse);
      expect(repoNotif.llamadasSync.last['latitud'], isNull);
      expect(repoNotif.llamadasSync.last['longitud'], isNull);

      // 5 y 4. Cambio de cuenta a uid_b restaura preferencias remotas de uid_b sin mezclar uid_a
      repoNotif.remotasIniciales = {
        'habilitadas': true,
        'radioKm': 50,
        'ultimaActualizacion': '2026-11-15T12:00:00.000Z',
      };
      actualizarPadre(() {
        uidActual = 'uid_b';
      });
      await tester.pumpAndSettle();
      expect(await prefs.leerRadio('uid_b'), 50);
      expect(await prefs.leerAvisosCercanosHabilitados('uid_b'), isTrue);
      expect(await prefs.leerAvisosCercanosHabilitados('uid_a'), isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Detalle abierto desde notificación de solicitud ya aceptada por otro muestra estado actualizado sin fallar',
    (tester) async {
      final repoSol = _RepositorioSolicitudesFalso(
        detalle: {
          'id': 'sol_aceptada_otro',
          'titulo': 'Mantenimiento de PC',
          'descripcion': 'Limpieza de ventilador.',
          'categoria': 'Soporte técnico',
          'ciudad': 'Riobamba',
          'sector': 'ESPOCH',
          'horario': '14:00',
          'fechaServicio': '2026-12-20T14:00:00.000Z',
          'montoCentavos': 2500,
          'estado': 'Aceptada',
          'solicitanteUid': 'u_sol',
          'prestadorUid': 'otro_prestador',
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: PantallaDetalleServicio(
            id: 'sol_aceptada_otro',
            uidActualPrueba: 'mi_uid_prestador',
            repositorio: repoSol,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mantenimiento de PC'), findsOneWidget);
      expect(find.text('Aceptada'), findsWidgets);
      // No ofrece botón de aceptar si ya fue tomada por otro prestador
      expect(find.text('Aceptar servicio'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

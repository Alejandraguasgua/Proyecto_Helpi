import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aplicacion_helpi/funcionalidades/solicitudes/datos/repositorio_solicitudes.dart';
import 'package:aplicacion_helpi/funcionalidades/solicitudes/presentacion/componentes/panel_calificacion_mutua.dart';
import 'package:aplicacion_helpi/funcionalidades/solicitudes/presentacion/pantalla_detalle_servicio.dart';
import 'package:aplicacion_helpi/funcionalidades/solicitudes/presentacion/vista_mis_servicios.dart';
import 'package:aplicacion_helpi/nucleo/tema/tema_app.dart';

class _RepositorioCalificacionFalso extends RepositorioSolicitudes {
  _RepositorioCalificacionFalso({
    required this.servicio,
    this.serviciosLista = const [],
  });

  Map<String, dynamic> servicio;
  List<Map<String, dynamic>> serviciosLista;
  String? errorAlCalificar;
  Completer<Map<String, dynamic>>? esperaCalificar;

  final List<Map<String, dynamic>> calificacionesEnviadas = [];

  @override
  Future<PaginaSolicitudes> listar(Map<String, String> filtros) async {
    return PaginaSolicitudes(serviciosLista, null);
  }

  @override
  Future<Map<String, dynamic>> obtener(String id) async {
    return Map<String, dynamic>.from(servicio);
  }

  @override
  Future<Map<String, dynamic>> consultarPerfilPublico(
    String uid, {
    String? rol,
  }) async {
    return {
      'uid': uid,
      'nombre': rol == 'solicitante' ? 'Ana Solicitante' : 'Pedro Prestador',
      'ciudad': 'Riobamba',
      'serviciosCompletados': 3,
      'promedio': 4.8,
      'totalCalificaciones': 2,
    };
  }

  @override
  Future<Map<String, dynamic>> calificar(
    String idSolicitud, {
    required int estrellas,
    String comentario = '',
  }) async {
    calificacionesEnviadas.add({
      'id': idSolicitud,
      'estrellas': estrellas,
      'comentario': comentario,
    });

    if (esperaCalificar != null) {
      return esperaCalificar!.future;
    }

    if (errorAlCalificar != null) {
      throw Exception(errorAlCalificar);
    }

    final resultado = {
      'id': '${idSolicitud}_cal',
      'estrellas': estrellas,
      'comentario': comentario,
      'creada': '2026-12-12T23:00:00.000Z',
    };

    if (servicio['calificadaPorPrestador'] != true &&
        servicio['__rolPrueba'] == 'prestador') {
      servicio = {
        ...servicio,
        'calificadaPorPrestador': true,
        'calificacionPrestador': resultado,
      };
    } else {
      servicio = {
        ...servicio,
        'calificadaPorSolicitante': true,
        'calificacionSolicitante': resultado,
      };
    }

    serviciosLista = serviciosLista
        .map((s) => s['id'] == idSolicitud ? servicio : s)
        .toList();

    return resultado;
  }
}

void main() {
  testWidgets(
    'Panel de calificación mutua: estrellas interactivas, descripciones dinámicas, botón deshabilitado, Ahora no, error conservando datos y prevención de doble envío',
    (WidgetTester tester) async {
      var llamadasEnvio = 0;
      var debeFallar = true;
      Completer<Map<String, dynamic>>? bloqueoEnvio;

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: Scaffold(
            body: Builder(
              builder: (contexto) => Center(
                child: FilledButton(
                  onPressed: () {
                    mostrarPanelCalificacionMutua(
                      context: contexto,
                      calificandoAPrestador: false,
                      nombreContraparte: 'Ana Solicitante',
                      tituloServicio: 'Reparación de laptop',
                      alEnviar: (estrellas, comentario) async {
                        llamadasEnvio += 1;
                        if (bloqueoEnvio != null) {
                          return bloqueoEnvio.future;
                        }
                        if (debeFallar) {
                          throw Exception(
                            'Revisa tu conexión e inténtalo nuevamente.',
                          );
                        }
                        return {'estrellas': estrellas, 'comentario': comentario};
                      },
                    );
                  },
                  child: const Text('Abrir panel'),
                ),
              ),
            ),
          ),
        ),
      );

      // 1. Abrir panel y verificar título para solicitante + botón Enviar deshabilitado sin estrellas
      await tester.tap(find.text('Abrir panel'));
      await tester.pumpAndSettle();

      expect(find.text('Califica al solicitante'), findsOneWidget);
      expect(find.text('Ana Solicitante'), findsOneWidget);
      expect(find.text('¿Cómo fue tu experiencia?'), findsOneWidget);

      final botonEnviar = tester.widget<FilledButton>(
        find.byKey(const Key('boton_enviar_calificacion')),
      );
      expect(botonEnviar.onPressed, isNull);

      // 2. Probar descripciones dinámicas de 1 a 5 estrellas
      const textosEsperados = {
        1: 'Muy mala',
        2: 'Mala',
        3: 'Regular',
        4: 'Buena',
        5: 'Excelente',
      };
      for (final entrada in textosEsperados.entries) {
        await tester.tap(
          find.byKey(Key('estrella_calificacion_${entrada.key}')),
        );
        await tester.pumpAndSettle();
        expect(find.text(entrada.value), findsOneWidget);
      }

      // 3. Escribir comentario y simular error de conexión -> conserva estrellas y comentario
      await tester.enterText(
        find.byKey(const Key('campo_comentario_calificacion')),
        'Excelente comunicación y puntualidad.',
      );
      await tester.ensureVisible(
        find.byKey(const Key('boton_enviar_calificacion')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('boton_enviar_calificacion')));
      await tester.pumpAndSettle();

      expect(
        find.text('Revisa tu conexión e inténtalo nuevamente.'),
        findsOneWidget,
      );
      expect(find.text('Excelente'), findsOneWidget);
      expect(
        find.text('Excelente comunicación y puntualidad.'),
        findsOneWidget,
      );

      // 4. Prevención de doble envío mientras la petición está en curso
      debeFallar = false;
      bloqueoEnvio = Completer<Map<String, dynamic>>();
      await tester.ensureVisible(
        find.byKey(const Key('boton_enviar_calificacion')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('boton_enviar_calificacion')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('boton_enviar_calificacion')));
      await tester.pump();
      expect(llamadasEnvio, 2); // 1 del intento fallido + 1 único del nuevo envío

      bloqueoEnvio.complete({'estrellas': 5});
      await tester.pumpAndSettle();

      // Panel cerrado tras envío exitoso
      expect(find.text('Califica al solicitante'), findsNothing);

      // 5. Botón "Ahora no" cierra sin enviar
      bloqueoEnvio = null;
      await tester.tap(find.text('Abrir panel'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('boton_calificar_ahora_no')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('boton_calificar_ahora_no')));
      await tester.pumpAndSettle();
      expect(find.text('Califica al solicitante'), findsNothing);
      expect(llamadasEnvio, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Prestador califica al solicitante desde PantallaDetalleServicio y desde notificación pendiente sin reabrir si ya calificó',
    (WidgetTester tester) async {
      final repo = _RepositorioCalificacionFalso(
        servicio: {
          'id': 'serv_1',
          '__rolPrueba': 'prestador',
          'titulo': 'Mantenimiento de PC',
          'descripcion': 'Limpieza interna.',
          'categoria': 'Soporte técnico',
          'ciudad': 'Riobamba',
          'sector': 'Centro',
          'horario': '10:00',
          'fechaServicio': '2026-12-10T15:00:00.000Z',
          'montoCentavos': 2500,
          'estado': 'Completada',
          'solicitanteUid': 'uid_sol',
          'prestadorUid': 'uid_pres',
          'calificadaPorPrestador': false,
        },
      );

      // Abrir simulando llegada desde notificación calificar_servicio -> abre panel automáticamente 1 vez
      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: PantallaDetalleServicio(
            id: 'serv_1',
            repositorio: repo,
            uidActualPrueba: 'uid_pres',
            abrirCalificacionSiPendiente: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Califica al solicitante'), findsOneWidget);

      // Enviar calificación sin comentario (4 estrellas)
      await tester.tap(find.byKey(const Key('estrella_calificacion_4')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('boton_enviar_calificacion')));
      await tester.pumpAndSettle();

      expect(repo.calificacionesEnviadas.length, 1);
      expect(repo.calificacionesEnviadas.first['estrellas'], 4);
      expect(repo.calificacionesEnviadas.first['comentario'], '');
      expect(find.text('Tu calificación (4/5 ★)'), findsOneWidget);
      expect(find.text('Calificar al solicitante'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'VistaMisServicios muestra acción contextual en completados y sustituye por Tu calificación tras enviar',
    (WidgetTester tester) async {
      final servicio = <String, dynamic>{
        'id': 'serv_hist_1',
        '__rolPrueba': 'prestador',
        'titulo': 'Instalación de Wi-Fi',
        'descripcion': 'Configuración de router.',
        'categoria': 'Soporte técnico',
        'ciudad': 'Riobamba',
        'sector': 'ESPOCH',
        'horario': '14:00',
        'fechaServicio': '2026-12-10T19:00:00.000Z',
        'montoCentavos': 2000,
        'estado': 'Completada',
        'solicitanteUid': 'uid_sol',
        'prestadorUid': 'uid_pres',
        'calificadaPorPrestador': false,
      };

      final repo = _RepositorioCalificacionFalso(
        servicio: servicio,
        serviciosLista: [servicio],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: VistaMisServicios(esPrestador: true, repositorio: repo),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final botonHistorial = find.byKey(
        const Key('boton_calificar_historial_serv_hist_1'),
      );
      expect(botonHistorial, findsOneWidget);
      expect(find.text('Calificar al solicitante'), findsOneWidget);

      await tester.ensureVisible(botonHistorial);
      await tester.tap(botonHistorial);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('estrella_calificacion_5')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('boton_enviar_calificacion')));
      await tester.pumpAndSettle();

      expect(find.text('Tu calificación'), findsOneWidget);
      expect(botonHistorial, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Panel de calificación se adapta sin desbordamientos en pantallas de 320px, 360px y Galaxy A17',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final tamano in const [
        Size(320, 640),
        Size(360, 780),
        Size(384, 854),
      ]) {
        tester.view.physicalSize = tamano;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          MaterialApp(
            theme: TemaApp.claro,
            home: Scaffold(
              body: Builder(
                builder: (contexto) => Center(
                  child: FilledButton(
                    onPressed: () {
                      mostrarPanelCalificacionMutua(
                        context: contexto,
                        calificandoAPrestador: true,
                        nombreContraparte:
                            'María Fernanda Villavicencio Santamaría',
                        tituloServicio:
                            'Instalación completa de luminaria LED y cableado',
                        alEnviar: (estrellas, comentario) async => {
                          'estrellas': estrellas,
                        },
                      );
                    },
                    child: const Text('Abrir'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();

        expect(find.text('Califica al prestador'), findsOneWidget);
        expect(find.text('Enviar calificación'), findsOneWidget);
        expect(find.text('Ahora no'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const Key('boton_calificar_ahora_no')));
        await tester.pumpAndSettle();
      }
    },
  );
}

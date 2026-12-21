import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aplicacion_helpi/funcionalidades/solicitudes/datos/repositorio_solicitudes.dart';
import 'package:aplicacion_helpi/funcionalidades/solicitudes/presentacion/vista_mis_servicios.dart';
import 'package:aplicacion_helpi/nucleo/tema/tema_app.dart';

class _RepositorioMisServiciosFalso extends RepositorioSolicitudes {
  _RepositorioMisServiciosFalso({required this.alListar});

  final Future<PaginaSolicitudes> Function(Map<String, String> filtros)
  alListar;

  final List<Map<String, String>> consultas = [];

  @override
  Future<PaginaSolicitudes> listar(Map<String, String> filtros) async {
    consultas.add(Map<String, String>.from(filtros));
    return alListar(filtros);
  }

  @override
  Future<Map<String, dynamic>?> obtenerPerfilPublico(
    String uid, {
    String? rol,
  }) async {
    return {'uid': uid, 'nombre': 'Contraparte Prueba'};
  }

  @override
  Future<Map<String, dynamic>> calificar(
    String idSolicitud, {
    required int estrellas,
    String comentario = '',
  }) async {
    return {'estrellas': estrellas, 'comentario': comentario};
  }
}

Map<String, dynamic> _servicio({
  required String id,
  required String titulo,
  required String categoria,
  required String estado,
  required int montoCentavos,
  String sector = 'ESPOCH',
  String ciudad = 'Riobamba',
  String fecha = '2026-12-16T15:00:00.000Z',
  bool finalizacionSolicitada = false,
  bool calificadaPorSolicitante = false,
  bool calificadaPorPrestador = false,
}) {
  return <String, dynamic>{
    'id': id,
    'titulo': titulo,
    'descripcion': 'Descripción extensa que no debe mostrarse en la tarjeta.',
    'categoria': categoria,
    'estado': estado,
    'montoCentavos': montoCentavos,
    'sector': sector,
    'ciudad': ciudad,
    'fechaServicio': fecha,
    'solicitanteUid': 'uid_sol',
    'prestadorUid': 'uid_pres',
    'finalizacionSolicitada': finalizacionSolicitada,
    'calificadaPorSolicitante': calificadaPorSolicitante,
    'calificadaPorPrestador': calificadaPorPrestador,
  };
}

void main() {
  testWidgets(
    'Separa historiales por rol, elimina selector duplicado y agrupa estados en pestañas Todos/Activos/Finalizados',
    (WidgetTester tester) async {
      final datosSolicitante = [
        _servicio(
          id: 's1',
          titulo: 'Mantenimiento de PC',
          categoria: 'Soporte técnico',
          estado: 'En Proceso',
          montoCentavos: 1000,
          sector: 'Av. 11 de Noviembre',
          finalizacionSolicitada: true,
        ),
        _servicio(
          id: 's2',
          titulo: 'Instalar un espejo',
          categoria: 'Hogar',
          estado: 'Completada',
          montoCentavos: 500,
          sector: 'Francisco Hall',
          calificadaPorSolicitante: false,
        ),
        _servicio(
          id: 's3',
          titulo: 'Paseo de mascota',
          categoria: 'Mascotas',
          estado: 'Completada',
          montoCentavos: 800,
          calificadaPorSolicitante: true,
        ),
        _servicio(
          id: 's4',
          titulo: 'Mudanza cancelada',
          categoria: 'Mudanzas',
          estado: 'Cancelada',
          montoCentavos: 3500,
        ),
      ];

      final datosPrestador = [
        _servicio(
          id: 'p1',
          titulo: 'Clase de inglés',
          categoria: 'Tutorías',
          estado: 'Aceptada',
          montoCentavos: 1200,
          sector: 'ESPOCH',
        ),
      ];

      final repo = _RepositorioMisServiciosFalso(
        alListar: (filtros) async {
          if (filtros['aceptadas'] == 'true') {
            return PaginaSolicitudes(datosPrestador, null);
          }
          return PaginaSolicitudes(datosSolicitante, null);
        },
      );

      var esPrestador = false;
      late StateSetter setExterno;

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: StatefulBuilder(
            builder: (context, setState) {
              setExterno = setState;
              return Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: VistaMisServicios(
                    esPrestador: esPrestador,
                    repositorio: repo,
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verifica encabezado limpio y ausencia de redundancias
      expect(find.text('Mis servicios'), findsOneWidget);
      expect(find.text('Servicios solicitados'), findsNothing);
      expect(find.text('Servicios prestados'), findsNothing);
      expect(find.text('pago por servicio'), findsNothing);
      expect(find.text('Ver servicio'), findsNothing);
      expect(
        find.text('Descripción extensa que no debe mostrarse en la tarjeta.'),
        findsNothing,
      );

      // Solicitante consulta mias=true y muestra precio con coma + Calificar solo en sin calificar
      expect(repo.consultas.last['mias'], 'true');
      expect(find.text('\$10,00'), findsOneWidget);
      expect(find.text('\$5,00'), findsOneWidget);
      expect(find.text('Confirmar finalización pendiente'), findsOneWidget);
      expect(
        find.byKey(const Key('boton_calificar_historial_s2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('boton_calificar_historial_s3')),
        findsNothing,
      );

      // Pestaña Activos muestra solo En Proceso / Aceptada / Disponible
      await tester.tap(find.byKey(const Key('pestana_mis_servicios_activos')));
      await tester.pumpAndSettle();
      expect(find.text('Mantenimiento de PC'), findsOneWidget);
      expect(find.text('Instalar un espejo'), findsNothing);
      expect(find.text('Mudanza cancelada'), findsNothing);

      // Pestaña Finalizados muestra Completada y Cancelada
      await tester.tap(
        find.byKey(const Key('pestana_mis_servicios_finalizados')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Mantenimiento de PC'), findsNothing);
      expect(find.text('Instalar un espejo'), findsOneWidget);
      expect(find.text('Mudanza cancelada'), findsOneWidget);

      // Cambiar rol a Prestador consulta aceptadas=true
      setExterno(() => esPrestador = true);
      await tester.pumpAndSettle();
      expect(repo.consultas.last['aceptadas'], 'true');
      // En pestaña Finalizados no hay servicios finalizados del prestador
      expect(
        find.text('Aún no tienes servicios finalizados.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('pestana_mis_servicios_todos')));
      await tester.pumpAndSettle();
      expect(find.text('Clase de inglés'), findsOneWidget);
      expect(find.text('\$12,00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Búsqueda, panel de filtros (indicador verde, aplicar, restablecer), paginación sin duplicados y estados vacíos',
    (WidgetTester tester) async {
      final repo = _RepositorioMisServiciosFalso(
        alListar: (filtros) async {
          if (filtros['busqueda'] == 'inexistente') {
            return const PaginaSolicitudes([], null);
          }
          if (filtros['cursor'] == 'cur_2') {
            return PaginaSolicitudes([
              _servicio(
                id: 'a1',
                titulo: 'Servicio 1',
                categoria: 'Hogar',
                estado: 'Aceptada',
                montoCentavos: 1000,
              ),
              _servicio(
                id: 'a2',
                titulo: 'Servicio 2',
                categoria: 'Hogar',
                estado: 'Aceptada',
                montoCentavos: 1500,
              ),
            ], null);
          }
          return PaginaSolicitudes([
            _servicio(
              id: 'a1',
              titulo: 'Servicio 1',
              categoria: 'Hogar',
              estado: 'Aceptada',
              montoCentavos: 1000,
            ),
          ], 'cur_2');
        },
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

      // Paginación sin duplicar a1
      await tester.tap(find.byKey(const Key('boton_cargar_mas_mis_servicios')));
      await tester.pumpAndSettle();
      expect(find.text('Servicio 1'), findsOneWidget);
      expect(find.text('Servicio 2'), findsOneWidget);

      // Abrir panel de filtros, elegir estado Completada y aplicar
      expect(
        find.byKey(const Key('indicador_filtros_activos_mis_servicios')),
        findsNothing,
      );
      await tester.tap(find.byKey(const Key('boton_filtros_mis_servicios')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chip_estado_filtro_Completada')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('boton_aplicar_filtros_mis_servicios')),
      );
      await tester.pumpAndSettle();

      expect(repo.consultas.last['estado'], 'Completada');
      expect(
        find.byKey(const Key('indicador_filtros_activos_mis_servicios')),
        findsOneWidget,
      );

      // Búsqueda sin resultados muestra estado vacío con opción Restablecer
      await tester.enterText(
        find.byKey(const Key('campo_busqueda_mis_servicios')),
        'inexistente',
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(
        find.text('No encontramos servicios con estos filtros.'),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const Key('boton_restablecer_vacio_mis_servicios')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('indicador_filtros_activos_mis_servicios')),
        findsNothing,
      );
      expect(find.text('Servicio 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Diseño responsive sin desbordamientos en 320px, 360px, Galaxy A17, tablet y escritorio Web',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _RepositorioMisServiciosFalso(
        alListar: (_) async => PaginaSolicitudes([
          _servicio(
            id: 'r1',
            titulo:
                'Mantenimiento preventivo y correctivo de computadora portátil',
            categoria: 'Soporte técnico',
            estado: 'En Proceso',
            montoCentavos: 2450,
            sector: 'Avenida 11 de Noviembre y Canónigo Ramos',
          ),
          _servicio(
            id: 'r2',
            titulo: 'Instalación completa de espejo decorativo en sala',
            categoria: 'Hogar',
            estado: 'Completada',
            montoCentavos: 12000,
            sector: 'Ciudadela Politécnica Francisco Hall',
          ),
        ], null),
      );

      const tamanos = [
        Size(320, 640),
        Size(360, 780),
        Size(384, 854),
        Size(768, 1024),
        Size(1280, 800),
      ];

      for (final tamano in tamanos) {
        tester.view.physicalSize = tamano;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          MaterialApp(
            theme: TemaApp.claro,
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: VistaMisServicios(
                  key: ValueKey(tamano),
                  esPrestador: false,
                  repositorio: repo,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Mis servicios'), findsOneWidget);
        expect(find.text('\$24,50'), findsOneWidget);
        expect(find.text('\$120,00'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );
}

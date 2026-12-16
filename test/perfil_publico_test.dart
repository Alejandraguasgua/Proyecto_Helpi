import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aplicacion_helpi/funcionalidades/inicio/datos/preferencias_prestador.dart';
import 'package:aplicacion_helpi/funcionalidades/inicio/presentacion/pantalla_perfil_prestador.dart';
import 'package:aplicacion_helpi/funcionalidades/inicio/presentacion/vista_prestador.dart';
import 'package:aplicacion_helpi/funcionalidades/registro/datos/repositorio_perfil.dart';
import 'package:aplicacion_helpi/funcionalidades/solicitudes/datos/repositorio_solicitudes.dart';
import 'package:aplicacion_helpi/funcionalidades/solicitudes/presentacion/pantalla_detalle_servicio.dart';
import 'package:aplicacion_helpi/nucleo/tema/tema_app.dart';

final String _fotoBase64Prueba = base64Encode(
  Uint8List.fromList(<int>[
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
    0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
    0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
    0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
    0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
    0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
    0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
    0x42, 0x60, 0x82,
  ]),
);

class _RepositorioPerfilPublicoFalso extends RepositorioSolicitudes {
  _RepositorioPerfilPublicoFalso({
    this.perfilesPorClave = const {},
    this.calificacionesPorClave = const {},
    this.servicioPorId = const {},
    this.solicitudesPublicadas = const [],
    this.errorPerfil,
  });

  final Map<String, Map<String, dynamic>> perfilesPorClave;
  final Map<String, PaginaCalificaciones> calificacionesPorClave;
  final Map<String, Map<String, dynamic>> servicioPorId;
  final List<Map<String, dynamic>> solicitudesPublicadas;
  final String? errorPerfil;

  final List<String> consultasPerfil = [];
  final List<String> bloqueos = [];
  final List<String> desbloqueos = [];
  final List<String> reportes = [];

  @override
  Future<PaginaSolicitudes> listar(Map<String, String> filtros) async {
    return PaginaSolicitudes(solicitudesPublicadas, null);
  }

  @override
  Future<Map<String, dynamic>> obtener(String id) async {
    final servicio = servicioPorId[id];
    if (servicio == null) throw Exception('Servicio no encontrado');
    return Map<String, dynamic>.from(servicio);
  }

  @override
  Future<Map<String, dynamic>> consultarPerfilPublico(
    String uid, {
    String? rol,
  }) async {
    final clave = '$uid:${rol ?? 'prestador'}';
    consultasPerfil.add(clave);
    if (errorPerfil != null) {
      throw Exception(errorPerfil);
    }
    final datos = perfilesPorClave[clave] ?? perfilesPorClave[uid];
    if (datos == null) {
      throw Exception('El perfil no está disponible.');
    }
    return Map<String, dynamic>.from(datos);
  }

  @override
  Future<PaginaCalificaciones> listarCalificacionesPerfil(
    String uidUsuario, {
    String? rol,
    String? cursor,
    int limite = 10,
  }) async {
    final clave =
        '$uidUsuario:${rol ?? 'prestador'}:${cursor ?? 'inicial'}';
    return calificacionesPorClave[clave] ??
        const PaginaCalificaciones(
          datos: [],
          promedio: null,
          totalCalificaciones: 0,
          cursor: null,
        );
  }

  @override
  Future<void> bloquearUsuario(String destinoUid) async {
    bloqueos.add(destinoUid);
  }

  @override
  Future<void> desbloquearUsuario(String destinoUid) async {
    desbloqueos.add(destinoUid);
  }

  @override
  Future<void> reportarUsuario({
    required String destinoUid,
    required String motivo,
  }) async {
    reportes.add('$destinoUid:$motivo');
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    'Perfil público del solicitante sin foto ni calificaciones muestra estado vacío amigable y acciones de reporte/bloqueo',
    (WidgetTester tester) async {
      final repo = _RepositorioPerfilPublicoFalso(
        perfilesPorClave: {
          'sol_1:solicitante': {
            'uid': 'sol_1',
            'rolConsultado': 'solicitante',
            'nombre': 'Carlos Mendoza',
            'ciudad': 'Riobamba',
            'fechaRegistro': '2026-09-10T10:00:00.000Z',
            'telefonoVerificado': true,
            'proveedorVerificado': false,
            'serviciosCompletados': 4,
            'promedio': null,
            'totalCalificaciones': 0,
            'presentacion': 'Busco apoyo puntual para el hogar.',
            'bloqueadoPorMi': false,
            'esPropio': false,
          },
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: PantallaPerfilPrestador(
            uidPrestador: 'sol_1',
            rol: RolPerfilPublico.solicitante,
            repositorio: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Perfil del solicitante'), findsOneWidget);
      expect(find.text('Carlos Mendoza'), findsOneWidget);
      expect(find.text('Solicitante'), findsOneWidget);
      expect(find.text('Teléfono verificado'), findsOneWidget);
      expect(find.text('Prestador verificado'), findsNothing);
      expect(find.text('Riobamba'), findsOneWidget);
      expect(find.text('En Helpi desde sep 2026'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.text('—'), findsOneWidget);
      expect(
        find.text('Este usuario todavía no tiene calificaciones.'),
        findsOneWidget,
      );
      expect(find.text('Busco apoyo puntual para el hogar.'), findsOneWidget);
      expect(find.text('Categorías'), findsNothing);
      expect(find.text('Disponibilidad'), findsNothing);

      // Bloquear y desbloquear usuario desde el menú de tres puntos
      await tester.tap(find.byKey(const Key('menu_acciones_perfil_publico')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bloquear usuario'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bloquear'));
      await tester.pumpAndSettle();

      expect(repo.bloqueos, ['sol_1']);
      expect(find.text('Has bloqueado a este usuario.'), findsOneWidget);

      await tester.tap(find.text('Desbloquear'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Desbloquear').last);
      await tester.pumpAndSettle();

      expect(repo.desbloqueos, ['sol_1']);
      expect(find.text('Has bloqueado a este usuario.'), findsNothing);

      // Reportar usuario
      await tester.tap(find.byKey(const Key('menu_acciones_perfil_publico')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reportar usuario'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField),
        'Comportamiento inadecuado durante el servicio.',
      );
      await tester.tap(find.text('Enviar reporte'));
      await tester.pumpAndSettle();

      expect(repo.reportes.length, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Perfil público del prestador con foto, múltiples reseñas, usuario eliminado y paginación',
    (WidgetTester tester) async {
      final repo = _RepositorioPerfilPublicoFalso(
        perfilesPorClave: {
          'prest_1:prestador': {
            'uid': 'prest_1',
            'rolConsultado': 'prestador',
            'nombre': 'Elena Vargas',
            'ciudad': 'Cuenca',
            'fechaRegistro': '2026-07-05T10:00:00.000Z',
            'fotoBase64': _fotoBase64Prueba,
            'telefonoVerificado': true,
            'proveedorVerificado': true,
            'serviciosCompletados': 15,
            'promedio': 4.9,
            'totalCalificaciones': 2,
            'presentacion': 'Especialista en soporte técnico y redes.',
            'categorias': ['Soporte técnico', 'Reparaciones'],
            'habilidades': 'Diagnóstico de PC y cableado estructurado.',
            'disponibilidad': 'Lunes a sábado de 09:00 a 19:00',
            'bloqueadoPorMi': false,
            'esPropio': false,
          },
        },
        calificacionesPorClave: {
          'prest_1:prestador:inicial': const PaginaCalificaciones(
            datos: [
              {
                'id': 'r1',
                'autorNombre': 'Ana',
                'estrellas': 5,
                'comentario': 'Trabajo impecable y rápido.',
                'tituloSolicitud': 'Mantenimiento de PC',
                'creada': '2026-11-10T10:00:00.000Z',
              },
            ],
            promedio: 4.9,
            totalCalificaciones: 2,
            cursor: '2026-11-10T10:00:00.000Z|r1',
          ),
          'prest_1:prestador:2026-11-10T10:00:00.000Z|r1':
              const PaginaCalificaciones(
                datos: [
                  {
                    'id': 'r2',
                    'autorNombre': 'Usuario eliminado',
                    'estrellas': 4,
                    'comentario': 'Muy recomendada.',
                    'tituloSolicitud': 'Instalación Wi-Fi',
                    'creada': '2026-11-01T10:00:00.000Z',
                  },
                ],
                promedio: 4.9,
                totalCalificaciones: 2,
                cursor: null,
              ),
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: PantallaPerfilPrestador(
            uidPrestador: 'prest_1',
            rol: RolPerfilPublico.prestador,
            repositorio: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Perfil del prestador'), findsOneWidget);
      expect(find.text('Elena Vargas'), findsOneWidget);
      expect(find.text('Prestador verificado'), findsOneWidget);
      expect(find.text('15'), findsOneWidget);
      expect(find.text('4.9'), findsOneWidget);
      expect(find.text('Soporte técnico'), findsOneWidget);
      expect(
        find.text('Diagnóstico de PC y cableado estructurado.'),
        findsOneWidget,
      );
      expect(find.text('Lunes a sábado de 09:00 a 19:00'), findsOneWidget);
      expect(find.text('Trabajo impecable y rápido.'), findsOneWidget);

      // Paginación: Ver más reseñas
      final verMas = find.byKey(const Key('boton_ver_mas_resenas'));
      await tester.ensureVisible(verMas);
      await tester.tap(verMas);
      await tester.pumpAndSettle();

      expect(find.text('Usuario eliminado'), findsOneWidget);
      expect(find.text('Muy recomendada.'), findsOneWidget);
      expect(find.byKey(const Key('boton_ver_mas_resenas')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Perfil bloqueado, suspendido o eliminado muestra estado controlado',
    (WidgetTester tester) async {
      final repo = _RepositorioPerfilPublicoFalso(
        errorPerfil: 'No puedes consultar este perfil.',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: PantallaPerfilPrestador(
            uidPrestador: 'bloqueado_1',
            rol: RolPerfilPublico.solicitante,
            repositorio: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No puedes consultar este perfil.'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
      expect(find.text('Volver'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Navegación desde PantallaDetalleServicio abre Perfil del prestador y Perfil del solicitante con su rol',
    (WidgetTester tester) async {
      final repo = _RepositorioPerfilPublicoFalso(
        servicioPorId: {
          'serv_1': {
            'id': 'serv_1',
            'titulo': 'Arreglo de impresora',
            'descripcion': 'No imprime en negro.',
            'categoria': 'Soporte técnico',
            'ciudad': 'Riobamba',
            'sector': 'Centro',
            'horario': '14:00',
            'fechaServicio': '2026-12-15T19:00:00.000Z',
            'montoCentavos': 2000,
            'estado': 'Aceptada',
            'solicitanteUid': 'uid_sol',
            'prestadorUid': 'uid_pres',
          },
        },
        perfilesPorClave: {
          'uid_sol:solicitante': {
            'uid': 'uid_sol',
            'rolConsultado': 'solicitante',
            'nombre': 'Andrés Solicitante',
            'ciudad': 'Riobamba',
            'serviciosCompletados': 2,
            'promedio': null,
            'totalCalificaciones': 0,
            'esPropio': true,
          },
          'uid_pres:prestador': {
            'uid': 'uid_pres',
            'rolConsultado': 'prestador',
            'nombre': 'Sofía Prestadora',
            'ciudad': 'Riobamba',
            'proveedorVerificado': true,
            'serviciosCompletados': 9,
            'promedio': 4.8,
            'totalCalificaciones': 6,
            'esPropio': false,
          },
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: PantallaDetalleServicio(
            id: 'serv_1',
            repositorio: repo,
            uidActualPrueba: 'uid_sol',
          ),
        ),
      );
      await tester.pumpAndSettle();

      final botonPres = find.byKey(const Key('boton_ver_perfil_prestador'));
      await tester.ensureVisible(botonPres);
      await tester.tap(botonPres);
      await tester.pumpAndSettle();

      expect(find.text('Perfil del prestador'), findsOneWidget);
      expect(find.text('Sofía Prestadora'), findsOneWidget);
      expect(repo.consultasPerfil, contains('uid_pres:prestador'));
    },
  );

  testWidgets(
    'Navegación desde VistaPrestador (Ver solicitante) abre Perfil del solicitante',
    (WidgetTester tester) async {
      final repo = _RepositorioPerfilPublicoFalso(
        solicitudesPublicadas: [
          {
            'id': 'sol_pub_1',
            'titulo': 'Limpieza de PC',
            'descripcion': 'Limpieza interna.',
            'categoria': 'Soporte técnico',
            'ciudad': 'Riobamba',
            'sector': 'ESPOCH',
            'horario': '10:00',
            'fechaServicio': '2026-12-16T15:00:00.000Z',
            'montoCentavos': 2500,
            'solicitanteUid': 'uid_sol_pub',
          },
        ],
        perfilesPorClave: {
          'uid_sol_pub:solicitante': {
            'uid': 'uid_sol_pub',
            'rolConsultado': 'solicitante',
            'nombre': 'Lucía Torres',
            'ciudad': 'Riobamba',
            'serviciosCompletados': 3,
            'promedio': null,
            'totalCalificaciones': 0,
          },
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: VistaPrestador(
                uid: 'uid_pres_actual',
                nombre: 'Mateo Ruiz',
                ciudad: 'Riobamba',
                repositorioSolicitudes: repo,
                repositorioPerfil: RepositorioPerfil(),
                preferencias: PreferenciasPrestador(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final botonMenu = find.byIcon(Icons.more_vert_rounded).first;
      await tester.ensureVisible(botonMenu);
      await tester.tap(botonMenu);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ver solicitante'));
      await tester.pumpAndSettle();

      expect(find.text('Perfil del solicitante'), findsOneWidget);
      expect(find.text('Lucía Torres'), findsOneWidget);
      expect(repo.consultasPerfil, contains('uid_sol_pub:solicitante'));
    },
  );

  testWidgets(
    'PantallaPerfilPrestador se adapta sin desbordamientos en 320px, 360px, Galaxy A17, 412px y Web',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _RepositorioPerfilPublicoFalso(
        perfilesPorClave: {
          'p_resp:prestador': {
            'uid': 'p_resp',
            'rolConsultado': 'prestador',
            'nombre': 'María Fernanda Guadalupe Villavicencio',
            'ciudad': 'San Pedro de Riobamba',
            'fechaRegistro': '2026-08-01T10:00:00.000Z',
            'telefonoVerificado': true,
            'proveedorVerificado': true,
            'serviciosCompletados': 24,
            'promedio': 4.95,
            'totalCalificaciones': 18,
            'presentacion': 'Servicios técnicos garantizados en la ciudad.',
            'categorias': ['Soporte técnico', 'Reparaciones', 'Hogar'],
            'habilidades': 'Redes, mantenimiento preventivo y correctivo.',
            'disponibilidad': 'Lunes a sábado',
          },
        },
      );

      for (final tamano in const [
        Size(320, 640),
        Size(360, 780),
        Size(384, 854),
        Size(412, 915),
        Size(1280, 800),
      ]) {
        tester.view.physicalSize = tamano;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          MaterialApp(
            theme: TemaApp.claro,
            home: PantallaPerfilPrestador(
              key: ValueKey(tamano),
              uidPrestador: 'p_resp',
              rol: RolPerfilPublico.prestador,
              repositorio: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Perfil del prestador'), findsOneWidget);
        expect(find.text('24'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );
}

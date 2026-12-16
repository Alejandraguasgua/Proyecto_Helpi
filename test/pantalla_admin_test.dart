import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aplicacion_helpi/funcionalidades/administrador/datos/repositorio_admin.dart';
import 'package:aplicacion_helpi/funcionalidades/administrador/presentacion/pantalla_admin.dart';
import 'package:aplicacion_helpi/nucleo/tema/tema_app.dart';

class _RepositorioAdminSimulado implements RepositorioAdmin {
  _RepositorioAdminSimulado({this.autorizado = true});

  final bool autorizado;
  int llamadasEstadisticas = 0;
  int llamadasConfiguracion = 0;
  bool configuracionGuardada = false;

  @override
  String? get uidActual => 'admin_1';

  @override
  Future<bool> esAdministrador() async => autorizado;

  @override
  Future<int> contar(String coleccion, {String? campo, Object? valor}) async {
    if (coleccion == 'usuarios' && campo == null) return 120;
    if (coleccion == 'usuarios' && campo == 'estadoProveedor') return 38;
    if (coleccion == 'usuarios' && campo == 'suspendido') return 3;
    if (coleccion == 'usuarios' && campo == 'esAdmin') return 2;
    if (coleccion == 'solicitudes' && campo == null) return 245;
    if (coleccion == 'solicitudes' && valor == 'Publicada') return 22;
    if (coleccion == 'solicitudes' && valor == 'En Proceso') return 11;
    if (coleccion == 'solicitudes' && valor == 'Completada') return 190;
    if (coleccion == 'solicitudes' && valor == 'Cancelada') return 22;
    return 0;
  }

  @override
  Future<Map<String, dynamic>> estadisticas() async {
    llamadasEstadisticas += 1;
    return {
      'comisionPorcentaje': 13,
      'totales': {
        'comisionesCobradasCentavos': 84500,
        'cantidadRecargas': 29,
        'recargasCentavos': 142000,
        'saldoDisponibleCentavos': 51000,
        'saldoRetenidoCentavos': 6500,
        'valorServiciosCompletadosCentavos': 650000,
      },
      'porMes': [
        {'mes': '2026-07', 'comisionesCentavos': 11000, 'serviciosCompletados': 24},
        {'mes': '2026-08', 'comisionesCentavos': 13500, 'serviciosCompletados': 30},
        {'mes': '2026-09', 'comisionesCentavos': 12000, 'serviciosCompletados': 27},
        {'mes': '2026-10', 'comisionesCentavos': 15000, 'serviciosCompletados': 34},
        {'mes': '2026-11', 'comisionesCentavos': 16000, 'serviciosCompletados': 36},
        {'mes': '2026-12', 'comisionesCentavos': 17000, 'serviciosCompletados': 39},
      ],
    };
  }

  @override
  Stream<List<Map<String, dynamic>>> usuarios() {
    return Stream.value([
      {
        'uid': 'u_sol_1',
        'nombre': 'Camila Morales',
        'correo': 'camila@helpi.ec',
        'telefono': '+593991112233',
        'ciudad': 'Riobamba',
        'sector': 'Centro',
        'rol': 'solicitante',
        'estadoProveedor': 'pendiente',
        'reportesActivos': 1,
        'esAdmin': false,
        'suspendido': false,
      },
      {
        'uid': 'u_prov_1',
        'nombre': 'Mateo Herrera',
        'correo': 'mateo@helpi.ec',
        'telefono': '+593998887766',
        'ciudad': 'Quito',
        'sector': 'Norte',
        'rol': 'prestador',
        'estadoProveedor': 'aprobado',
        'categorias': ['Reparaciones', 'Hogar'],
        'reportesActivos': 0,
        'esAdmin': false,
        'suspendido': false,
        'promedio': 4.9,
        'totalCalificaciones': 12,
      },
    ]);
  }

  @override
  Stream<List<Map<String, dynamic>>> solicitudes() {
    return Stream.value([
      {
        'id': 'sol_1',
        'titulo': 'Instalación de lámpara LED',
        'categoria': 'Reparaciones',
        'ciudad': 'Riobamba',
        'sector': 'Centro',
        'estado': 'Publicada',
        'montoCentavos': 2500,
        'solicitanteUid': 'u_sol_1',
        'creada': '2026-12-10T14:00:00.000Z',
      },
    ]);
  }

  @override
  Future<List<Map<String, dynamic>>> solicitudesProveedor({
    String estado = 'pendiente',
  }) async {
    if (estado != 'pendiente') return [];
    return [
      {
        'uid': 'u_sol_1',
        'nombre': 'Camila Morales',
        'correo': 'camila@helpi.ec',
        'ciudad': 'Riobamba',
        'categorias': ['Tutorías'],
        'estado': 'pendiente',
        'enviada': '2026-12-11T10:00:00.000Z',
      },
    ];
  }

  @override
  Future<Map<String, dynamic>> detalleSolicitudProveedor(String uid) async {
    return {
      'uid': uid,
      'nombre': 'Camila Morales',
      'cedula': '0601234567',
      'correo': 'camila@helpi.ec',
      'telefono': '+593991112233',
      'ciudad': 'Riobamba',
      'sector': 'Centro',
      'categorias': ['Tutorías'],
      'experienciaAnios': 3,
      'descripcion': 'Tutorías de matemáticas y física.',
      'disponibilidad': 'Tardes',
      'estado': 'pendiente',
      'enviada': '2026-12-11T10:00:00.000Z',
      'documentos': <String, dynamic>{},
    };
  }

  @override
  Future<List<Map<String, dynamic>>> reportes({
    String estado = 'abierto',
  }) async {
    if (estado != 'abierto') return [];
    return [
      {
        'id': 'rep_1',
        'estado': 'abierto',
        'motivo': 'Incumplimiento de horario acordado',
        'destinoUid': 'u_prov_1',
        'destinoNombre': 'Mateo Herrera',
        'autorUid': 'u_sol_1',
        'autorNombre': 'Camila Morales',
        'creada': '2026-12-12T09:00:00.000Z',
      },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> mensajesSoporte({
    String estado = 'abierto',
  }) async {
    if (estado != 'abierto') return [];
    return [
      {
        'id': 'sop_1',
        'estado': 'abierto',
        'tema': 'pagos',
        'asunto': 'Consulta sobre recarga',
        'nombre': 'Mateo Herrera',
        'correo': 'mateo@helpi.ec',
        'mensaje': '¿Cuánto tarda en acreditarse una recarga?',
        'creada': '2026-12-12T11:30:00.000Z',
      },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> historial() async {
    return [
      {
        'accion': 'proveedor_aprobado',
        'adminCorreo': 'admin@helpi.ec',
        'objetivoId': 'u_prov_1',
        'creada': '2026-12-12T08:00:00.000Z',
        'detalle': {'nombre': 'Mateo Herrera'},
      },
    ];
  }

  @override
  Future<Map<String, dynamic>> configuracion() async {
    llamadasConfiguracion += 1;
    return {
      'comisionPorcentaje': 13,
      'categorias': ['Hogar', 'Reparaciones', 'Tutorías'],
    };
  }

  @override
  Future<Map<String, dynamic>> guardarConfiguracion({
    List<String>? categorias,
    num? comisionPorcentaje,
  }) async {
    configuracionGuardada = true;
    return {
      'categorias': categorias ?? ['Hogar'],
      'comisionPorcentaje': comisionPorcentaje ?? 13,
    };
  }

  @override
  Future<Map<String, dynamic>> billeteraDe(String uid) async => {
    'disponibleCentavos': 1500,
    'retenidoCentavos': 300,
    'totalComisionesCentavos': 1200,
  };

  @override
  Future<void> ajustarSaldo(String uid, int montoCentavos, String motivo) async {}

  @override
  Future<void> atenderReporte(String id, String estado, {String? nota}) async {}

  @override
  Future<void> cambiarAdministrador(String uid, bool admin) async {}

  @override
  Future<void> eliminarSolicitud(String id, {String? motivo}) async {}

  @override
  Future<Map<String, dynamic>> eliminarUsuario(
    String uid, {
    String? motivo,
  }) async => {'correcto': true};

  @override
  Future<void> enviarAviso(String uid, String mensaje, {String? titulo}) async {}

  @override
  Future<void> reactivarUsuario(String uid) async {}

  @override
  Future<void> responderSoporte(String id, String respuesta) async {}

  @override
  Future<void> retirarSolicitud(String id) async {}

  @override
  Future<void> revisarSolicitudProveedor(
    String uid, {
    required bool aprobar,
    String? motivo,
  }) async {}

  @override
  Future<void> revocarProveedor(String uid, String motivo) async {}

  @override
  Future<void> suspenderUsuario(
    String uid, {
    int? dias,
    String? motivo,
  }) async {}
}

void main() {
  testWidgets('Acceso denegado sin permisos de administrador', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: TemaApp.claro,
        home: PantallaAdmin(
          repositorio: _RepositorioAdminSimulado(autorizado: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('No tienes permiso para ver este panel.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'Escritorio: navega por los 8 apartados, confirma configuración y ejecuta Volver / Cerrar sesión',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _RepositorioAdminSimulado();
      var volvio = false;
      var cerroSesion = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: PantallaAdmin(
            repositorio: repo,
            nombreAdmin: 'Alejandra Admin',
            alVolverAHelpi: () => volvio = true,
            alCerrarSesion: () => cerroSesion = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Dashboard + estadísticas + finanzas
      expect(find.byKey(const Key('admin_menu_escritorio')), findsOneWidget);
      expect(find.text('Indicadores principales'), findsOneWidget);
      expect(find.text('120'), findsOneWidget);
      expect(find.text('USD 845.00'), findsOneWidget);

      // 2. Usuarios (Solicitantes + Prestadores)
      await tester.tap(find.text('Usuarios'));
      await tester.pumpAndSettle();
      expect(find.text('Camila Morales'), findsOneWidget);
      await tester.tap(find.text('Prestadores'));
      await tester.pumpAndSettle();
      expect(find.text('Mateo Herrera'), findsOneWidget);

      // 3. Verificaciones (2 columnas en escritorio)
      await tester.tap(find.text('Verificaciones'));
      await tester.pumpAndSettle();
      expect(find.text('Fotos de identificación'), findsOneWidget);
      expect(find.text('Aprobar proveedor'), findsOneWidget);

      // 4. Solicitudes
      await tester.tap(find.text('Solicitudes'));
      await tester.pumpAndSettle();
      expect(find.text('Instalación de lámpara LED'), findsOneWidget);

      // 5. Reportes
      await tester.tap(find.text('Reportes'));
      await tester.pumpAndSettle();
      expect(find.text('Incumplimiento de horario acordado'), findsOneWidget);

      // 6. Soporte
      await tester.tap(find.text('Soporte'));
      await tester.pumpAndSettle();
      expect(find.text('Consulta sobre recarga'), findsWidgets);

      // 7. Historial
      await tester.tap(find.text('Historial'));
      await tester.pumpAndSettle();
      expect(
        find.text('Aprobó a Mateo Herrera como proveedor'),
        findsOneWidget,
      );

      // 8. Configuración + diálogo de confirmación
      await tester.tap(find.text('Configuración'));
      await tester.pumpAndSettle();
      expect(find.text('Comisión de la plataforma'), findsOneWidget);
      await tester.tap(find.byKey(const Key('admin_boton_guardar_config')));
      await tester.pumpAndSettle();
      expect(find.text('Guardar configuración'), findsOneWidget);
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(repo.configuracionGuardada, isTrue);

      // Espera a que desaparezca el SnackBar inferior antes de pulsar el menú inferior
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Retorno a Helpi y cierre de sesión
      await tester.tap(find.text('Volver a Helpi'));
      await tester.pump();
      expect(volvio, isTrue);

      await tester.tap(find.text('Cerrar sesión'));
      await tester.pump();
      expect(cerroSesion, isTrue);
    },
  );

  testWidgets(
    'Cambio dinámico de tamaño conserva sección y filtros sin repetir consultas al servidor',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _RepositorioAdminSimulado();
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: PantallaAdmin(repositorio: repo, nombreAdmin: 'Admin'),
        ),
      );
      await tester.pumpAndSettle();
      final llamadasIniciales = repo.llamadasEstadisticas;

      // Ir a Usuarios y escribir búsqueda
      await tester.tap(find.text('Usuarios'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('admin_busqueda_usuarios')),
        'Camila',
      );
      await tester.pumpAndSettle();
      expect(find.text('Camila Morales'), findsOneWidget);

      // Redimensionar a Tablet (768x1024) -> NavigationRail visible, filtro conservado
      tester.view.physicalSize = const Size(768, 1024);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('admin_navigation_rail')), findsOneWidget);
      expect(find.text('Camila Morales'), findsOneWidget);
      expect(repo.llamadasEstadisticas, llamadasIniciales);

      // Redimensionar a Móvil (360x780) -> AppBar con botón hamburguesa, filtro conservado
      tester.view.physicalSize = const Size(360, 780);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('admin_boton_menu_movil')), findsOneWidget);
      expect(find.text('Camila Morales'), findsOneWidget);
      expect(repo.llamadasEstadisticas, llamadasIniciales);

      // Abrir Drawer en móvil y navegar a Dashboard
      await tester.tap(find.byKey(const Key('admin_boton_menu_movil')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dashboard'));
      await tester.pumpAndSettle();
      expect(find.text('Indicadores principales'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Sin desbordamientos en los 9 tamaños de pantalla y con escalado de texto 1.3x',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const tamanos = [
        Size(320, 640),
        Size(360, 780),
        Size(384, 854),
        Size(412, 915),
        Size(768, 1024),
        Size(1024, 768),
        Size(1366, 768),
        Size(1440, 900),
        Size(1920, 1080),
      ];

      final repo = _RepositorioAdminSimulado();

      for (final tamano in tamanos) {
        tester.view.physicalSize = tamano;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          MaterialApp(
            theme: TemaApp.claro,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: PantallaAdmin(repositorio: repo, nombreAdmin: 'Admin'),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          tester.takeException(),
          isNull,
          reason: 'No debe haber overflow en ${tamano.width}x${tamano.height}',
        );
      }
    },
  );
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aplicacion_helpi/funcionalidades/inicio/datos/preferencias_prestador.dart';
import 'package:aplicacion_helpi/funcionalidades/inicio/presentacion/componentes/barra_superior_helpi.dart';
import 'package:aplicacion_helpi/funcionalidades/inicio/presentacion/pantalla_inicio.dart';
import 'package:aplicacion_helpi/funcionalidades/inicio/presentacion/vista_prestador.dart';
import 'package:aplicacion_helpi/funcionalidades/registro/datos/repositorio_perfil.dart';
import 'package:aplicacion_helpi/funcionalidades/solicitudes/datos/repositorio_solicitudes.dart';
import 'package:aplicacion_helpi/nucleo/tema/tema_app.dart';

final Uint8List _png1x1 = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

class _RepoSolicitudesMock extends RepositorioSolicitudes {
  _RepoSolicitudesMock(this.lista);

  final List<Map<String, dynamic>> lista;
  final List<String> acciones = [];

  @override
  Future<PaginaSolicitudes> listar(Map<String, String> filtros) async {
    return PaginaSolicitudes(lista, null);
  }

  @override
  Future<void> accion(
    String id,
    String nombre, {
    Map<String, dynamic>? datos,
  }) async {
    acciones.add('$nombre:$id');
  }
}

class _RepoPerfilMock extends RepositorioPerfil {
  @override
  Future<Map<String, dynamic>> actualizarCampos(
    Map<String, dynamic> cambios,
  ) async => cambios;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    'Cabecera diferencia ubicación completa en Solicitante, saldo e icono en Prestador y sin campana duplicada',
    (WidgetTester tester) async {
      var rolActual = 'solicitante';
      var saldoAbierto = 0;
      var ubicacionAbierta = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              body: BarraSuperiorHelpi(
                seccion: 0,
                rol: rolActual,
                ciudad: 'Riobamba',
                sector: 'Espoch',
                nombre: 'María López',
                notificacionesSinLeer: 4,
                saldoCentavos: 1935,
                alAbrirSaldo: () => saldoAbierto += 1,
                alCambiarSeccion: (_) {},
                alCambiarRol: (nuevo) => setState(() => rolActual = nuevo),
                alCambiarUbicacion: () => ubicacionAbierta += 1,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // En Solicitante: ubicación completa "Riobamba (Espoch)", sin saldo, sin campana superior
      expect(find.text('Riobamba (Espoch)'), findsOneWidget);
      expect(find.byKey(const Key('pildora_saldo_cabecera')), findsNothing);
      expect(find.byIcon(Icons.notifications), findsNothing);
      expect(find.byIcon(Icons.notifications_none), findsNothing);

      await tester.tap(find.byKey(const Key('boton_ubicacion_superior')));
      await tester.pumpAndSettle();
      expect(ubicacionAbierta, 1);

      // Cambiar a Prestador
      await tester.tap(find.byKey(const Key('selector_rol_prestador')));
      await tester.pumpAndSettle();

      // En Prestador: saldo "$19,35", solo icono de ubicación (sin texto Riobamba)
      expect(find.text('\$19,35'), findsOneWidget);
      expect(find.text('Riobamba (Espoch)'), findsNothing);
      expect(find.text('Explorar en'), findsNothing);

      await tester.tap(find.byKey(const Key('pildora_saldo_cabecera')));
      await tester.pumpAndSettle();
      expect(saldoAbierto, 1);

      await tester.tap(find.byKey(const Key('boton_ubicacion_superior')));
      await tester.pumpAndSettle();
      expect(ubicacionAbierta, 2);
    },
  );

  testWidgets(
    'Hoja modal Ver detalles soporta descripción extensa con Ver más, fotos y botón Aceptar sin resumen de comisión',
    (WidgetTester tester) async {
      final repo = _RepoSolicitudesMock([
        {
          'id': 'sol_modal',
          'titulo': 'Mantenimiento de PC',
          'categoria': 'Soporte técnico',
          'descripcion':
              'La computadora presenta lentitud extrema al iniciar Windows y necesita limpieza interna completa, cambio de pasta térmica, revisión de ventiladores y verificación del disco sólido para evitar sobrecalentamiento.',
          'ciudad': 'Riobamba',
          'sector': 'Espoch',
          'horario': '15:00',
          'duracionEstimada': '1 hora',
          'fechaServicio': '2026-12-13T15:00:00.000Z',
          'montoCentavos': 1000,
          'distanciaKm': 1.9,
          'solicitanteUid': 'u_carlos',
          'solicitanteNombre': 'Carlos Pérez',
          'solicitanteCalificacion': 4.8,
          'fotos': [base64Encode(_png1x1)],
        },
      ]);

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: VistaPrestador(
                uid: 'u_pres',
                nombre: 'María López',
                ciudad: 'Riobamba',
                sector: 'Espoch',
                latitud: -1.6636,
                longitud: -78.6546,
                repositorioSolicitudes: repo,
                repositorioPerfil: _RepoPerfilMock(),
                preferencias: PreferenciasPrestador(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Abrir hoja modal Ver detalles
      await tester.tap(find.text('Ver detalles'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('hoja_detalle_solicitud_disponible')),
        findsOneWidget,
      );
      expect(find.text('Mantenimiento de PC'), findsWidgets);
      expect(find.text('\$10,00'), findsWidgets);
      expect(find.text('Carlos Pérez'), findsOneWidget);
      expect(find.byKey(const Key('miniatura_foto_detalle_0')), findsOneWidget);

      // No incluye textos financieros de comisión en el resumen modal
      expect(find.textContaining('Te quedan'), findsNothing);
      expect(find.textContaining('Ganancia estimada'), findsNothing);

      // Expandir y contraer descripción larga
      expect(find.text('Ver más'), findsOneWidget);
      await tester.tap(find.byKey(const Key('boton_ver_mas_descripcion')));
      await tester.pumpAndSettle();
      expect(find.text('Ver menos'), findsOneWidget);

      // Tocar Aceptar servicio desde el modal abre el diálogo de confirmación
      final botonAceptarModal = find.byKey(
        const Key('boton_aceptar_desde_detalle_modal'),
      );
      await tester.ensureVisible(botonAceptarModal);
      await tester.tap(botonAceptarModal);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Aceptar solicitud'), findsOneWidget);
    },
  );

  testWidgets(
    'Solicitante y Prestador se adaptan sin overflow en los 9 tamaños requeridos y con escalado de texto 1.3x',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const tamanos = <Size>[
        Size(320, 640),
        Size(360, 780),
        Size(384, 854),
        Size(393, 800),
        Size(412, 915),
        Size(768, 1024),
        Size(1024, 768),
        Size(1366, 768),
        Size(1440, 900),
        Size(1920, 1080),
      ];

      final perfilSolicitante = <String, dynamic>{
        'uid': 'u_sol_resp',
        'nombre': 'María Fernanda',
        'ciudad': 'Riobamba',
        'sector': 'Espoch',
        'rol': 'solicitante',
      };

      final repoPrestador = _RepoSolicitudesMock([
        {
          'id': 's1',
          'titulo': 'Mantenimiento de PC',
          'categoria': 'Soporte técnico',
          'descripcion': 'Limpieza completa.',
          'ciudad': 'Riobamba',
          'sector': 'Espoch',
          'horario': '15:00',
          'fechaServicio': '2026-12-13T15:00:00.000Z',
          'montoCentavos': 1000,
          'distanciaKm': 1.9,
          'solicitanteUid': 'u_c1',
        },
      ]);

      for (final tamano in tamanos) {
        tester.view.physicalSize = tamano;
        tester.view.devicePixelRatio = 1.0;

        // 1. Solicitante con escalado 1.3x
        await tester.pumpWidget(
          MaterialApp(
            theme: TemaApp.claro,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: PantallaInicio(
              key: ValueKey('sol_$tamano'),
              perfil: perfilSolicitante,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('¡Hola, María!'), findsOneWidget);
        expect(find.text('¿En qué podemos ayudarte?'), findsOneWidget);
        expect(find.text('Crear solicitud'), findsOneWidget);
        expect(find.text('Disponible para trabajar'), findsNothing);
        expect(tester.takeException(), isNull);

        // 2. Prestador con cabecera + vista completa y escalado 1.3x
        await tester.pumpWidget(
          MaterialApp(
            theme: TemaApp.claro,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: Scaffold(
              body: Column(
                children: [
                  BarraSuperiorHelpi(
                    seccion: 0,
                    rol: 'prestador',
                    ciudad: 'Riobamba',
                    sector: 'Espoch',
                    nombre: 'María Fernanda',
                    saldoCentavos: 1935,
                    alAbrirSaldo: () {},
                    alCambiarSeccion: (_) {},
                    alCambiarRol: (_) {},
                    alCambiarUbicacion: () {},
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: VistaPrestador(
                        key: ValueKey('pres_$tamano'),
                        uid: 'u_pres_resp',
                        nombre: 'María Fernanda',
                        ciudad: 'Riobamba',
                        sector: 'Espoch',
                        latitud: -1.6636,
                        longitud: -78.6546,
                        repositorioSolicitudes: repoPrestador,
                        repositorioPerfil: _RepoPerfilMock(),
                        preferencias: PreferenciasPrestador(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Disponible para trabajar'), findsOneWidget);
        expect(find.text('\$19,35'), findsOneWidget);
        expect(find.text('Mantenimiento de PC'), findsOneWidget);
        expect(find.text('Solicitudes (1)'), findsOneWidget);
        expect(find.text('5 km'), findsOneWidget);
        expect(find.byKey(const Key('chip_filtro_radio')), findsNothing);

        // Verifica alineación horizontal real: buscador, filtros y Lista/Mapa en la misma fila
        final rectBusqueda = tester.getRect(
          find.byKey(const Key('contenedor_busqueda_prestador')),
        );
        final rectFiltros = tester.getRect(
          find.byKey(const Key('boton_abrir_filtros_prestador')),
        );
        final rectSelector = tester.getRect(
          find.byKey(const Key('selector_lista_mapa_prestador')),
        );
        expect((rectBusqueda.center.dy - rectFiltros.center.dy).abs(), lessThanOrEqualTo(2));
        expect((rectFiltros.center.dy - rectSelector.center.dy).abs(), lessThanOrEqualTo(2));
        expect(rectBusqueda.right, lessThanOrEqualTo(rectFiltros.left + 1));
        expect(rectFiltros.right, lessThanOrEqualTo(rectSelector.left + 1));

        // Verifica transparencia exclusiva del fondo de la cápsula (75 % de opacidad)
        final capsula = tester.widget<Container>(
          find.byKey(const Key('capsula_disponibilidad_banner')),
        );
        final deco = capsula.decoration! as BoxDecoration;
        expect(deco.color!.a, closeTo(0.75, 0.01));
        expect(
          find.ancestor(
            of: find.byKey(const Key('capsula_disponibilidad_banner')),
            matching: find.byType(Opacity),
          ),
          findsNothing,
        );

        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'Estado sin solicitudes es compacto, contextual y sin botones adicionales; Solicitante conserva Todas y categorías',
    (WidgetTester tester) async {
      final repoVacio = _RepoSolicitudesMock(const []);
      final prefs = PreferenciasPrestador();
      await prefs.guardarRadio('u_vacio', 5);

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: VistaPrestador(
                uid: 'u_vacio',
                nombre: 'María López',
                ciudad: 'Riobamba',
                sector: 'Espoch',
                latitud: -1.6636,
                longitud: -78.6546,
                repositorioSolicitudes: repoVacio,
                repositorioPerfil: _RepoPerfilMock(),
                preferencias: prefs,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Solicitudes (0)'), findsOneWidget);
      expect(find.text('5 km'), findsOneWidget);
      expect(find.text('No hay solicitudes disponibles'), findsOneWidget);
      expect(
        find.text('Prueba ampliando el radio de búsqueda.'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('estado_vacio_prestador')),
          matching: find.byType(OutlinedButton),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('estado_vacio_prestador')),
          matching: find.byType(FilledButton),
        ),
        findsNothing,
      );

      // Solicitante conserva Todas y todas las categorías base + Crear solicitud
      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: PantallaInicio(
            perfil: const {
              'uid': 'u_sol_cat',
              'nombre': 'María López',
              'ciudad': 'Riobamba',
              'sector': 'Espoch',
              'rol': 'solicitante',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final categoria in const [
        'Todas',
        'Soporte técnico',
        'Tutorías',
        'Reparaciones',
        'Hogar',
        'Mascotas',
        'Mudanzas',
      ]) {
        expect(find.text(categoria), findsOneWidget);
      }
      expect(find.text('Crear solicitud'), findsOneWidget);
    },
  );
}

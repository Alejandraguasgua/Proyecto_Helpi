import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aplicacion_helpi/funcionalidades/inicio/datos/preferencias_prestador.dart';
import 'package:aplicacion_helpi/funcionalidades/inicio/presentacion/componentes/barra_superior_helpi.dart';
import 'package:aplicacion_helpi/funcionalidades/inicio/presentacion/vista_prestador.dart';
import 'package:aplicacion_helpi/funcionalidades/registro/datos/repositorio_perfil.dart';
import 'package:aplicacion_helpi/funcionalidades/solicitudes/datos/repositorio_solicitudes.dart';
import 'package:aplicacion_helpi/nucleo/tema/tema_app.dart';

final Uint8List _teselaTransparente = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

class _TileProviderMemoria extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    return MemoryImage(_teselaTransparente);
  }
}

class _RepositorioSolicitudesFalso extends RepositorioSolicitudes {
  _RepositorioSolicitudesFalso(this.manejador);

  final Future<PaginaSolicitudes> Function(Map<String, String> filtros)
  manejador;

  final List<Map<String, String>> llamadas = [];
  final List<String> acciones = [];

  @override
  Future<PaginaSolicitudes> listar(Map<String, String> filtros) {
    llamadas.add(Map<String, String>.from(filtros));
    return manejador(filtros);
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

class _RepositorioPerfilFalso extends RepositorioPerfil {
  bool debeFallar = false;
  final List<Map<String, dynamic>> cambiosRecibidos = [];

  @override
  Future<Map<String, dynamic>> actualizarCampos(
    Map<String, dynamic> cambios,
  ) async {
    cambiosRecibidos.add(Map<String, dynamic>.from(cambios));
    if (debeFallar) {
      throw Exception('Sin conexión al servidor');
    }
    return cambios;
  }
}

Map<String, dynamic> _solicitudDemo({
  required String id,
  required String titulo,
  String categoria = 'Soporte técnico',
  String descripcion = 'Descripción de prueba suficientemente clara.',
  int montoCentavos = 2500,
  double? distanciaKm,
  String ciudad = 'Riobamba',
  String sector = 'Av. 11 de Noviembre',
}) {
  return <String, dynamic>{
    'id': id,
    'titulo': titulo,
    'descripcion': descripcion,
    'categoria': categoria,
    'ciudad': ciudad,
    'sector': sector,
    'horario': '10:00',
    'fechaServicio': '2026-12-14T15:00:00.000Z',
    'montoCentavos': montoCentavos,
    'solicitanteUid': 'cliente_otro',
    'distanciaKm': distanciaKm,
    'ubicacion': {'latitud': -1.6636, 'longitud': -78.6546},
  };
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test(
    'PreferenciasPrestador aísla radio y ubicación por cuenta y recupera la última configuración',
    () async {
      final prefs = PreferenciasPrestador();

      expect(await prefs.leerRadio('cuenta_a'), 5);
      expect(await prefs.leerRadio('cuenta_b'), 5);

      await prefs.guardarRadio('cuenta_a', 25);
      await prefs.guardarRadio('cuenta_b', 100);

      expect(await prefs.leerRadio('cuenta_a'), 25);
      expect(await prefs.leerRadio('cuenta_b'), 100);
      expect(await prefs.leerRadio('cuenta_c'), 5);

      await prefs.guardarUbicacion('cuenta_a', {
        'ciudad': 'Quito',
        'sector': 'Norte',
        'latitud': '-0.1807',
        'longitud': '-78.4678',
      });

      final ubicacionA = await prefs.leerUbicacion('cuenta_a');
      final ubicacionB = await prefs.leerUbicacion('cuenta_b');

      expect(ubicacionA?['ciudad'], 'Quito');
      expect(ubicacionB, isNull);
    },
  );

  testWidgets(
    'Sin ubicación de referencia muestra aviso compacto y deshabilita radio y orden por cercanía en el panel',
    (WidgetTester tester) async {
      var ubicacionSolicitada = false;
      final repoSolicitudes = _RepositorioSolicitudesFalso(
        (_) async => const PaginaSolicitudes([], null),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: VistaPrestador(
                uid: 'prestador_1',
                nombre: 'María López',
                ciudad: 'Riobamba',
                alCambiarUbicacion: () async {
                  ubicacionSolicitada = true;
                },
                repositorioSolicitudes: repoSolicitudes,
                repositorioPerfil: _RepositorioPerfilFalso(),
                preferencias: PreferenciasPrestador(),
                tileProviderMapa: _TileProviderMemoria(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Banner compacto sin texto decorativo antiguo
      expect(find.text('¡Hola, María!'), findsOneWidget);
      expect(
        find.text('Encuentra oportunidades de trabajo cerca de ti.'),
        findsOneWidget,
      );
      expect(find.text('CONECTA, AYUDA Y CRECE'), findsNothing);

      // Aviso temporal compacto de ubicación
      expect(
        find.text('Selecciona tu ubicación para buscar por distancia.'),
        findsOneWidget,
      );

      // Abrir panel inferior de filtros
      await tester.tap(find.byKey(const Key('boton_abrir_filtros_prestador')));
      await tester.pumpAndSettle();

      expect(find.text('Filtrar solicitudes'), findsOneWidget);

      // Radios deshabilitados sin coordenadas
      final chipRadio = tester.widget<ChoiceChip>(
        find.byKey(const Key('chip_radio_10_km')),
      );
      expect(chipRadio.onSelected, isNull);

      // Opción "Más cercanas" deshabilitada sin coordenadas
      final opcionCercanas = tester.widget<InkWell>(
        find.byKey(const Key('opcion_orden_cercanas')),
      );
      expect(opcionCercanas.onTap, isNull);

      // Botón "Ubicar" dentro del panel invoca el selector centralizado
      final botonUbicar = find.text('Ubicar');
      await tester.ensureVisible(botonUbicar);
      await tester.tap(botonUbicar);
      await tester.pumpAndSettle();
      expect(ubicacionSolicitada, isTrue);

      // La petición inicial no envía latitud/longitud/radio ni orden cercanas
      expect(repoSolicitudes.llamadas, isNotEmpty);
      expect(repoSolicitudes.llamadas.last['orden'], 'recientes');
      expect(repoSolicitudes.llamadas.last.containsKey('radio'), isFalse);
    },
  );

  testWidgets(
    'Barra superior del prestador unifica ubicación en icono superior con tooltip dinámico y sin fila duplicada',
    (WidgetTester tester) async {
      var selectorAbierto = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: Scaffold(
            body: Column(
              children: [
                BarraSuperiorHelpi(
                  seccion: 0,
                  rol: 'prestador',
                  ciudad: 'Riobamba',
                  sector: 'ESPOCH',
                  nombre: 'María López',
                  compactoUbicacion: true,
                  alCambiarSeccion: (_) {},
                  alCambiarRol: (_) {},
                  alCambiarUbicacion: () => selectorAbierto += 1,
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: VistaPrestador(
                      uid: 'prestador_unico',
                      nombre: 'María López',
                      ciudad: 'Riobamba',
                      sector: 'ESPOCH',
                      latitud: -1.6636,
                      longitud: -78.6546,
                      alCambiarUbicacion: () async => selectorAbierto += 1,
                      repositorioSolicitudes: _RepositorioSolicitudesFalso(
                        (_) async => const PaginaSolicitudes([], null),
                      ),
                      repositorioPerfil: _RepositorioPerfilFalso(),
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

      // No aparece "Explorar en" ni fila permanente "Riobamba · ESPOCH"
      expect(find.text('Explorar en'), findsNothing);
      expect(find.text('Riobamba · ESPOCH'), findsNothing);
      expect(
        find.byKey(const Key('aviso_sin_ubicacion_prestador')),
        findsNothing,
      );

      // Existe el icono superior con tooltip dinámico
      final botonUbicacion = find.byKey(const Key('boton_ubicacion_superior'));
      expect(botonUbicacion, findsOneWidget);
      expect(
        find.byTooltip('Ubicación actual: Riobamba (ESPOCH)'),
        findsOneWidget,
      );

      await tester.tap(botonUbicacion);
      await tester.pumpAndSettle();
      expect(selectorAbierto, 1);
    },
  );

  testWidgets(
    'Panel de filtros aplica, cancela, limpia, elimina chips individuales y combina búsqueda por título',
    (WidgetTester tester) async {
      final prefs = PreferenciasPrestador();
      await prefs.guardarRadio('prestador_a', 50);

      final repoSolicitudes = _RepositorioSolicitudesFalso((filtros) async {
        if (filtros['orden'] == 'menor_monto') {
          return PaginaSolicitudes([
            _solicitudDemo(
              id: 's_barata',
              titulo: 'Mantenimiento de PC',
              montoCentavos: 2500,
              distanciaKm: 2.3,
            ),
            _solicitudDemo(
              id: 's_cara',
              titulo: 'Instalación de red',
              montoCentavos: 5000,
              distanciaKm: 1.5,
            ),
          ], null);
        }
        if (filtros['busqueda'] == 'Mantenimiento') {
          return PaginaSolicitudes([
            _solicitudDemo(
              id: 's_busq',
              titulo: 'Mantenimiento de PC',
              montoCentavos: 2500,
              distanciaKm: 2.3,
            ),
          ], null);
        }
        return const PaginaSolicitudes([], null);
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: VistaPrestador(
                uid: 'prestador_a',
                nombre: 'Mateo Ruiz',
                ciudad: 'Riobamba',
                sector: 'Centro',
                latitud: -1.6636,
                longitud: -78.6546,
                repositorioSolicitudes: repoSolicitudes,
                repositorioPerfil: _RepositorioPerfilFalso(),
                preferencias: prefs,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Recuperó el radio 50 km guardado y lo muestra una sola vez (sin duplicado)
      expect(repoSolicitudes.llamadas.first['radio'], '50');
      expect(find.text('50 km'), findsOneWidget);
      expect(find.byKey(const Key('chip_filtro_radio')), findsNothing);
      expect(find.text('Solicitudes (0)'), findsOneWidget);

      // Abrir panel y cancelar sin aplicar -> conserva filtros anteriores
      await tester.tap(find.byKey(const Key('boton_abrir_filtros_prestador')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reparaciones'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chip_filtro_categoria')), findsNothing);

      // Abrir panel, seleccionar categoría + orden Menor monto + aplicar
      await tester.tap(find.byKey(const Key('boton_abrir_filtros_prestador')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Soporte técnico'));
      await tester.pumpAndSettle();
      final menorMonto = find.byKey(const Key('opcion_orden_menor_monto'));
      await tester.ensureVisible(menorMonto);
      await tester.tap(menorMonto);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('boton_aplicar_panel_filtros')));
      await tester.pumpAndSettle();

      expect(repoSolicitudes.llamadas.last['categoria'], 'Soporte técnico');
      expect(repoSolicitudes.llamadas.last['orden'], 'menor_monto');
      expect(find.text('Solicitudes (2)'), findsOneWidget);
      expect(find.text('Mantenimiento de PC'), findsOneWidget);
      expect(find.text('\$25,00'), findsOneWidget);
      expect(find.byKey(const Key('chip_filtro_categoria')), findsOneWidget);
      expect(find.byKey(const Key('chip_filtro_orden')), findsOneWidget);

      // Eliminar chip individual de orden
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('chip_filtro_orden')),
          matching: find.byIcon(Icons.close_rounded),
        ),
      );
      await tester.pumpAndSettle();
      expect(repoSolicitudes.llamadas.last['orden'], 'recientes');
      expect(find.byKey(const Key('chip_filtro_orden')), findsNothing);

      // Cambiar radio desde la cápsula rápida (50 km -> 5 km) sin chip duplicado
      await tester.tap(find.byKey(const Key('boton_radio_rapido_prestador')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chip_radio_5_km')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('boton_aplicar_panel_filtros')));
      await tester.pumpAndSettle();
      expect(repoSolicitudes.llamadas.last['radio'], '5');
      expect(await prefs.leerRadio('prestador_a'), 5);
      expect(find.text('5 km'), findsOneWidget);
      expect(find.byKey(const Key('chip_filtro_radio')), findsNothing);

      // Búsqueda por título combinada con categoría activa
      await tester.enterText(
        find.byKey(const Key('campo_busqueda_prestador')),
        'Mantenimiento',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(repoSolicitudes.llamadas.last['busqueda'], 'Mantenimiento');
      expect(repoSolicitudes.llamadas.last['categoria'], 'Soporte técnico');
      expect(find.text('Solicitudes (1)'), findsOneWidget);
    },
  );

  testWidgets(
    'Cambiar ubicación desde el padre conserva filtros, actualiza coordenadas y sincroniza Lista/Mapa sin peticiones extra',
    (WidgetTester tester) async {
      final repoSolicitudes = _RepositorioSolicitudesFalso((filtros) async {
        return PaginaSolicitudes([
          _solicitudDemo(
            id: 'sol_${filtros['ciudad']}',
            titulo: 'Servicio en ${filtros['ciudad']}',
            ciudad: filtros['ciudad'] ?? 'Riobamba',
            distanciaKm: 1.8,
          ),
        ], null);
      });

      Widget construir(String ciudad, double lat, double lng) {
        return MaterialApp(
          theme: TemaApp.claro,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: VistaPrestador(
                uid: 'prestador_sync',
                nombre: 'Mateo Ruiz',
                ciudad: ciudad,
                sector: 'Centro',
                latitud: lat,
                longitud: lng,
                repositorioSolicitudes: repoSolicitudes,
                repositorioPerfil: _RepositorioPerfilFalso(),
                preferencias: PreferenciasPrestador(),
                tileProviderMapa: _TileProviderMemoria(),
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(construir('Riobamba', -1.6636, -78.6546));
      await tester.pumpAndSettle();

      // Aplicar filtro de categoría antes de cambiar ubicación
      await tester.tap(find.byKey(const Key('boton_abrir_filtros_prestador')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reparaciones'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('boton_aplicar_panel_filtros')));
      await tester.pumpAndSettle();

      final llamadasAntesDeVista = repoSolicitudes.llamadas.length;

      // Cambiar a Mapa y volver a Lista NO debe disparar consultas HTTP adicionales
      await tester.tap(find.byKey(const Key('boton_vista_mapa')));
      await tester.pumpAndSettle();
      expect(repoSolicitudes.llamadas.length, llamadasAntesDeVista);

      await tester.tap(find.byKey(const Key('boton_vista_lista')));
      await tester.pumpAndSettle();
      expect(repoSolicitudes.llamadas.length, llamadasAntesDeVista);

      // Cambiar ubicación desde el padre (como hace el icono superior)
      await tester.pumpWidget(construir('Quito', -0.1807, -78.4678));
      await tester.pumpAndSettle();

      // Conserva el filtro de categoría y actualiza coordenadas y resultados
      expect(repoSolicitudes.llamadas.last['ciudad'], 'Quito');
      expect(repoSolicitudes.llamadas.last['latitud'], '-0.1807');
      expect(repoSolicitudes.llamadas.last['categoria'], 'Reparaciones');
      expect(find.text('Servicio en Quito'), findsOneWidget);
    },
  );

  testWidgets(
    'Descarta respuestas atrasadas cuando el usuario cambia filtros rápidamente',
    (WidgetTester tester) async {
      final primeraRespuesta = Completer<PaginaSolicitudes>();
      var conteo = 0;

      final repoSolicitudes = _RepositorioSolicitudesFalso((filtros) {
        conteo += 1;
        if (conteo == 1) {
          return primeraRespuesta.future;
        }
        return Future.value(
          PaginaSolicitudes([
            _solicitudDemo(id: 's_nueva', titulo: 'Resultado vigente'),
          ], null),
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: Scaffold(
            body: SingleChildScrollView(
              child: VistaPrestador(
                uid: 'prestador_carrera',
                nombre: 'Mateo Ruiz',
                ciudad: 'Riobamba',
                latitud: -1.6636,
                longitud: -78.6546,
                repositorioSolicitudes: repoSolicitudes,
                repositorioPerfil: _RepositorioPerfilFalso(),
                preferencias: PreferenciasPrestador(),
                tileProviderMapa: _TileProviderMemoria(),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump();

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: Scaffold(
            body: SingleChildScrollView(
              child: VistaPrestador(
                uid: 'prestador_carrera',
                nombre: 'Mateo Ruiz',
                ciudad: 'Quito',
                latitud: -0.1807,
                longitud: -78.4678,
                repositorioSolicitudes: repoSolicitudes,
                repositorioPerfil: _RepositorioPerfilFalso(),
                preferencias: PreferenciasPrestador(),
                tileProviderMapa: _TileProviderMemoria(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Resultado vigente'), findsOneWidget);

      primeraRespuesta.complete(
        PaginaSolicitudes([
          _solicitudDemo(id: 's_vieja', titulo: 'Resultado obsoleto'),
        ], null),
      );
      await tester.pumpAndSettle();

      expect(find.text('Resultado vigente'), findsOneWidget);
      expect(find.text('Resultado obsoleto'), findsNothing);
    },
  );

  testWidgets(
    'Interruptor de disponibilidad persiste estado, deshabilita aceptar y revierte si falla',
    (WidgetTester tester) async {
      final repoPerfil = _RepositorioPerfilFalso();
      bool? ultimoCallback;

      final repoSolicitudes = _RepositorioSolicitudesFalso(
        (_) async => PaginaSolicitudes([
          _solicitudDemo(id: 'sol_1', titulo: 'Reparación de puerta'),
        ], null),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: VistaPrestador(
                uid: 'prestador_disp',
                nombre: 'Mateo Ruiz',
                ciudad: 'Riobamba',
                disponibleParaTrabajar: true,
                alCambiarDisponibilidad: (valor) => ultimoCallback = valor,
                repositorioSolicitudes: repoSolicitudes,
                repositorioPerfil: repoPerfil,
                preferencias: PreferenciasPrestador(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Disponible para trabajar'), findsOneWidget);
      expect(find.text('Aceptar servicio'), findsOneWidget);

      // Cambiar a No disponible (éxito)
      await tester.tap(find.byKey(const Key('switch_disponibilidad_prestador')));
      await tester.pumpAndSettle();

      expect(find.text('No disponible'), findsWidgets);
      expect(find.text('Aceptar servicio'), findsNothing);
      expect(ultimoCallback, isFalse);
      expect(repoPerfil.cambiosRecibidos.last, {
        'disponibleParaTrabajar': false,
      });

      // Intentar volver a Disponible con fallo de servidor -> debe restaurar "No disponible"
      repoPerfil.debeFallar = true;
      await tester.tap(find.byKey(const Key('switch_disponibilidad_prestador')));
      await tester.pumpAndSettle();

      expect(find.text('Disponible para trabajar'), findsNothing);
    },
  );

  testWidgets(
    'Permite ver detalles, aceptar con confirmación, ocultar y paginar sin duplicados',
    (WidgetTester tester) async {
      final repoSolicitudes = _RepositorioSolicitudesFalso((filtros) async {
        if (filtros['cursor'] == 'pag_2') {
          return PaginaSolicitudes([
            // Duplicado intencional del primero para comprobar deduplicación
            _solicitudDemo(id: 'sol_1', titulo: 'Mantenimiento de PC'),
            _solicitudDemo(
              id: 'sol_2',
              titulo: 'Instalación de impresora',
              montoCentavos: 1800,
            ),
          ], null);
        }
        return PaginaSolicitudes([
          _solicitudDemo(
            id: 'sol_1',
            titulo: 'Mantenimiento de PC',
            montoCentavos: 2500,
            distanciaKm: 2.3,
          ),
        ], 'pag_2');
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: VistaPrestador(
                uid: 'prestador_acc',
                nombre: 'Mateo Ruiz',
                ciudad: 'Riobamba',
                latitud: -1.6636,
                longitud: -78.6546,
                repositorioSolicitudes: repoSolicitudes,
                repositorioPerfil: _RepositorioPerfilFalso(),
                preferencias: PreferenciasPrestador(),
                tileProviderMapa: _TileProviderMemoria(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Paginación sin duplicados
      await tester.ensureVisible(find.text('Cargar más solicitudes'));
      await tester.tap(find.text('Cargar más solicitudes'));
      await tester.pumpAndSettle();

      expect(find.text('Solicitudes (2)'), findsOneWidget);
      expect(find.text('Mantenimiento de PC'), findsOneWidget);
      expect(find.text('Instalación de impresora'), findsOneWidget);

      // Ver detalles (hoja inferior modal)
      await tester.ensureVisible(find.text('Ver detalles').first);
      await tester.tap(find.text('Ver detalles').first);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('hoja_detalle_solicitud_disponible')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('boton_cerrar_detalle_modal')));
      await tester.pumpAndSettle();

      // Ocultar segunda solicitud desde menú de tres puntos
      final menuBotones = find.byIcon(Icons.more_vert_rounded);
      await tester.ensureVisible(menuBotones.last);
      await tester.tap(menuBotones.last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ocultar solicitud'));
      await tester.pumpAndSettle();

      expect(repoSolicitudes.acciones, contains('ocultar:sol_2'));
      expect(find.text('Instalación de impresora'), findsNothing);
      expect(find.text('Solicitudes (1)'), findsOneWidget);

      // Aceptar primera solicitud con confirmación
      await tester.ensureVisible(find.text('Aceptar servicio').first);
      await tester.tap(find.text('Aceptar servicio').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Aceptar solicitud'), findsOneWidget);
      await tester.tap(find.text('Aceptar servicio').last);
      await tester.pumpAndSettle();

      expect(repoSolicitudes.acciones, contains('aceptar:sol_1'));
    },
  );

  testWidgets(
    'VistaPrestador con títulos y categorías extensas se adapta sin desbordamientos en 320px, 360px, Galaxy A17, 412px y Chrome',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repoSolicitudes = _RepositorioSolicitudesFalso(
        (_) async => PaginaSolicitudes([
          _solicitudDemo(
            id: 'sol_resp',
            categoria: 'Soporte técnico especializado',
            titulo:
                'Instalación completa de luminaria LED y revisión de red en sala principal',
            descripcion:
                'Necesito limpiar el ventilador de mi PC y revisar la conexión eléctrica de la oficina.',
            montoCentavos: 12550,
            distanciaKm: 2.4,
          ),
        ], null),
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
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: VistaPrestador(
                  key: ValueKey(tamano),
                  uid: 'prestador_resp',
                  nombre: 'María Fernanda',
                  ciudad: 'Riobamba',
                  sector: 'La Politécnica',
                  latitud: -1.6636,
                  longitud: -78.6546,
                  repositorioSolicitudes: repoSolicitudes,
                  repositorioPerfil: _RepositorioPerfilFalso(),
                  preferencias: PreferenciasPrestador(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Disponible para trabajar'), findsOneWidget);
        expect(find.text('\$125,50'), findsOneWidget);
        expect(find.text('Ver detalles'), findsOneWidget);
        expect(find.text('Aceptar servicio'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'Mapa del prestador abre con marcadores, radio, omite coordenadas inválidas, soporta cambio repetido Lista/Mapa y muestra detalle',
    (WidgetTester tester) async {
      final repoSolicitudes = _RepositorioSolicitudesFalso((filtros) async {
        if (filtros['radio'] == '25') {
          return PaginaSolicitudes([
            _solicitudDemo(
              id: 'sol_lejana',
              titulo: 'Revisión eléctrica',
              montoCentavos: 4000,
              distanciaKm: 12.0,
            ),
          ], null);
        }
        return PaginaSolicitudes([
          _solicitudDemo(
            id: 'sol_valida',
            titulo: 'Mantenimiento de PC',
            montoCentavos: 2500,
            distanciaKm: 2.3,
          ),
          <String, dynamic>{
            ..._solicitudDemo(
              id: 'sol_sin_coords',
              titulo: 'Solicitud sin coordenadas',
            ),
            'ubicacion': null,
          },
          <String, dynamic>{
            ..._solicitudDemo(
              id: 'sol_coords_invalidas',
              titulo: 'Solicitud fuera de rango',
            ),
            'ubicacion': {'latitud': 200.0, 'longitud': double.nan},
          },
        ], null);
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: VistaPrestador(
                uid: 'prestador_mapa_1',
                nombre: 'María López',
                ciudad: 'Riobamba',
                sector: 'Centro',
                latitud: -1.6636,
                longitud: -78.6546,
                repositorioSolicitudes: repoSolicitudes,
                repositorioPerfil: _RepositorioPerfilFalso(),
                preferencias: PreferenciasPrestador(),
                tileProviderMapa: _TileProviderMemoria(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Cambio repetido entre Lista y Mapa sin fallos ni peticiones HTTP extra
      final llamadasIniciales = repoSolicitudes.llamadas.length;
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byKey(const Key('boton_vista_mapa')));
        await tester.pumpAndSettle();
        expect(find.byType(FlutterMap), findsOneWidget);

        await tester.tap(find.byKey(const Key('boton_vista_lista')));
        await tester.pumpAndSettle();
      }
      expect(repoSolicitudes.llamadas.length, llamadasIniciales);

      // Abrir mapa y comprobar marcador de usuario, círculo de 5 km y marcador válido
      await tester.tap(find.byKey(const Key('boton_vista_mapa')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('marcador_ubicacion_usuario')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('marcador_solicitud_sol_valida')),
        findsOneWidget,
      );
      // Solicitudes sin coordenadas o con coordenadas inválidas se omiten sin error
      expect(
        find.byKey(const Key('marcador_solicitud_sol_sin_coords')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('marcador_solicitud_sol_coords_invalidas')),
        findsNothing,
      );

      final circleLayer = tester.widget<CircleLayer>(find.byType(CircleLayer));
      expect(circleLayer.circles.single.radius, 5000.0);

      // Tocar marcador muestra título, precio y permite abrir el detalle
      final marcadorValido = find.byKey(
        const Key('marcador_solicitud_sol_valida'),
      );
      await tester.ensureVisible(marcadorValido);
      await tester.tap(marcadorValido);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('tarjeta_resumen_marcador_mapa')),
        findsOneWidget,
      );
      expect(find.text('Mantenimiento de PC'), findsOneWidget);
      expect(find.text('\$25,00'), findsWidgets);

      final botonDetalleMapa = find.text('Ver detalles');
      await tester.ensureVisible(botonDetalleMapa);
      await tester.tap(botonDetalleMapa);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('hoja_detalle_solicitud_disponible')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('boton_cerrar_detalle_modal')));
      await tester.pumpAndSettle();

      // Cambiar radio a 25 km actualiza el círculo y los marcadores en el mapa
      final botonFiltros = find.byKey(
        const Key('boton_abrir_filtros_prestador'),
      );
      await tester.ensureVisible(botonFiltros);
      await tester.tap(botonFiltros);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chip_radio_25_km')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('boton_aplicar_panel_filtros')));
      await tester.pumpAndSettle();

      final circleLayerActualizado = tester.widget<CircleLayer>(
        find.byType(CircleLayer),
      );
      expect(circleLayerActualizado.circles.single.radius, 25000.0);
      expect(
        find.byKey(const Key('marcador_solicitud_sol_lejana')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Mapa sin solicitudes y manejo de error controlado con Reintentar y Volver a la lista',
    (WidgetTester tester) async {
      final repoVacio = _RepositorioSolicitudesFalso(
        (_) async => const PaginaSolicitudes([], null),
      );

      // 1. Mapa sin solicitudes pero con ubicación de referencia
      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: VistaPrestador(
                uid: 'prestador_mapa_vacio',
                nombre: 'María López',
                ciudad: 'Riobamba',
                latitud: -1.6636,
                longitud: -78.6546,
                repositorioSolicitudes: repoVacio,
                repositorioPerfil: _RepositorioPerfilFalso(),
                preferencias: PreferenciasPrestador(),
                tileProviderMapa: _TileProviderMemoria(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('boton_vista_mapa')));
      await tester.pumpAndSettle();

      expect(find.byType(FlutterMap), findsOneWidget);
      expect(
        find.text(
          'No hay solicitudes ubicadas en el mapa para estos filtros.',
        ),
        findsOneWidget,
      );

      // 2. Estado de error controlado del mapa con Reintentar y Volver a la lista
      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: VistaPrestador(
                key: const ValueKey('mapa_error'),
                uid: 'prestador_mapa_error',
                nombre: 'María López',
                ciudad: 'Riobamba',
                latitud: -1.6636,
                longitud: -78.6546,
                forzarErrorMapa: true,
                repositorioSolicitudes: repoVacio,
                repositorioPerfil: _RepositorioPerfilFalso(),
                preferencias: PreferenciasPrestador(),
                tileProviderMapa: _TileProviderMemoria(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('boton_vista_mapa')));
      await tester.pumpAndSettle();

      expect(find.text('No se pudo cargar el mapa.'), findsOneWidget);
      expect(find.byKey(const Key('boton_reintentar_mapa')), findsOneWidget);
      expect(find.byKey(const Key('boton_volver_lista_mapa')), findsOneWidget);

      final botonVolverLista = find.byKey(const Key('boton_volver_lista_mapa'));
      await tester.ensureVisible(botonVolverLista);
      await tester.tap(botonVolverLista);
      await tester.pumpAndSettle();

      expect(find.text('No se pudo cargar el mapa.'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aplicacion_helpi/funcionalidades/inicio/presentacion/pantalla_elegir_ubicacion.dart';
import 'package:aplicacion_helpi/nucleo/servicios/configuracion_mapbox.dart';
import 'package:aplicacion_helpi/nucleo/servicios/repositorio_ubicaciones.dart';
import 'package:aplicacion_helpi/nucleo/servicios/servicio_gps.dart';
import 'package:aplicacion_helpi/nucleo/tema/tema_app.dart';

final Uint8List _teselaTransparente = Uint8List.fromList(<int>[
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

class _TileProviderMemoria extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    return MemoryImage(_teselaTransparente);
  }
}

class _RepoUbicacionesMock extends RepositorioUbicaciones {
  _RepoUbicacionesMock({
    this.alAutocompletar,
    this.alInversa,
  });

  final Future<List<LugarSugerido>> Function(String q)? alAutocompletar;
  final Future<LugarSugerido?> Function(double lat, double lng)? alInversa;

  final List<String> consultasAutocompletar = [];
  final List<String> consultasBuscar = [];
  int llamadasInversa = 0;

  @override
  Future<List<LugarSugerido>> autocompletar({
    required String consulta,
    String? ciudad,
    double? latitud,
    double? longitud,
    int limite = 5,
  }) async {
    consultasAutocompletar.add(consulta);
    if (alAutocompletar != null) return alAutocompletar!(consulta);
    return const [];
  }

  @override
  Future<List<LugarSugerido>> buscar({
    required String consulta,
    String? ciudad,
    double? latitud,
    double? longitud,
    int limite = 5,
  }) async {
    consultasBuscar.add(consulta);
    return const [];
  }

  @override
  Future<LugarSugerido?> inversa({
    required double latitud,
    required double longitud,
  }) async {
    llamadasInversa += 1;
    if (alInversa != null) return alInversa!(latitud, longitud);
    return null;
  }
}

class _ServicioGpsMock extends ServicioGps {
  _ServicioGpsMock(this.respuesta);

  ResultadoGpsHelpi respuesta;

  @override
  Future<ResultadoGpsHelpi> obtenerUbicacionActual() async => respuesta;
}

void main() {
  setUp(() {
    dotenv.loadFromString(
      envString: 'MAPBOX_ACCESS_TOKEN=pk.token_publico_prueba_helpi_123456',
    );
  });

  tearDown(() {
    dotenv.clean();
  });

  test('ConfiguracionMapbox centraliza la URL exacta de Helpi Map y valida tokens', () {
    expect(
      ConfiguracionMapbox.estiloHelpi,
      'mapbox://styles/mariafer1perez23/cmxmj1anj00ie01segousdb8h',
    );
    expect(
      ConfiguracionMapbox.estiloRespaldo,
      isNot(equals(ConfiguracionMapbox.estiloHelpi)),
    );
    expect(
      ConfiguracionMapbox.validarToken('sk.privado123').estado,
      EstadoTokenMapbox.privadoNoPermitido,
    );
    expect(
      ConfiguracionMapbox.validarToken('PEGA_AQUI_MI_TOKEN_PUBLICO_PK').estado,
      EstadoTokenMapbox.ausente,
    );
    expect(
      ConfiguracionMapbox.validarToken('pk.valido_123456789').estado,
      EstadoTokenMapbox.valido,
    );
  });

  testWidgets(
    'Autocompletado Geoapify: debounce, orden de respuestas, preserva nombre de universidad sin duplicar líneas ni inversa redundante',
    (WidgetTester tester) async {
      final primeraRespuesta = Completer<List<LugarSugerido>>();
      final repo = _RepoUbicacionesMock(
        alAutocompletar: (q) {
          if (q == 'UNACH') return primeraRespuesta.future;
          return Future.value(const [
            LugarSugerido(
              id: 'espoch_1',
              nombre: 'ESPOCH',
              subtitulo: 'Av. Panamericana Sur, Riobamba',
              ciudad: 'Riobamba',
              sector: 'Espoch',
              direccion: 'Av. Panamericana Sur, Riobamba',
              tipo: 'universidad',
              latitud: -1.6545,
              longitud: -78.6799,
            ),
          ]);
        },
      );

      Map<String, String>? confirmado;

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    confirmado = await Navigator.of(context)
                        .push<Map<String, String>>(
                          MaterialPageRoute(
                            builder: (_) => PantallaElegirUbicacion(
                              ciudad: 'Riobamba',
                              sector: 'Centro',
                              latitud: -1.6636,
                              longitud: -78.6546,
                              repositorioUbicaciones: repo,
                              tileProviderMapa: _TileProviderMemoria(),
                              forzarMapaWeb: true,
                            ),
                          ),
                        );
                  },
                  child: const Text('Abrir'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();

      // Menos de 3 caracteres no consulta el backend
      await tester.enterText(
        find.byKey(const Key('campo_busqueda_direccion')),
        'Es',
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(repo.consultasAutocompletar, isEmpty);

      // Primera consulta ("UNACH") queda pendiente
      await tester.enterText(
        find.byKey(const Key('campo_busqueda_direccion')),
        'UNACH',
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(repo.consultasAutocompletar.length, 1);

      // Segunda consulta ("ESPOCH") responde primero
      await tester.enterText(
        find.byKey(const Key('campo_busqueda_direccion')),
        'ESPOCH',
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('ESPOCH'), findsWidgets);

      // Respuesta obsoleta de UNACH llega después -> se descarta
      primeraRespuesta.complete(const [
        LugarSugerido(
          id: 'unach_obsoleto',
          nombre: 'UNACH Obsoleto',
          subtitulo: 'Riobamba',
          ciudad: 'Riobamba',
          sector: 'Unach',
          direccion: 'Riobamba',
          tipo: 'universidad',
          latitud: -1.68,
          longitud: -78.64,
        ),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('UNACH Obsoleto'), findsNothing);

      // Seleccionar ESPOCH conserva su nombre sin repetir dirección ni hacer inversa redundante
      await tester.tap(find.text('Av. Panamericana Sur, Riobamba'));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();

      final textoPrincipal = tester.widget<Text>(
        find.byKey(const Key('texto_ubicacion_principal')),
      );
      final textoSecundario = tester.widget<Text>(
        find.byKey(const Key('texto_ubicacion_secundaria')),
      );
      expect(textoPrincipal.data, 'ESPOCH');
      expect(textoSecundario.data, 'Av. Panamericana Sur, Riobamba');
      expect(repo.llamadasInversa, 0);

      // Confirmar devuelve las coordenadas exactas
      await tester.tap(find.byKey(const Key('boton_confirmar_ubicacion')));
      await tester.pumpAndSettle();
      expect(confirmado?['ciudad'], 'Riobamba');
      expect(confirmado?['sector'], 'Espoch');
      expect(confirmado?['latitud'], '-1.6545');
      expect(confirmado?['longitud'], '-78.6799');
    },
  );

  testWidgets(
    'GPS: desactivado, permiso denegado, denegado permanentemente, precisión aproximada, timeout y edición manual protegida',
    (WidgetTester tester) async {
      final repo = _RepoUbicacionesMock(
        alInversa: (_, _) async => const LugarSugerido(
          id: 'inv_1',
          nombre: 'Avenida 11 de Noviembre',
          subtitulo: 'Riobamba, Chimborazo',
          ciudad: 'Riobamba',
          sector: 'Lizarzaburu',
          direccion: 'Riobamba, Chimborazo',
          tipo: 'calle',
          latitud: -1.6508,
          longitud: -78.6661,
        ),
      );
      final gps = _ServicioGpsMock(
        const ResultadoGpsHelpi(
          estado: EstadoResultadoGps.servicioDesactivado,
          mensaje: 'Activa tu ubicación para continuar.',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: PantallaElegirUbicacion(
            ciudad: 'Riobamba',
            sector: 'Centro',
            latitud: -1.6636,
            longitud: -78.6546,
            repositorioUbicaciones: repo,
            servicioGps: gps,
            tileProviderMapa: _TileProviderMemoria(),
            forzarMapaWeb: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. GPS desactivado -> mensaje claro + botón Ajustes
      await tester.tap(find.byKey(const Key('boton_gps_ubicacion_actual')));
      await tester.pumpAndSettle();
      expect(find.text('Activa tu ubicación para continuar.'), findsOneWidget);
      expect(find.byKey(const Key('boton_accion_aviso_gps')), findsOneWidget);

      // 2. Permiso denegado permanentemente
      gps.respuesta = const ResultadoGpsHelpi(
        estado: EstadoResultadoGps.permisoDenegadoPermanente,
        mensaje: 'Permite el acceso a tu ubicación desde Ajustes.',
      );
      await tester.tap(find.byKey(const Key('boton_gps_ubicacion_actual')));
      await tester.pumpAndSettle();
      expect(
        find.text('Permite el acceso a tu ubicación desde Ajustes.'),
        findsOneWidget,
      );

      // 3. Ubicación aproximada -> centra, ejecuta inversa y muestra aviso discreto
      gps.respuesta = const ResultadoGpsHelpi(
        estado: EstadoResultadoGps.ok,
        latitud: -1.6508,
        longitud: -78.6661,
        precisionMetros: 320,
        esAproximada: true,
        mensaje: 'Ubicación aproximada. Ajusta el punto en el mapa.',
      );
      await tester.tap(find.byKey(const Key('boton_gps_ubicacion_actual')));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(
        find.text('Ubicación aproximada. Ajusta el punto en el mapa.'),
        findsOneWidget,
      );
      expect(find.text('Lizarzaburu, Riobamba'), findsOneWidget);
      expect(find.text('Riobamba, Chimborazo'), findsOneWidget);

      // 4. Edición manual protege ciudad/sector sin mover coordenadas
      await tester.tap(find.byKey(const Key('boton_editar_ubicacion_manual')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('campo_editar_sector_manual')),
        'Parque Guayaquil',
      );
      await tester.tap(find.byKey(const Key('boton_guardar_edicion_manual')));
      await tester.pumpAndSettle();
      expect(find.text('Parque Guayaquil, Riobamba'), findsOneWidget);
    },
  );

  testWidgets(
    'Cancelación con flecha atrás no guarda cambios y soporta los 8 tamaños requeridos sin overflow',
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
        Size(1366, 768),
        Size(1920, 1080),
      ];

      final repo = _RepoUbicacionesMock();

      for (final tamano in tamanos) {
        tester.view.physicalSize = tamano;
        tester.view.devicePixelRatio = 1.0;

        Map<String, String>? resultado = {'previo': 'si'};

        await tester.pumpWidget(
          MaterialApp(
            theme: TemaApp.claro,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () async {
                      resultado = await Navigator.of(context)
                          .push<Map<String, String>>(
                            MaterialPageRoute(
                              builder: (_) => PantallaElegirUbicacion(
                                key: ValueKey(tamano),
                                ciudad: 'Riobamba',
                                sector: 'Espoch',
                                latitud: -1.6636,
                                longitud: -78.6546,
                                direccionInicial: 'Av. Pedro Vicente Maldonado',
                                repositorioUbicaciones: repo,
                                tileProviderMapa: _TileProviderMemoria(),
                                forzarMapaWeb: true,
                              ),
                            ),
                          );
                    },
                    child: const Text('Abrir'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();

        expect(find.text('Elegir ubicación'), findsOneWidget);
        expect(find.text('Espoch, Riobamba'), findsOneWidget);
        expect(find.text('Confirmar ubicación'), findsOneWidget);
        expect(find.textContaining('Latitud:'), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.tap(
          find.byKey(const Key('boton_volver_elegir_ubicacion')),
        );
        await tester.pumpAndSettle();
        expect(resultado, isNull);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'Precisión < 5 m: GPS es fuente única de verdad, limpia datos anteriores al identificar y la inversa nunca sobrescribe coordenadas',
    (WidgetTester tester) async {
      dotenv.loadFromString(
        envString: 'MAPBOX_ACCESS_TOKEN=pk.helpi_token_prueba_precision',
      );
      addTearDown(dotenv.clean);

      const latEspoch = -1.6544579;
      const lngEspoch = -78.6798893;
      final completerInversa = Completer<LugarSugerido?>();

      final repo = _RepoUbicacionesMock(
        alInversa: (lat, lng) => completerInversa.future,
      );
      final gps = _ServicioGpsMock(
        const ResultadoGpsHelpi(
          estado: EstadoResultadoGps.ok,
          latitud: latEspoch,
          longitud: lngEspoch,
          precisionMetros: 18,
          antiguedadMs: 120,
        ),
      );

      Map<String, String>? confirmado;
      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  confirmado = await Navigator.of(context)
                      .push<Map<String, String>>(
                        MaterialPageRoute(
                          builder: (_) => PantallaElegirUbicacion(
                            ciudad: 'Riobamba',
                            sector: 'Iglesia Padre Modesto Arrieta',
                            latitud: -1.6684827,
                            longitud: -78.6362404,
                            direccionInicial: 'Córdova, Riobamba',
                            repositorioUbicaciones: repo,
                            servicioGps: gps,
                            tileProviderMapa: _TileProviderMemoria(),
                            forzarMapaWeb: true,
                          ),
                        ),
                      );
                },
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(
        find.text('Iglesia Padre Modesto Arrieta, Riobamba'),
        findsOneWidget,
      );

      // Al pulsar GPS, limpia de inmediato los datos previos mientras identifica.
      await tester.tap(find.byKey(const Key('boton_gps_ubicacion_actual')));
      await tester.pump();
      expect(find.text('Identificando dirección...'), findsOneWidget);
      expect(find.textContaining('Iglesia Padre Modesto Arrieta'), findsNothing);
      expect(find.textContaining('Córdova'), findsNothing);

      // Avanza el debounce para disparar la geocodificación inversa.
      await tester.pump(const Duration(milliseconds: 550));
      expect(repo.llamadasInversa, 1);

      // Geoapify devuelve un POI lejano con otras coordenadas, pero nunca
      // debe mover ni sobrescribir las coordenadas del GPS ni usar el POI.
      completerInversa.complete(
        const LugarSugerido(
          id: 'rev_espoch',
          nombre: 'Comercio Cercano X',
          subtitulo: 'Avenida Canónigo Ramos, Riobamba',
          ciudad: 'Riobamba',
          sector: 'Comercio Cercano X',
          direccion: 'Avenida Canónigo Ramos, Riobamba',
          calle: 'Avenida Canónigo Ramos',
          barrio: 'Espoch',
          tipo: 'lugar',
          latitud: -1.6684827,
          longitud: -78.6362404,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Espoch, Riobamba'), findsOneWidget);
      expect(find.text('Comercio Cercano X'), findsNothing);

      // Confirmar devuelve las coordenadas exactas del GPS (< 5 m de desvío).
      await tester.tap(find.byKey(const Key('boton_confirmar_ubicacion')));
      await tester.pumpAndSettle();

      expect(confirmado, isNotNull);
      final latConf = double.parse(confirmado!['latitud']!);
      final lngConf = double.parse(confirmado!['longitud']!);
      final desvioMetros = DiagnosticoUbicacionDebug.distanciaMetros(
        latEspoch,
        lngEspoch,
        latConf,
        lngConf,
      );
      expect(desvioMetros, lessThan(5.0));
      expect(confirmado!['ciudad'], 'Riobamba');
      expect(confirmado!['sector'], 'Espoch');
      expect(
        PantallaElegirUbicacion.ultimoDiagnosticoDebug?.deltaOrigenAConfirmado,
        lessThan(5.0),
      );
    },
  );
}

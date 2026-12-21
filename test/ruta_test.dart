import 'dart:async';
import 'dart:convert';

import 'package:aplicacion_helpi/funcionalidades/inicio/datos/preferencias_prestador.dart';
import 'package:aplicacion_helpi/funcionalidades/inicio/presentacion/pantalla_elegir_ubicacion.dart';
import 'package:aplicacion_helpi/funcionalidades/solicitudes/datos/repositorio_solicitudes.dart';
import 'package:aplicacion_helpi/funcionalidades/solicitudes/presentacion/pantalla_detalle_servicio.dart';
import 'package:aplicacion_helpi/funcionalidades/solicitudes/presentacion/pantalla_ruta.dart';
import 'package:aplicacion_helpi/nucleo/servicios/cliente_api.dart';
import 'package:aplicacion_helpi/nucleo/servicios/coordenadas.dart';
import 'package:aplicacion_helpi/nucleo/servicios/rutas_mapa.dart';
import 'package:aplicacion_helpi/nucleo/servicios/servicio_gps.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

const destino = LatLng(-1.67, -78.65);
const origen = LatLng(-1.66, -78.64);
const datos = {
  'latitud': '-1.66',
  'longitud': '-78.64',
  'sector': 'Centro',
  'ciudad': 'Riobamba',
};
const recorrido = (
  puntos: [origen, LatLng(-1.665, -78.65), destino],
  metros: 3400,
  segundos: 711,
);

class _Api extends ClienteApi {
  _Api(this.datosRuta);
  final Map<String, dynamic> datosRuta;
  @override
  Future<Map<String, dynamic>> enviar(
    String metodo,
    String ruta, {
    Map<String, dynamic>? datos,
    Map<String, String>? consulta,
    bool silenciosa = false,
    bool permitirReintento = true,
  }) async {
    expect(metodo, 'GET');
    expect(ruta, '/ruta');
    expect(consulta, {
      'origenLat': '-1.66',
      'origenLng': '-78.64',
      'destinoLat': '-1.67',
      'destinoLng': '-78.65',
    });
    return {'datos': datosRuta};
  }
}

class _Gps extends ServicioGps {
  @override
  Future<ResultadoGpsHelpi> obtenerUbicacionActual() async =>
      const ResultadoGpsHelpi(
        estado: EstadoResultadoGps.ok,
        latitud: -1.68,
        longitud: -78.66,
      );
}

class _Repo extends RepositorioSolicitudes {
  @override
  Future<Map<String, dynamic>> obtener(String id) async => {
    'id': id,
    'titulo': 'Reparar mesa',
    'ciudad': 'Riobamba',
    'sector': 'Centro',
    'ubicacion': {'latitud': -1.67, 'longitud': -78.65},
  };
}

class _Teselas extends TileProvider {
  final imagen = MemoryImage(
    base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAACklEQVR4nGMAAQAABQABDQottAAAAABJRU5ErkJggg==',
    ),
  );
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      imagen;
}

Widget pantalla(
  String uid, {
  Future<Recorrido?> Function(LatLng, LatLng)? calcular,
  Future<bool> Function(Uri)? abrir,
}) => MaterialApp(
  home: PantallaRuta(
    uid: uid,
    destino: destino,
    titulo: 'Reparar mesa',
    direccion: 'Centro, Riobamba',
    gps: _Gps(),
    tileProvider: _Teselas(),
    calcular: calcular ?? (a, b) async => recorrido,
    abrir: abrir ?? (_) async => true,
  ),
);

void main() {
  setUp(() => dotenv.loadFromString(envString: "MAPBOX_ACCESS_TOKEN="));
  tearDown(dotenv.clean);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'La ubicación confirmada persiste por UID y rechaza coordenadas inválidas',
    () async {
      await PreferenciasPrestador().guardarUbicacion('A', datos);
      final prefs = PreferenciasPrestador();
      expect(puntoUbicacion(await prefs.leerUbicacion('A')), origen);
      expect(await prefs.leerUbicacion('B'), isNull);
      expect(await prefs.leerUbicacion(null), isNull);
      await prefs.guardarUbicacion('A', {...datos, 'latitud': 'NaN'});
      expect(puntoUbicacion(await prefs.leerUbicacion('A')), origen);
      for (final par in [
        [null, 0],
        ['', 0],
        [double.nan, 1],
        [1, double.infinity],
        [91, 0],
        [0, -181],
      ]) {
        expect(leerPunto(par[0], par[1]), isNull);
      }
      expect(leerPunto(0, 0), const LatLng(0, 0));
    },
  );

  test('Solo acepta geometría y métricas reales de OSRM', () async {
    final datosRuta = {
      'fuente': 'osrm',
      'distanciaMetros': 3400,
      'duracionSegundos': 711,
      'puntos': [
        [-1.66, -78.64],
        [-1.665, -78.65],
        [-1.67, -78.65],
      ],
    };
    final ruta = await RutasMapa.calcular(
      origen,
      destino,
      api: _Api(datosRuta),
    );
    expect(ruta?.puntos, recorrido.puntos);
    expect(ruta?.metros, 3400);
    expect(ruta?.segundos, 711);
    for (final cambio in [
      {'fuente': 'linea_recta'},
      {'puntos': []},
      {
        'puntos': [
          [0, 0],
          [99, 12],
          [1, 1],
        ],
      },
      {'duracionSegundos': -1},
      {'distanciaMetros': null},
    ]) {
      expect(
        await RutasMapa.calcular(
          origen,
          destino,
          api: _Api({...datosRuta, ...cambio}),
        ),
        isNull,
      );
    }
  });

  test(
    'Google Maps mantiene el origen manual y reintenta en navegador',
    () async {
      final uri = RutasMapa.googleMaps(destino, origenManual: origen);
      expect(uri.host, 'www.google.com');
      expect(uri.path, '/maps/dir/');
      expect(uri.queryParameters['origin'], '-1.66,-78.64');
      expect(uri.queryParameters['destination'], '-1.67,-78.65');
      final modos = <LaunchMode>[];
      expect(
        await RutasMapa.abrirGoogleMaps(
          uri,
          lanzar: (url, mode) async {
            modos.add(mode);
            if (mode == LaunchMode.externalApplication) {
              throw StateError('sin aplicación');
            }
            return true;
          },
        ),
        isTrue,
      );
      expect(modos, [
        if (!kIsWeb) LaunchMode.externalApplication,
        LaunchMode.platformDefault,
      ]);
    },
  );

  testWidgets(
    'Sin origen, ofrece elegir en mapa y guarda el punto confirmado',
    (tester) async {
      await PreferenciasPrestador().guardarUbicacion('demo', datos);
      await tester.pumpWidget(pantalla('A'));
      await tester.pumpAndSettle();
      expect(find.text('Usar mi ubicación'), findsOneWidget);
      await tester.tap(find.text('Elegir en mapa'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final selector = tester.element(find.byType(PantallaElegirUbicacion));
      Navigator.pop(selector, datos);
      await tester.pumpAndSettle();
      expect(await PreferenciasPrestador().leerUbicacion('A'), datos);
      expect(find.text('Desde tu ubicación guardada'), findsOneWidget);
    },
  );

  testWidgets('Cambio de cuenta descarta respuestas atrasadas', (tester) async {
    await PreferenciasPrestador().guardarUbicacion('A', datos);
    final pendiente = Completer<Recorrido?>();
    await tester.pumpWidget(
      pantalla('A', calcular: (a, b) => pendiente.future),
    );
    await tester.pump();
    await tester.pumpWidget(pantalla('B'));
    pendiente.complete(recorrido);
    await tester.pumpAndSettle();
    expect(find.text('Elegir en mapa'), findsOneWidget);
    expect(find.byType(PolylineLayer), findsNothing);
    expect(find.text('12 min'), findsNothing);
  });

  testWidgets('GPS recalcula sin sustituir el punto manual y abre navegación', (
    tester,
  ) async {
    await PreferenciasPrestador().guardarUbicacion('A', datos);
    final puntos = <LatLng>[];
    Uri? enlace;
    await tester.pumpWidget(
      pantalla(
        'A',
        calcular: (a, b) async {
          puntos.add(a);
          return recorrido;
        },
        abrir: (url) async {
          enlace = url;
          return true;
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('12 min'), findsOneWidget);
    expect(find.textContaining('3,4 km'), findsOneWidget);
    await tester.tap(find.byTooltip('Usar mi ubicación'));
    await tester.pumpAndSettle();
    expect(puntos, [origen, const LatLng(-1.68, -78.66)]);
    expect(find.text('Desde tu ubicación actual'), findsOneWidget);
    await tester.tap(find.text('Abrir en Google Maps'));
    expect(enlace?.queryParameters['origin'], isNull);
    expect(enlace?.queryParameters['dir_action'], 'navigate');
    expect(await PreferenciasPrestador().leerUbicacion('A'), datos);
  });

  testWidgets('Error de conexión y ruta inexistente no dibujan rectas', (
    tester,
  ) async {
    await PreferenciasPrestador().guardarUbicacion('A', datos);
    var intentos = 0;
    await tester.pumpWidget(
      pantalla(
        'A',
        calcular: (a, b) async {
          if (++intentos == 1) throw StateError('error técnico');
          return null;
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('conexión'), findsOneWidget);
    await tester.tap(find.byTooltip('Actualizar ruta'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No hay ruta'), findsOneWidget);
    expect(find.byType(PolylineLayer), findsNothing);
    expect(find.text('Abrir en Google Maps'), findsOneWidget);
  });

  testWidgets(
    'Ruta sin desbordamientos en móviles, horizontal, tablet y escritorio',
    (tester) async {
      await PreferenciasPrestador().guardarUbicacion('A', datos);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(pantalla('A'));
      for (final size in [
        const Size(320, 480),
        const Size(360, 800),
        const Size(800, 360),
        const Size(768, 1024),
        const Size(1366, 768),
      ]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          tester
              .getRect(find.byType(FlutterMap))
              .overlaps(tester.getRect(find.text('Abrir en Google Maps'))),
          isFalse,
        );
        expect(
          find.byTooltip('Ver ruta completa').hitTestable(),
          findsOneWidget,
        );
      }
    },
  );

  testWidgets('Desde el detalle se abre la ruta con el destino del servicio', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PantallaDetalleServicio(
          id: 'servicio',
          repositorio: _Repo(),
          uidActualPrueba: 'A',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Cómo llegar'));
    await tester.tap(find.text('Cómo llegar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    final ruta = tester.widget<PantallaRuta>(find.byType(PantallaRuta));
    expect(ruta.destino, destino);
    expect(ruta.direccion, 'Centro, Riobamba');
    expect(ruta.titulo, 'Reparar mesa');
    await tester.pumpWidget(const SizedBox());
  });
}

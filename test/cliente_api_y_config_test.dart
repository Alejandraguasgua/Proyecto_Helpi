import 'dart:convert';

import 'package:aplicacion_helpi/nucleo/servicios/cliente_api.dart';
import 'package:aplicacion_helpi/nucleo/servicios/configuracion_api.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  setUp(() {
    ClienteApi.reiniciarEstadoConexion();
  });

  group('ConfiguracionApi', () {
    test('prioriza URL explícita y elimina barras finales', () {
      final url = ConfiguracionApi.resolverUrlBase(
        urlExplicita: 'http://192.168.1.25:3000/api///',
        entorno: 'produccion',
        esWeb: false,
        plataforma: TargetPlatform.android,
      );
      expect(url, 'http://192.168.1.25:3000/api');
    });

    test('resuelve localhost para Web/Chrome y 10.0.2.2 para Android en entorno local', () {
      expect(
        ConfiguracionApi.resolverUrlBase(
          entorno: 'local',
          esWeb: true,
          plataforma: TargetPlatform.windows,
          hostWeb: 'localhost',
        ),
        'http://localhost:3000/api',
      );

      expect(
        ConfiguracionApi.resolverUrlBase(
          entorno: 'local',
          esWeb: true,
          plataforma: TargetPlatform.windows,
          hostWeb: '127.0.0.1',
        ),
        'http://127.0.0.1:3000/api',
      );

      expect(
        ConfiguracionApi.resolverUrlBase(
          entorno: 'local',
          esWeb: false,
          plataforma: TargetPlatform.android,
        ),
        'http://10.0.2.2:3000/api',
      );
    });

    test('conserva Render en producción por defecto', () {
      expect(
        ConfiguracionApi.resolverUrlBase(
          entorno: 'produccion',
          esWeb: true,
          plataforma: TargetPlatform.windows,
        ),
        ConfiguracionApi.urlProduccion,
      );
    });
  });

  group('ClienteApi', () {
    test('evita solicitudes silenciosas repetitivas tras fallo de red y oculta URLs al usuario', () async {
      var llamadasHttp = 0;
      var ahora = DateTime.utc(2026, 12, 11, 12, 0, 0);
      var servidorDisponible = false;

      final api = ClienteApi(
        urlBase: 'http://localhost:3000/api',
        obtenerToken: ({bool forzarRefresco = false}) async => 'token_valido',
        reloj: () => ahora,
        crearCliente: () => MockClient((solicitud) async {
          llamadasHttp += 1;
          if (!servidorDisponible) {
            throw http.ClientException('Failed to fetch', solicitud.url);
          }
          return http.Response(jsonEncode({'total': 4}), 200);
        }),
      );

      await expectLater(
        api.enviar('GET', '/notificaciones/sin-leer', silenciosa: true),
        throwsA(
          isA<ErrorApiHelpi>()
              .having((e) => e.esErrorConexion, 'esErrorConexion', true)
              .having((e) => e.mensaje.contains('localhost:3000'), 'sinUrl', false)
              .having((e) => e.mensaje.contains('http://'), 'sinEsquema', false),
        ),
      );
      expect(llamadasHttp, 1);

      // Dentro de la pausa (5 s después), la petición silenciosa se corta sin abrir socket.
      ahora = ahora.add(const Duration(seconds: 5));
      await expectLater(
        api.enviar('GET', '/notificaciones/avisos-pendientes', silenciosa: true),
        throwsA(isA<ErrorApiHelpi>().having((e) => e.esErrorConexion, 'esErrorConexion', true)),
      );
      expect(llamadasHttp, 1);

      // Si el servidor vuelve y el usuario hace una acción explícita (silenciosa: false),
      // se recupera de inmediato y limpia la pausa.
      servidorDisponible = true;
      final respuesta = await api.enviar('GET', '/perfil');
      expect(respuesta['total'], 4);
      expect(llamadasHttp, 2);

      // Las llamadas silenciosas vuelven a ejecutarse normalmente.
      final respuestaSilenciosa = await api.enviar(
        'GET',
        '/notificaciones/sin-leer',
        silenciosa: true,
      );
      expect(respuestaSilenciosa['total'], 4);
      expect(llamadasHttp, 3);
    });

    test('reintenta una sola vez GET ante 503/timeout, pero nunca reintenta PATCH', () async {
      var llamadasGet = 0;
      final apiGet = ClienteApi(
        urlBase: 'http://localhost:3000/api',
        obtenerToken: ({bool forzarRefresco = false}) async => 'token_valido',
        crearCliente: () => MockClient((_) async {
          llamadasGet += 1;
          if (llamadasGet == 1) {
            return http.Response(
              jsonEncode({'mensaje': 'Temporalmente ocupado'}),
              503,
            );
          }
          return http.Response(jsonEncode({'datos': {'rol': 'prestador'}}), 200);
        }),
      );

      final resGet = await apiGet.enviar('GET', '/perfil');
      expect((resGet['datos'] as Map)['rol'], 'prestador');
      expect(llamadasGet, 2);

      var llamadasPatch = 0;
      final apiPatch = ClienteApi(
        urlBase: 'http://localhost:3000/api',
        obtenerToken: ({bool forzarRefresco = false}) async => 'token_valido',
        crearCliente: () => MockClient((_) async {
          llamadasPatch += 1;
          return http.Response(
            jsonEncode({'mensaje': 'Servicio temporalmente no disponible'}),
            503,
          );
        }),
      );

      await expectLater(
        apiPatch.enviar('PATCH', '/perfil', datos: {'rol': 'prestador'}),
        throwsA(isA<ErrorApiHelpi>().having((e) => e.codigoEstado, 'codigoEstado', 503)),
      );
      expect(llamadasPatch, 1);
    });

    test('renueva el token forzadamente una vez ante HTTP 401', () async {
      final refrescos = <bool>[];
      var intentos = 0;

      final api = ClienteApi(
        urlBase: 'http://localhost:3000/api',
        obtenerToken: ({bool forzarRefresco = false}) async {
          refrescos.add(forzarRefresco);
          return forzarRefresco ? 'token_nuevo' : 'token_viejo';
        },
        crearCliente: () => MockClient((solicitud) async {
          intentos += 1;
          if (solicitud.headers['Authorization'] == 'Bearer token_viejo') {
            return http.Response(
              jsonEncode({'mensaje': 'Token expirado'}),
              401,
            );
          }
          return http.Response(jsonEncode({'datos': {'rol': 'prestador'}}), 200);
        }),
      );

      final res = await api.enviar('PATCH', '/perfil', datos: {'rol': 'prestador'});
      expect((res['datos'] as Map)['rol'], 'prestador');
      expect(intentos, 2);
      expect(refrescos, [false, true]);
    });
  });
}

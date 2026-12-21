import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../funcionalidades/solicitudes/presentacion/pantalla_ruta.dart';
import 'cliente_api.dart';
import 'coordenadas.dart';

typedef Recorrido = ({List<LatLng> puntos, int metros, int segundos});

abstract final class RutasMapa {
  static LatLng? coordenadas(Object? ubicacion) => puntoUbicacion(ubicacion);

  static String direccion(Map<String, dynamic> servicio) {
    final ubicacion = servicio['ubicacion'];
    final calle =
        servicio['direccion'] ??
        (ubicacion is Map ? ubicacion['direccion'] : null);
    return [
          calle,
          if ('${calle ?? ''}'.trim().isEmpty) servicio['sector'],
          servicio['ciudad'],
        ]
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .join(', ');
  }

  static Future<void> abrirComoLlegar(
    BuildContext context,
    Map<String, dynamic> servicio,
  ) async {
    final destino = coordenadas(servicio['ubicacion']);
    if (destino == null) return;
    final auth = Firebase.apps.isEmpty ? null : FirebaseAuth.instance;
    final cambios = auth?.authStateChanges().map((u) => u?.uid).distinct();
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => StreamBuilder<String?>(
          initialData: auth?.currentUser?.uid,
          stream: cambios,
          builder: (_, sesion) => PantallaRuta(
            key: ValueKey(sesion.data),
            uid: sesion.data,
            destino: destino,
            titulo: '${servicio['titulo'] ?? 'Servicio'}',
            direccion: direccion(servicio),
          ),
        ),
      ),
    );
  }

  static Future<Recorrido?> calcular(
    LatLng origen,
    LatLng destino, {
    ClienteApi? api,
  }) async {
    final respuesta = await (api ?? ClienteApi()).enviar(
      'GET',
      '/ruta',
      permitirReintento: false,
      consulta: {
        'origenLat': '${origen.latitude}',
        'origenLng': '${origen.longitude}',
        'destinoLat': '${destino.latitude}',
        'destinoLng': '${destino.longitude}',
      },
    );
    if (respuesta['_sinConexion'] == true) {
      throw const ErrorApiHelpi(mensaje: 'Sin conexión', esErrorConexion: true);
    }
    final datos = respuesta['datos'];
    // El servidor también devuelve estimaciones "linea_recta" si falla OSRM.
    if (datos is! Map || datos['fuente'] != 'osrm') return null;
    final geometria = datos['puntos'];
    final metros = datos['distanciaMetros'];
    final segundos = datos['duracionSegundos'];
    if (geometria is! List ||
        geometria.length < 2 ||
        metros is! num ||
        !metros.isFinite ||
        metros < 0 ||
        segundos is! num ||
        !segundos.isFinite ||
        segundos < 0) {
      return null;
    }
    final puntos = <LatLng>[];
    for (final par in geometria) {
      if (par is! List || par.length < 2) return null;
      final punto = leerPunto(par[0], par[1]);
      if (punto == null) return null;
      puntos.add(punto);
    }
    return (puntos: puntos, metros: metros.round(), segundos: segundos.round());
  }

  static Uri googleMaps(LatLng destino, {LatLng? origenManual}) =>
      Uri.https('www.google.com', '/maps/dir/', {
        'api': '1',
        'destination': '${destino.latitude},${destino.longitude}',
        'travelmode': 'driving',
        if (origenManual != null)
          'origin': '${origenManual.latitude},${origenManual.longitude}'
        else
          'dir_action': 'navigate',
      });

  static Future<bool> abrirGoogleMaps(
    Uri url, {
    Future<bool> Function(Uri, LaunchMode)? lanzar,
  }) async {
    for (final modo in [
      if (!kIsWeb) LaunchMode.externalApplication,
      LaunchMode.platformDefault,
    ]) {
      try {
        final abierto =
            await (lanzar?.call(url, modo) ??
                launchUrl(url, mode: modo, webOnlyWindowName: '_blank'));
        if (abierto) return true;
      } catch (_) {
        // El navegador puede seguir disponible si falla la aplicación externa.
      }
    }
    return false;
  }
}

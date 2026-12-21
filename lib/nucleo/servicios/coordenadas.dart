import 'package:latlong2/latlong.dart';

/// Las preferencias guardan texto y la API devuelve números.
LatLng? leerPunto(Object? latitud, Object? longitud) {
  double? valor(Object? v) => v is num
      ? v.toDouble()
      : v is String
      ? double.tryParse(v)
      : null;
  final lat = valor(latitud);
  final lng = valor(longitud);
  if (lat == null ||
      lng == null ||
      !lat.isFinite ||
      !lng.isFinite ||
      lat.abs() > 90 ||
      lng.abs() > 180) {
    return null;
  }
  return LatLng(lat, lng);
}

LatLng? puntoUbicacion(Object? datos) =>
    datos is Map ? leerPunto(datos['latitud'], datos['longitud']) : null;

import 'cliente_api.dart';

class LugarSugerido {
  const LugarSugerido({
    required this.id,
    required this.nombre,
    required this.subtitulo,
    required this.ciudad,
    required this.sector,
    required this.direccion,
    this.calle = '',
    this.barrio = '',
    required this.tipo,
    required this.latitud,
    required this.longitud,
    this.distanciaKm,
  });

  final String id;
  final String nombre;
  final String subtitulo;
  final String ciudad;
  final String sector;
  final String direccion;
  final String calle;
  final String barrio;
  final String tipo;
  final double latitud;
  final double longitud;
  final double? distanciaKm;

  factory LugarSugerido.fromJson(Map<String, dynamic> json) {
    return LugarSugerido(
      id: (json['id'] ?? '').toString(),
      nombre: (json['nombre'] ?? '').toString().trim(),
      subtitulo: (json['subtitulo'] ?? '').toString().trim(),
      ciudad: (json['ciudad'] ?? '').toString().trim(),
      sector: (json['sector'] ?? '').toString().trim(),
      direccion: (json['direccion'] ?? '').toString().trim(),
      calle: (json['calle'] ?? '').toString().trim(),
      barrio: (json['barrio'] ?? '').toString().trim(),
      tipo: (json['tipo'] ?? 'lugar').toString().trim(),
      latitud: ((json['latitud'] as num?) ?? 0).toDouble(),
      longitud: ((json['longitud'] as num?) ?? 0).toDouble(),
      distanciaKm: (json['distanciaKm'] as num?)?.toDouble(),
    );
  }
}

/// Repositorio de búsqueda y geocodificación respaldado por Geoapify en el backend.
/// La clave API nunca se almacena ni expone en Flutter Web ni Android.
class RepositorioUbicaciones {
  RepositorioUbicaciones({ClienteApi? api}) : _api = api ?? ClienteApi();

  final ClienteApi _api;

  Future<List<LugarSugerido>> autocompletar({
    required String consulta,
    String? ciudad,
    double? latitud,
    double? longitud,
    int limite = 5,
  }) async {
    final respuesta = await _api.enviar(
      'GET',
      '/ubicaciones/autocompletar',
      consulta: {
        'q': consulta.trim(),
        'limite': '$limite',
        if (ciudad != null && ciudad.trim().isNotEmpty) 'ciudad': ciudad.trim(),
        if (latitud != null && longitud != null) ...{
          'lat': latitud.toStringAsFixed(5),
          'lng': longitud.toStringAsFixed(5),
        },
      },
      silenciosa: true,
    );
    return _extraerLista(respuesta);
  }

  Future<List<LugarSugerido>> buscar({
    required String consulta,
    String? ciudad,
    double? latitud,
    double? longitud,
    int limite = 5,
  }) async {
    final respuesta = await _api.enviar(
      'GET',
      '/ubicaciones/buscar',
      consulta: {
        'q': consulta.trim(),
        'limite': '$limite',
        if (ciudad != null && ciudad.trim().isNotEmpty) 'ciudad': ciudad.trim(),
        if (latitud != null && longitud != null) ...{
          'lat': latitud.toStringAsFixed(5),
          'lng': longitud.toStringAsFixed(5),
        },
      },
      silenciosa: true,
    );
    return _extraerLista(respuesta);
  }

  Future<LugarSugerido?> inversa({
    required double latitud,
    required double longitud,
  }) async {
    final respuesta = await _api.enviar(
      'GET',
      '/ubicaciones/inversa',
      consulta: {
        'lat': latitud.toStringAsFixed(6),
        'lng': longitud.toStringAsFixed(6),
      },
      silenciosa: true,
    );
    final datos = respuesta['datos'];
    if (datos is Map<String, dynamic>) {
      return LugarSugerido.fromJson(datos);
    }
    return null;
  }

  List<LugarSugerido> _extraerLista(Map<String, dynamic> respuesta) {
    final raw = respuesta['datos'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => LugarSugerido.fromJson(Map<String, dynamic>.from(e)))
        .where((l) => l.nombre.isNotEmpty)
        .toList();
  }
}

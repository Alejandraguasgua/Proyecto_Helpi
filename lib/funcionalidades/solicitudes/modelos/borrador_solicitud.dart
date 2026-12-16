import 'dart:convert';

/// Modelo local del borrador de creación de solicitud.
///
/// Conserva exclusivamente los campos editables reales de `PantallaSolicitud`,
/// sin almacenar tokens, contraseñas, información financiera ni documentos.
class BorradorSolicitud {
  const BorradorSolicitud({
    this.version = versionActual,
    required this.uid,
    this.titulo = '',
    this.descripcion = '',
    this.categoria = '',
    this.categoriaModificada = false,
    this.fechaServicioIso,
    this.horario = '',
    this.montoTexto = '',
    this.montoCentavos,
    this.ciudad = '',
    this.sector = '',
    this.latitud,
    this.longitud,
    this.claveIdempotencia,
    required this.ultimaModificacion,
  });

  static const int versionActual = 1;

  final int version;
  final String uid;
  final String titulo;
  final String descripcion;
  final String categoria;
  final bool categoriaModificada;
  final String? fechaServicioIso;
  final String horario;
  final String montoTexto;
  final int? montoCentavos;
  final String ciudad;
  final String sector;
  final double? latitud;
  final double? longitud;
  final String? claveIdempotencia;
  final DateTime ultimaModificacion;

  /// Determina si el borrador contiene algún dato real ingresado por el usuario.
  bool get tieneContenido {
    return titulo.trim().isNotEmpty ||
        descripcion.trim().isNotEmpty ||
        horario.trim().isNotEmpty ||
        montoTexto.trim().isNotEmpty ||
        (fechaServicioIso != null && fechaServicioIso!.trim().isNotEmpty) ||
        ciudad.trim().isNotEmpty ||
        sector.trim().isNotEmpty ||
        (latitud != null && longitud != null) ||
        (categoriaModificada && categoria.trim().isNotEmpty);
  }

  /// Verifica que las coordenadas sean finitas y estén dentro de rangos geográficos válidos.
  bool get coordenadasValidas {
    final lat = latitud;
    final lng = longitud;
    if (lat == null || lng == null) return false;
    if (!lat.isFinite || !lng.isFinite) return false;
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return false;
    if (lat == 0 && lng == 0) return false;
    return true;
  }

  bool get tieneCoordenadasIncompletasOInvalidas {
    if (latitud == null && longitud == null) return false;
    return !coordenadasValidas;
  }

  DateTime? get fechaServicioLocal {
    final iso = fechaServicioIso?.trim();
    if (iso == null || iso.isEmpty) return null;
    return DateTime.tryParse(iso)?.toLocal();
  }

  /// Firma determinista del contenido editable (excluye `ultimaModificacion`)
  /// para evitar escrituras duplicadas cuando el usuario no cambió nada.
  String firmaContenido() {
    return jsonEncode({
      'uid': uid,
      'titulo': titulo,
      'descripcion': descripcion,
      'categoria': categoria,
      'categoriaModificada': categoriaModificada,
      'fechaServicio': fechaServicioIso,
      'horario': horario,
      'montoTexto': montoTexto,
      'montoCentavos': montoCentavos,
      'ciudad': ciudad,
      'sector': sector,
      'latitud': latitud,
      'longitud': longitud,
    });
  }

  BorradorSolicitud copiarCon({
    int? version,
    String? uid,
    String? titulo,
    String? descripcion,
    String? categoria,
    bool? categoriaModificada,
    String? fechaServicioIso,
    bool limpiarFecha = false,
    String? horario,
    String? montoTexto,
    int? montoCentavos,
    bool limpiarMontoCentavos = false,
    String? ciudad,
    String? sector,
    double? latitud,
    double? longitud,
    bool limpiarCoordenadas = false,
    String? claveIdempotencia,
    DateTime? ultimaModificacion,
  }) {
    return BorradorSolicitud(
      version: version ?? this.version,
      uid: uid ?? this.uid,
      titulo: titulo ?? this.titulo,
      descripcion: descripcion ?? this.descripcion,
      categoria: categoria ?? this.categoria,
      categoriaModificada: categoriaModificada ?? this.categoriaModificada,
      fechaServicioIso: limpiarFecha
          ? null
          : (fechaServicioIso ?? this.fechaServicioIso),
      horario: horario ?? this.horario,
      montoTexto: montoTexto ?? this.montoTexto,
      montoCentavos: limpiarMontoCentavos
          ? null
          : (montoCentavos ?? this.montoCentavos),
      ciudad: ciudad ?? this.ciudad,
      sector: sector ?? this.sector,
      latitud: limpiarCoordenadas ? null : (latitud ?? this.latitud),
      longitud: limpiarCoordenadas ? null : (longitud ?? this.longitud),
      claveIdempotencia: claveIdempotencia ?? this.claveIdempotencia,
      ultimaModificacion: ultimaModificacion ?? this.ultimaModificacion,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'version': version,
      'uid': uid,
      'titulo': titulo,
      'descripcion': descripcion,
      'categoria': categoria,
      'categoriaModificada': categoriaModificada,
      'fechaServicio': fechaServicioIso,
      'horario': horario,
      'montoTexto': montoTexto,
      'montoCentavos': montoCentavos,
      'ciudad': ciudad,
      'sector': sector,
      'ubicacion': (latitud != null || longitud != null)
          ? {'latitud': latitud, 'longitud': longitud}
          : null,
      'claveIdempotencia': claveIdempotencia,
      'ultimaModificacion': ultimaModificacion.toUtc().toIso8601String(),
    };
  }

  factory BorradorSolicitud.fromJson(Map<String, dynamic> json) {
    final versionRaw = json['version'];
    final version = versionRaw is int ? versionRaw : 0;
    if (version < 1 || version > versionActual) {
      throw const FormatException('Versión de borrador no compatible.');
    }

    final uid = (json['uid'] ?? '').toString().trim();
    if (uid.isEmpty) {
      throw const FormatException('El borrador no tiene un usuario asociado.');
    }

    double? lat;
    double? lng;
    final ubicacion = json['ubicacion'];
    if (ubicacion is Map) {
      final latRaw = ubicacion['latitud'];
      final lngRaw = ubicacion['longitud'];
      if (latRaw is num) lat = latRaw.toDouble();
      if (lngRaw is num) lng = lngRaw.toDouble();
    } else {
      if (json['latitud'] is num) lat = (json['latitud'] as num).toDouble();
      if (json['longitud'] is num) lng = (json['longitud'] as num).toDouble();
    }

    final centavosRaw = json['montoCentavos'];
    final montoCentavos = centavosRaw is num ? centavosRaw.toInt() : null;

    final fechaModRaw = (json['ultimaModificacion'] ?? '').toString();
    final ultimaModificacion =
        DateTime.tryParse(fechaModRaw)?.toLocal() ?? DateTime.now();

    final fechaServicioRaw = json['fechaServicio']?.toString().trim();

    return BorradorSolicitud(
      version: version,
      uid: uid,
      titulo: (json['titulo'] ?? '').toString(),
      descripcion: (json['descripcion'] ?? '').toString(),
      categoria: (json['categoria'] ?? '').toString(),
      categoriaModificada: json['categoriaModificada'] == true,
      fechaServicioIso: (fechaServicioRaw != null && fechaServicioRaw.isNotEmpty)
          ? fechaServicioRaw
          : null,
      horario: (json['horario'] ?? '').toString(),
      montoTexto: (json['montoTexto'] ?? '').toString(),
      montoCentavos: montoCentavos,
      ciudad: (json['ciudad'] ?? '').toString(),
      sector: (json['sector'] ?? '').toString(),
      latitud: lat,
      longitud: lng,
      claveIdempotencia: json['claveIdempotencia']?.toString(),
      ultimaModificacion: ultimaModificacion,
    );
  }
}

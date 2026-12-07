import '../../../nucleo/servicios/cliente_api.dart';

/// Mensajes a soporte y verificación del teléfono por SMS.
class RepositorioSoporte {
  final _api = ClienteApi();

  static const temas = <String, String>{
    'cuenta': 'Mi cuenta',
    'pagos': 'Pagos y saldo',
    'servicio': 'Un servicio',
    'seguridad': 'Seguridad',
    'otro': 'Otro tema',
  };

  Future<List<Map<String, dynamic>>> misMensajes() async {
    final respuesta = await _api.enviar('GET', '/soporte');
    return _lista(respuesta['datos']);
  }

  Future<void> enviarMensaje({
    required String tema,
    required String asunto,
    required String mensaje,
  }) async {
    await _api.enviar(
      'POST',
      '/soporte',
      datos: {'tema': tema, 'asunto': asunto, 'mensaje': mensaje},
    );
  }

  /// Envía el código por SMS. Devuelve el teléfono oculto (+593 •••• 4321).
  Future<Map<String, dynamic>> enviarCodigoTelefono() =>
      _api.enviar('POST', '/telefono/enviar-codigo');

  Future<void> verificarCodigoTelefono(String codigo) async {
    await _api.enviar('POST', '/telefono/verificar', datos: {'codigo': codigo});
  }

  static List<Map<String, dynamic>> _lista(Object? valor) {
    if (valor is! List) return const [];
    return valor
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }
}

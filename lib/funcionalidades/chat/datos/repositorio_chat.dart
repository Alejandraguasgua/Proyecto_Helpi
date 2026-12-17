import '../../../nucleo/servicios/cliente_api.dart';

/// Chat entre el solicitante y el prestador de un servicio.
///
/// El servidor guarda los mensajes; la pantalla pide los nuevos cada pocos
/// segundos con [obtener] usando `desde` (fecha del último mensaje recibido).
class RepositorioChat {
  final _api = ClienteApi();

  /// Conversaciones del usuario, la más reciente primero.
  Future<({List<Map<String, dynamic>> chats, int totalNoLeidos})> misChats({
    bool silenciosa = false,
  }) async {
    final respuesta = await _api.enviar('GET', '/chats', silenciosa: silenciosa);
    return (
      chats: _lista(respuesta['datos']),
      totalNoLeidos: (respuesta['totalNoLeidos'] as num?)?.toInt() ?? 0,
    );
  }

  /// Datos del chat. Con [desde] solo devuelve los mensajes posteriores.
  Future<Map<String, dynamic>> obtener(
    String solicitudId, {
    String? desde,
    bool silenciosa = false,
  }) async {
    final respuesta = await _api.enviar(
      'GET',
      '/solicitudes/${Uri.encodeComponent(solicitudId)}/chat',
      consulta: desde == null ? null : {'desde': desde},
      silenciosa: silenciosa,
    );
    final datos = respuesta['datos'];
    return datos is Map ? Map<String, dynamic>.from(datos) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> enviar(String solicitudId, String texto) async {
    final respuesta = await _api.enviar(
      'POST',
      '/solicitudes/${Uri.encodeComponent(solicitudId)}/chat',
      datos: {'texto': texto},
    );
    final datos = respuesta['datos'];
    return datos is Map ? Map<String, dynamic>.from(datos) : <String, dynamic>{};
  }

  Future<void> marcarLeido(String solicitudId) async {
    await _api.enviar(
      'POST',
      '/solicitudes/${Uri.encodeComponent(solicitudId)}/chat/leido',
      silenciosa: true,
    );
  }

  static List<Map<String, dynamic>> _lista(Object? valor) {
    if (valor is! List) return const [];
    return valor.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }
}

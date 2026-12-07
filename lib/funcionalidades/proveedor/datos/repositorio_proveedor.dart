import 'dart:convert';
import 'dart:typed_data';

import '../../../nucleo/servicios/cliente_api.dart';
import '../../../nucleo/servicios/catalogo_categorias.dart';

/// Solicitud para ser proveedor (prestador verificado).
///
/// Todos se registran como solicitantes. Para ofrecer servicios, el usuario
/// envía sus datos y las fotos de su cédula; un administrador las revisa y
/// aprueba o rechaza la solicitud.
class RepositorioProveedor {
  final _api = ClienteApi();

  /// Las configura el administrador; ver CatalogoCategorias.
  static List<String> get categorias => CatalogoCategorias.lista;

  /// Fotos que se pueden subir. Frente y reverso son obligatorias.
  static const cedulaFrente = 'cedula_frente';
  static const cedulaReverso = 'cedula_reverso';
  static const selfie = 'selfie';

  /// Estado actual: estadoProveedor, motivoRechazo, solicitud y documentos subidos.
  Future<Map<String, dynamic>> miSolicitud() {
    return _api.enviar('GET', '/proveedor/solicitud');
  }

  Future<void> subirDocumento(String tipo, Uint8List bytes) async {
    await _api.enviar(
      'POST',
      '/proveedor/documentos/$tipo',
      datos: {'imagenBase64': base64Encode(bytes)},
    );
  }

  Future<Map<String, dynamic>> enviarSolicitud({
    required String cedula,
    required List<String> categorias,
    required int experienciaAnios,
    required String descripcion,
    required String disponibilidad,
  }) {
    return _api.enviar(
      'POST',
      '/proveedor/solicitud',
      datos: {
        'cedula': cedula,
        'categorias': categorias,
        'experienciaAnios': experienciaAnios,
        'descripcion': descripcion,
        'disponibilidad': disponibilidad,
      },
    );
  }

  /// Cédula ecuatoriana: 10 dígitos, provincia válida y dígito verificador.
  static bool cedulaValida(String cedula) {
    if (!RegExp(r'^[0-9]{10}$').hasMatch(cedula)) return false;

    final provincia = int.parse(cedula.substring(0, 2));
    if (!((provincia >= 1 && provincia <= 24) || provincia == 30)) {
      return false;
    }
    if (int.parse(cedula[2]) >= 6) return false;

    const coeficientes = [2, 1, 2, 1, 2, 1, 2, 1, 2];
    var suma = 0;

    for (var i = 0; i < 9; i++) {
      var valor = int.parse(cedula[i]) * coeficientes[i];
      if (valor > 9) valor -= 9;
      suma += valor;
    }

    return (10 - (suma % 10)) % 10 == int.parse(cedula[9]);
  }
}

import '../../../nucleo/servicios/cliente_api.dart';

/// Saldo de los prestadores para cubrir las comisiones de Helpi.
///
/// - Al aceptar una solicitud se retiene el porcentaje de comisión vigente.
/// - Si el servicio se completa, lo retenido se cobra como comisión.
/// - Si se cancela, lo retenido vuelve al saldo disponible.
/// - Las recargas se realizan exclusivamente mediante Stripe (modo de prueba).
class RepositorioBilletera {
  RepositorioBilletera({ClienteApi? api}) : _api = api ?? ClienteApi();

  static const num porcentajePorDefecto = 13;

  final ClienteApi _api;

  Future<Map<String, dynamic>> obtener({bool silenciosa = false}) =>
      _api.enviar('GET', '/billetera', silenciosa: silenciosa);

  /// Prepara una sesión de Stripe Checkout y devuelve su enlace seguro.
  Future<String> crearRecarga(
    int montoCentavos, {
    String plataforma = 'web',
  }) async {
    final respuesta = await _api.enviar(
      'POST',
      '/billetera/recargas',
      datos: {
        'montoCentavos': montoCentavos,
        'plataforma': plataforma,
      },
    );
    return respuesta['url'].toString();
  }

  /// Devuelve el saldo al día y marca como vencidas las recargas sin completar.
  Future<Map<String, dynamic>> sincronizar() =>
      _api.enviar('POST', '/billetera/recargas/sincronizar');

  /// Formato monetario unificado de Helpi: `$5,00`, `$10,50`, `$1.250,00`.
  static String dolares(Object? centavos) {
    final valor = centavos is num ? centavos.toDouble() : 0.0;
    final negativo = valor < 0;
    final absCentavos = valor.abs().round();
    final entero = absCentavos ~/ 100;
    final decimales = (absCentavos % 100).toString().padLeft(2, '0');
    final enteroStr = entero.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < enteroStr.length; i++) {
      final posDesdeDerecha = enteroStr.length - i;
      if (i > 0 && posDesdeDerecha % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(enteroStr[i]);
    }
    return '${negativo ? '-' : ''}\$$buffer,$decimales';
  }

  /// Formatea el porcentaje de comisión (ej. `13 %` o `10,5 %`).
  static String formatearPorcentaje(num porcentaje) {
    final redondeado = (porcentaje * 10).round() / 10;
    if (redondeado == redondeado.truncateToDouble()) {
      return '${redondeado.toInt()} %';
    }
    return '${redondeado.toStringAsFixed(1).replaceAll('.', ',')} %';
  }

  /// Comisión en centavos que se retiene al aceptar (mismo criterio de redondeo
  /// que el backend: `Math.max(0, Math.round((monto * porcentaje) / 100))`).
  static int comision(
    Object? montoCentavos, {
    num porcentaje = porcentajePorDefecto,
  }) {
    final monto = montoCentavos is num ? montoCentavos.toDouble() : 0.0;
    if (monto <= 0 || porcentaje <= 0) return 0;
    final resultado = (monto * porcentaje / 100).round();
    return resultado < 0 ? 0 : resultado;
  }
}

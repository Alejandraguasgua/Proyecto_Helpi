import '../../../nucleo/servicios/cliente_api.dart';

/// Saldo de los prestadores para aceptar solicitudes.
///
/// - Al aceptar una solicitud se retiene un % (13%) del valor del servicio.
/// - Si el servicio se completa, lo retenido se cobra como comisión.
/// - Si se cancela, lo retenido vuelve al saldo disponible.
/// - El saldo se recarga con tarjeta (Payphone o el modo de pagos de prueba).
class RepositorioBilletera {
  final _api = ClienteApi();

  Future<Map<String, dynamic>> obtener({bool silenciosa = false}) =>
      _api.enviar('GET', '/billetera', silenciosa: silenciosa);

  /// Prepara el pago y devuelve la dirección del formulario de pago.
  Future<String> crearRecarga(int montoCentavos) async {
    final respuesta = await _api.enviar(
      'POST',
      '/billetera/recargas',
      datos: {'montoCentavos': montoCentavos},
    );
    return respuesta['url'].toString();
  }

  /// Devuelve el saldo al día (y marca como vencidos los pagos que no se hicieron).
  Future<Map<String, dynamic>> sincronizar() =>
      _api.enviar('POST', '/billetera/recargas/sincronizar');

  static String dolares(Object? centavos) {
    final valor = centavos is num ? centavos : 0;
    return 'USD ${(valor / 100).toStringAsFixed(2)}';
  }

  /// Comisión que se retiene al aceptar (13% del monto, redondeado).
  static int comision(Object? montoCentavos, {num porcentaje = 13}) {
    final monto = montoCentavos is num ? montoCentavos : 0;
    return (monto * porcentaje / 100).round();
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'repositorio_billetera.dart';

/// Estado compartido del saldo disponible y comisión vigente del prestador.
/// Permite actualizar de inmediato la cabecera, perfil y pantallas relacionadas
/// cuando ocurre una recarga, aceptación, cancelación, finalización o ajuste.
class EstadoSaldoHelpi extends ChangeNotifier {
  EstadoSaldoHelpi._();

  static final EstadoSaldoHelpi instancia = EstadoSaldoHelpi._();

  int? _saldoCentavos;
  num _comisionPorcentaje = RepositorioBilletera.porcentajePorDefecto;
  int _version = 0;
  int _solicitudesPendientes = 0;
  Future<void>? _consultaEnCurso;

  int? get saldoCentavos => _saldoCentavos;
  num get comisionPorcentaje => _comisionPorcentaje;
  int get solicitudesPendientes => _solicitudesPendientes;

  /// Actualiza el estado en memoria desde una respuesta ya obtenida de `/billetera`.
  void actualizarDesdeDatos(Map<String, dynamic> datos) {
    final saldo = (datos['disponibleCentavos'] as num?)?.toInt();
    final comision = (datos['comisionPorcentaje'] as num?);
    var cambio = false;

    if (saldo != null && saldo != _saldoCentavos) {
      _saldoCentavos = saldo;
      cambio = true;
    }
    if (comision != null && comision != _comisionPorcentaje) {
      _comisionPorcentaje = comision;
      cambio = true;
    }
    if (cambio) {
      notifyListeners();
    }
  }

  /// Señala que ocurrió una operación que puede haber cambiado el saldo.
  void notificarCambio() {
    _solicitudesPendientes += 1;
    notifyListeners();
  }

  /// Consulta `/billetera` evitando peticiones simultáneas duplicadas y
  /// descartando respuestas desactualizadas.
  Future<int?> sincronizar(
    RepositorioBilletera repositorio, {
    bool silenciosa = true,
  }) async {
    if (_consultaEnCurso != null) {
      await _consultaEnCurso;
      return _saldoCentavos;
    }

    final versionLocal = ++_version;
    final completer = Completer<void>();
    _consultaEnCurso = completer.future;

    try {
      final datos = await repositorio.obtener(silenciosa: silenciosa);
      if (versionLocal == _version) {
        actualizarDesdeDatos(datos);
      }
      return _saldoCentavos;
    } catch (_) {
      return _saldoCentavos;
    } finally {
      _consultaEnCurso = null;
      if (!completer.isCompleted) completer.complete();
    }
  }

  @visibleForTesting
  void reiniciarParaPruebas() {
    _saldoCentavos = null;
    _comisionPorcentaje = RepositorioBilletera.porcentajePorDefecto;
    _version = 0;
    _solicitudesPendientes = 0;
    _consultaEnCurso = null;
  }
}

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../nucleo/componentes/componentes_helpi.dart';
import '../../../nucleo/servicios/cliente_api.dart';
import '../../../nucleo/servicios/servicio_enlaces_pago.dart';
import '../../../nucleo/tema/colores_app.dart';
import '../datos/estado_saldo.dart';
import '../datos/repositorio_billetera.dart';

/// "Mi saldo": saldo disponible, lo retenido en servicios activos,
/// recargas con Stripe (modo de prueba) y el historial de movimientos.
class PantallaBilletera extends StatefulWidget {
  const PantallaBilletera({
    super.key,
    this.repositorio,
    this.retornoInicial,
  });

  final RepositorioBilletera? repositorio;
  final ResultadoRetornoPago? retornoInicial;

  /// Permite evitar abrir instancias duplicadas cuando llega un Deep Link
  /// y el usuario ya se encuentra en Mi saldo.
  static bool estaAbierta = false;

  @override
  State<PantallaBilletera> createState() => _EstadoPantallaBilletera();
}

class _EstadoPantallaBilletera extends State<PantallaBilletera>
    with WidgetsBindingObserver {
  static const _montos = [500, 1000, 2000, 5000]; // centavos

  late final RepositorioBilletera _repositorio;
  final _otroMonto = TextEditingController();

  Map<String, dynamic>? _datos;
  String? _ultimaRecargaAcreditadaId;
  StreamSubscription<ResultadoRetornoPago>? _subEnlaces;

  /// `'stripe'` cuando Stripe en modo de prueba está configurado, o `null`.
  String? get _modoPago => _datos?['modoPago'] as String?;
  bool get _recargasDisponibles =>
      _datos?['recargasDisponibles'] == true || _modoPago == 'stripe';

  String get _textoPago => _recargasDisponibles
      ? 'El pago se procesa en la página segura de Stripe (entorno de prueba, sin cobros reales). '
            'Al finalizar vuelves a Helpi y tu saldo se actualiza automáticamente.'
      : 'Las recargas no están disponibles en este momento.';
  Object? _error;
  bool _cargando = true;
  bool _actualizando = false;
  bool _pagando = false;
  bool _esperandoRetornoPago = false;
  int? _seleccion = 1000; // null = otro monto
  Timer? _sondeo;

  @override
  void initState() {
    super.initState();
    PantallaBilletera.estaAbierta = true;
    WidgetsBinding.instance.addObserver(this);
    _repositorio = widget.repositorio ?? RepositorioBilletera();

    _subEnlaces = ServicioEnlacesPago.eventos.listen((evento) {
      if (!mounted) return;
      _esperandoRetornoPago = false;
      unawaited(
        _cargar(
          sincronizar: true,
          mostrarMensaje: true,
          retorno: evento,
        ),
      );
    });

    final retornoInicial = widget.retornoInicial;
    _cargar(
      sincronizar: true,
      mostrarMensaje: retornoInicial != null,
      retorno: retornoInicial,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      final tienePendientes = ((_datos?['recargasPendientes'] as num?) ?? 0) > 0;
      if (_esperandoRetornoPago || tienePendientes) {
        _esperandoRetornoPago = false;
        unawaited(_cargar(sincronizar: true, mostrarMensaje: true));
      }
    }
  }

  @override
  void dispose() {
    PantallaBilletera.estaAbierta = false;
    WidgetsBinding.instance.removeObserver(this);
    _subEnlaces?.cancel();
    _sondeo?.cancel();
    _otroMonto.dispose();
    super.dispose();
  }

  Future<void> _cargar({
    bool sincronizar = false,
    bool mostrarMensaje = false,
    ResultadoRetornoPago? retorno,
  }) async {
    if (_actualizando) return;
    if (mounted) {
      setState(() => _actualizando = true);
    }

    try {
      final datos = sincronizar
          ? await _repositorio.sincronizar()
          : await _repositorio.obtener();
      if (!mounted) return;

      final recargaMap = datos['ultimaRecargaAcreditada'] is Map
          ? Map<String, dynamic>.from(datos['ultimaRecargaAcreditada'] as Map)
          : null;
      final nuevoIdRecarga = recargaMap?['id']?.toString().trim();

      final resumen = datos['resumenSincronizacion'] is Map
          ? Map<String, dynamic>.from(datos['resumenSincronizacion'] as Map)
          : null;
      final acreditadasAhora =
          (resumen?['acreditadasAhora'] as num?)?.toInt() ?? 0;
      final enProceso = (resumen?['enProceso'] as num?)?.toInt() ?? 0;
      final canceladas = (resumen?['canceladas'] as num?)?.toInt() ?? 0;
      final rechazadas = (resumen?['rechazadas'] as num?)?.toInt() ?? 0;
      final pendientes = (datos['recargasPendientes'] as num?)?.toInt() ?? 0;

      final teniaRegistroPrevio = _datos != null;
      final esNuevaRecargaReal =
          acreditadasAhora > 0 ||
          (teniaRegistroPrevio &&
              nuevoIdRecarga != null &&
              nuevoIdRecarga.isNotEmpty &&
              nuevoIdRecarga != _ultimaRecargaAcreditadaId) ||
          (retorno?.estado == 'exitosa' &&
              nuevoIdRecarga != null &&
              nuevoIdRecarga.isNotEmpty &&
              (retorno?.recargaId == null || retorno?.recargaId == nuevoIdRecarga));

      setState(() {
        _datos = datos;
        _error = null;
        if (nuevoIdRecarga != null && nuevoIdRecarga.isNotEmpty) {
          _ultimaRecargaAcreditadaId = nuevoIdRecarga;
        }
      });

      EstadoSaldoHelpi.instancia.actualizarDesdeDatos(datos);

      if (pendientes == 0) {
        _sondeo?.cancel();
      }

      if (mostrarMensaje) {
        String mensaje;
        if (esNuevaRecargaReal) {
          mensaje = 'Recarga acreditada correctamente.';
        } else if (pendientes > 0 || enProceso > 0) {
          mensaje = 'Tu pago todavía está en proceso.';
        } else if (canceladas > 0 ||
            rechazadas > 0 ||
            retorno?.estado == 'cancelada' ||
            retorno?.estado == 'rechazada') {
          mensaje = 'El pago fue cancelado.';
        } else {
          mensaje = 'Saldo actualizado.';
        }
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        aviso(context, mensaje);
      }
    } catch (error) {
      if (!mounted) return;
      if (_datos == null) {
        setState(() => _error = error);
      } else if (mostrarMensaje) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        aviso(
          context,
          'No se pudo actualizar el saldo. Inténtalo nuevamente.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _cargando = false;
          _actualizando = false;
        });
      }
    }
  }

  int? get _montoElegido {
    if (_seleccion != null) return _seleccion;
    final texto = _otroMonto.text.trim().replaceAll(',', '.');
    final dolares = double.tryParse(texto);
    if (dolares == null) return null;
    return (dolares * 100).round();
  }

  Future<void> _recargar() async {
    final monto = _montoElegido;
    final minimo = (_datos?['recargaMinimaCentavos'] as num?)?.toInt() ?? 100;
    final maximo = (_datos?['recargaMaximaCentavos'] as num?)?.toInt() ?? 50000;

    if (monto == null || monto < minimo || monto > maximo) {
      aviso(
        context,
        'Elige un monto entre ${RepositorioBilletera.dolares(minimo)} '
        'y ${RepositorioBilletera.dolares(maximo)}.',
      );
      return;
    }

    setState(() => _pagando = true);

    try {
      final plataforma = kIsWeb ? 'web' : 'android';
      final url = await _repositorio.crearRecarga(
        monto,
        plataforma: plataforma,
      );
      final uri = Uri.parse(url);

      var abierto = false;
      if (kIsWeb) {
        // En Flutter Web abre Stripe Checkout en la misma pestaña para evitar
        // pestañas duplicadas de Helpi al regresar.
        abierto = await launchUrl(
          uri,
          mode: LaunchMode.platformDefault,
          webOnlyWindowName: '_self',
        );
      } else {
        // En Android prioriza Custom Tabs para que al cerrar regrese a Helpi.
        abierto = await launchUrl(
          uri,
          mode: LaunchMode.inAppBrowserView,
        );
        if (!abierto) {
          abierto = await launchUrl(
            uri,
            mode: LaunchMode.externalApplication,
          );
        }
      }

      if (!mounted) return;

      if (!abierto) {
        aviso(context, 'No se pudo abrir la página de pago.');
        return;
      }

      _esperandoRetornoPago = true;
      aviso(
        context,
        'Completa el pago en Stripe. Al regresar a Helpi tu saldo se actualizará automáticamente.',
      );
      _iniciarSondeo();
      await _cargar();
    } catch (error) {
      if (!mounted) return;
      aviso(context, _textoError(error));
    } finally {
      if (mounted) setState(() => _pagando = false);
    }
  }

  /// Después de abrir Stripe Checkout, consulta cada 5 s (máx. 3 min) si se acreditó la recarga real.
  void _iniciarSondeo() {
    _sondeo?.cancel();
    var intentos = 0;

    _sondeo = Timer.periodic(const Duration(seconds: 5), (temporizador) async {
      intentos++;
      final idAntes = _ultimaRecargaAcreditadaId;
      await _cargar(sincronizar: true);
      if (mounted &&
          _ultimaRecargaAcreditadaId != null &&
          _ultimaRecargaAcreditadaId != idAntes) {
        aviso(context, 'Recarga acreditada correctamente.');
      }

      final pendientes = (_datos?['recargasPendientes'] as num?) ?? 0;
      if (pendientes == 0 || intentos >= 36 || !mounted) {
        temporizador.cancel();
      }
    });
  }

  String _textoError(Object error) {
    final texto = error is ErrorApiHelpi
        ? error.mensaje
        : error.toString().replaceFirst('Exception: ', '');
    return texto.trim().isEmpty ? 'No se pudo completar la acción.' : texto;
  }

  static String _fecha(Object? valor) {
    DateTime? fecha;
    if (valor is Timestamp) fecha = valor.toDate();
    if (valor != null && fecha == null) fecha = DateTime.tryParse('$valor');
    if (fecha == null) return '';

    final local = fecha.toLocal();
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dos(local.day)}/${dos(local.month)}/${local.year} '
        '${dos(local.hour)}:${dos(local.minute)}';
  }

  // ---------------------------------------------------------------------------
  // Vistas
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    Widget cuerpo;

    if (_cargando && _datos == null) {
      cuerpo = const Center(child: CircularProgressIndicator());
    } else if (_datos == null) {
      cuerpo = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error != null
                    ? _textoError(_error!)
                    : 'No pudimos cargar tu saldo.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () {
                  setState(() => _cargando = true);
                  _cargar(sincronizar: true);
                },
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    } else {
      cuerpo = RefreshIndicator(
        onRefresh: () => _cargar(sincronizar: true),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _tarjetaSaldo(),
            const SizedBox(height: 14),
            if (((_datos!['recargasPendientes'] as num?) ?? 0) > 0) ...[
              _avisoPendiente(),
              const SizedBox(height: 14),
            ],
            _tarjetaRecarga(),
            const SizedBox(height: 14),
            _tarjetaComoFunciona(),
            const SizedBox(height: 20),
            const Text(
              'Movimientos',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: ColoresApp.azulMarino,
              ),
            ),
            const SizedBox(height: 10),
            ..._movimientos(),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mi saldo'),
        actions: [
          IconButton(
            key: const Key('boton_actualizar_billetera'),
            tooltip: 'Actualizar',
            onPressed: _actualizando
                ? null
                : () => _cargar(sincronizar: true, mostrarMensaje: true),
            icon: _actualizando
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FondoHelpi(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: cuerpo,
            ),
          ),
        ),
      ),
    );
  }

  Widget _tarjetaSaldo() {
    final d = _datos!;

    return TarjetaHelpi(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Saldo disponible',
            style: TextStyle(color: ColoresApp.grisOscuro),
          ),
          const SizedBox(height: 4),
          Text(
            RepositorioBilletera.dolares(d['disponibleCentavos']),
            style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w800,
              color: ColoresApp.azulMarino,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.lock_clock_outlined,
                  size: 18, color: ColoresApp.verdeAzulado),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Retenido en servicios activos: '
                  '${RepositorioBilletera.dolares(d['retenidoCentavos'])}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Total recargado: ${RepositorioBilletera.dolares(d['totalRecargadoCentavos'])}'
            '  ·  Comisiones pagadas: ${RepositorioBilletera.dolares(d['totalComisionesCentavos'])}',
            style: const TextStyle(fontSize: 12, color: ColoresApp.grisOscuro),
          ),
        ],
      ),
    );
  }

  Widget _avisoPendiente() {
    return TarjetaHelpi(
      color: const Color(0xFFFFF7E6),
      child: Row(
        children: [
          const Icon(Icons.hourglass_top_rounded, color: Colors.orange),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Tienes un pago en proceso. Si ya pagaste, '
              'toca Actualizar para ver tu saldo.',
            ),
          ),
          TextButton(
            key: const Key('boton_actualizar_pendiente_billetera'),
            onPressed: _actualizando
                ? null
                : () => _cargar(sincronizar: true, mostrarMensaje: true),
            child: _actualizando
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Actualizar'),
          ),
        ],
      ),
    );
  }

  Widget _tarjetaRecarga() {
    final disponible = _recargasDisponibles;

    return TarjetaHelpi(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Recargar saldo',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: ColoresApp.azulMarino,
                  ),
                ),
              ),
              if (disponible)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE6F4F1),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'Modo prueba · Stripe',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: ColoresApp.turquesaPrincipal,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final monto in _montos)
                ChoiceChip(
                  label: Text(RepositorioBilletera.dolares(monto)),
                  selected: _seleccion == monto,
                  selectedColor: ColoresApp.verdeMenta,
                  onSelected: disponible
                      ? (_) => setState(() => _seleccion = monto)
                      : null,
                ),
              ChoiceChip(
                label: const Text('Otro monto'),
                selected: _seleccion == null,
                selectedColor: ColoresApp.verdeMenta,
                onSelected: disponible
                    ? (_) => setState(() => _seleccion = null)
                    : null,
              ),
            ],
          ),
          if (_seleccion == null && disponible) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _otroMonto,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: const InputDecoration(
                labelText: 'Monto en dólares',
                prefixText: '\$ ',
                hintText: 'Ej. 15',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            key: const Key('boton_recargar_billetera'),
            onPressed: (_pagando || !disponible) ? null : _recargar,
            icon: _pagando
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.credit_card),
            label: Text(
              !disponible
                  ? 'Recargas no disponibles'
                  : (_montoElegido == null
                        ? 'Pagar con tarjeta'
                        : 'Pagar ${RepositorioBilletera.dolares(_montoElegido)} con tarjeta'),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _textoPago,
            style: const TextStyle(fontSize: 12, color: ColoresApp.grisOscuro),
          ),
        ],
      ),
    );
  }

  Widget _tarjetaComoFunciona() {
    final porcentaje =
        (_datos?['comisionPorcentaje'] as num?) ??
        RepositorioBilletera.porcentajePorDefecto;
    final textoPorcentaje = RepositorioBilletera.formatearPorcentaje(porcentaje);

    return TarjetaHelpi(
      color: ColoresApp.verdeMenta,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '¿Cómo funciona?',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            '• Al aceptar una solicitud se retiene el $textoPorcentaje del valor '
            'del servicio de tu saldo.\n'
            '• Si el servicio se completa, lo retenido se descuenta como comisión.\n'
            '• Si el servicio se cancela, lo retenido vuelve a tu saldo disponible.\n'
            '• El pago del servicio se acuerda directamente entre solicitante y prestador.',
            style: const TextStyle(fontSize: 13, height: 1.4),
          ),
        ],
      ),
    );
  }

  List<Widget> _movimientos() {
    final lista = _datos?['movimientos'];

    if (lista is! List || lista.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Text(
            'Todavía no tienes movimientos.',
            textAlign: TextAlign.center,
          ),
        ),
      ];
    }

    return [
      for (final elemento in lista.whereType<Map>())
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _movimiento(Map<String, dynamic>.from(elemento)),
        ),
    ];
  }

  Widget _movimiento(Map<String, dynamic> m) {
    final tipo = '${m['tipo'] ?? ''}';
    final monto = (m['montoCentavos'] as num?) ?? 0;

    final (IconData icono, Color color, String signo, String titulo) =
        switch (tipo) {
      'recarga' => (Icons.add_card, Colors.green.shade700, '+', 'Recarga'),
      'retencion' => (
          Icons.lock_clock_outlined,
          Colors.orange.shade800,
          '−',
          'Retención',
        ),
      'retencion_liberada' => (
          Icons.lock_open,
          Colors.green.shade700,
          '+',
          'Devolución',
        ),
      'comision_cobrada' => (
          Icons.receipt_long_outlined,
          ColoresApp.coral,
          '',
          'Comisión cobrada',
        ),
      'ajuste_admin' => (
          Icons.admin_panel_settings_outlined,
          monto >= 0 ? Colors.green.shade700 : ColoresApp.coral,
          monto >= 0 ? '+' : '−',
          'Ajuste del administrador',
        ),
      _ => (Icons.swap_horiz, ColoresApp.grisOscuro, '', 'Movimiento'),
    };

    return InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: () => _verComprobante(m, titulo, '$signo${RepositorioBilletera.dolares(monto.abs())}', color),
      child: TarjetaHelpi(
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.12),
            child: Icon(icono, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  '${m['descripcion'] ?? ''}',
                  style: const TextStyle(fontSize: 12),
                ),
                const Text(
                  'Toca para ver el comprobante',
                  style: TextStyle(fontSize: 10, color: ColoresApp.verdeAzulado),
                ),
                Text(
                  _fecha(m['creada']),
                  style: const TextStyle(
                    fontSize: 11,
                    color: ColoresApp.grisOscuro,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$signo${RepositorioBilletera.dolares(monto.abs())}',
            style: TextStyle(fontWeight: FontWeight.w800, color: color),
          ),
        ],
      ),
      ),
    );
  }

  /// Comprobante de un movimiento: todos sus datos y opción de copiarlo.
  void _verComprobante(
    Map<String, dynamic> m,
    String titulo,
    String montoTexto,
    Color color,
  ) {
    final filas = <(String, String)>[
      ('Tipo', titulo),
      ('Monto', montoTexto),
      ('Fecha', _fecha(m['creada'])),
      ('Detalle', '${m['descripcion'] ?? ''}'),
      if ((m['servicioTitulo'] ?? '').toString().isNotEmpty)
        ('Servicio', '${m['servicioTitulo']}'),
      if ((m['medioPago'] ?? '').toString().isNotEmpty)
        ('Medio de pago', '${m['medioPago']}'),
      if ((m['autorizacion'] ?? '').toString().isNotEmpty)
        ('Autorización', '${m['autorizacion']}'),
      ('Saldo disponible después',
          RepositorioBilletera.dolares(m['disponibleDespuesCentavos'])),
      ('Retenido después',
          RepositorioBilletera.dolares(m['retenidoDespuesCentavos'])),
      ('N.º de comprobante', '${m['referencia'] ?? m['id'] ?? ''}'),
    ];

    final textoCopiable = [
      'Comprobante Helpi',
      for (final (etiqueta, valor) in filas) '$etiqueta: $valor',
    ].join('\n');

    showDialog<void>(
      context: context,
      builder: (dialogo) => AlertDialog(
        icon: Icon(Icons.receipt_long_outlined, color: color, size: 40),
        title: const Text('Comprobante'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  montoTexto,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                const SizedBox(height: 12),
                for (final (etiqueta, valor) in filas)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 150,
                          child: Text(
                            etiqueta,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: ColoresApp.grisOscuro,
                            ),
                          ),
                        ),
                        Expanded(child: SelectableText(valor)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: textoCopiable));
              aviso(context, 'Comprobante copiado.');
            },
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('Copiar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogo),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }
}

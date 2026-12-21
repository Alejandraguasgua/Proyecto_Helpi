import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aplicacion_helpi/funcionalidades/billetera/datos/estado_saldo.dart';
import 'package:aplicacion_helpi/funcionalidades/billetera/datos/repositorio_billetera.dart';
import 'package:aplicacion_helpi/funcionalidades/billetera/presentacion/pantalla_billetera.dart';
import 'package:aplicacion_helpi/funcionalidades/inicio/presentacion/vista_prestador.dart';
import 'package:aplicacion_helpi/funcionalidades/solicitudes/datos/repositorio_solicitudes.dart';
import 'package:aplicacion_helpi/nucleo/servicios/cliente_api.dart';
import 'package:aplicacion_helpi/nucleo/servicios/servicio_enlaces_pago.dart';
import 'package:aplicacion_helpi/nucleo/tema/tema_app.dart';

final Uint8List _teselaVacia = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

class _TileProviderFalso extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    return MemoryImage(_teselaVacia);
  }
}

class _RepositorioBilleteraFalso extends RepositorioBilletera {
  _RepositorioBilleteraFalso({required this.estado});

  Map<String, dynamic> estado;
  bool fallarAlSincronizar = false;
  int consultas = 0;
  int sincronizaciones = 0;

  @override
  Future<Map<String, dynamic>> obtener({bool silenciosa = false}) async {
    consultas += 1;
    return Map<String, dynamic>.from(estado);
  }

  @override
  Future<Map<String, dynamic>> sincronizar() async {
    sincronizaciones += 1;
    if (fallarAlSincronizar) {
      throw const ErrorApiHelpi(mensaje: 'Sin conexión');
    }
    return Map<String, dynamic>.from(estado);
  }
}

class _RepositorioSolicitudesComisionFalso extends RepositorioSolicitudes {
  _RepositorioSolicitudesComisionFalso({
    required this.solicitudes,
    this.fallarPrimeraConCambioComision = false,
  });

  final List<Map<String, dynamic>> solicitudes;
  bool fallarPrimeraConCambioComision;
  final List<Map<String, dynamic>?> datosAceptacion = [];

  @override
  Future<PaginaSolicitudes> listar(Map<String, String> filtros) async {
    return PaginaSolicitudes(solicitudes, null);
  }

  @override
  Future<void> accion(
    String id,
    String nombre, {
    Map<String, dynamic>? datos,
  }) async {
    datosAceptacion.add(datos);
    if (nombre == 'aceptar' && fallarPrimeraConCambioComision) {
      fallarPrimeraConCambioComision = false;
      throw const ErrorApiHelpi(
        mensaje:
            'La comisión vigente cambió a 10%. Revisa el nuevo cálculo y confirma nuevamente.',
        codigoEstado: 409,
        codigoError: 'COMISION_ACTUALIZADA',
      );
    }
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    EstadoSaldoHelpi.instancia.reiniciarParaPruebas();
  });

  test('RepositorioBilletera formatea moneda de manera uniforme y calcula comisiones dinámicas', () {
    expect(RepositorioBilletera.dolares(0), r'$0,00');
    expect(RepositorioBilletera.dolares(500), r'$5,00');
    expect(RepositorioBilletera.dolares(1050), r'$10,50');
    expect(RepositorioBilletera.dolares(12500), r'$125,00');
    expect(RepositorioBilletera.dolares(125000), r'$1.250,00');
    expect(RepositorioBilletera.dolares(-1550), r'-$15,50');

    expect(RepositorioBilletera.comision(1000, porcentaje: 13), 130);
    expect(RepositorioBilletera.comision(1000, porcentaje: 10), 100);
    expect(RepositorioBilletera.comision(1333, porcentaje: 7.5), 100);
    expect(RepositorioBilletera.comision(2500, porcentaje: 0), 0);

    expect(RepositorioBilletera.formatearPorcentaje(13), '13 %');
    expect(RepositorioBilletera.formatearPorcentaje(7.5), '7,5 %');
  });

  test('EstadoSaldoHelpi actualiza el saldo inmediatamente y notifica oyentes', () async {
    final repo = _RepositorioBilleteraFalso(
      estado: {
        'disponibleCentavos': 850,
        'retenidoCentavos': 150,
        'comisionPorcentaje': 10,
      },
    );

    int notificaciones = 0;
    void oyente() => notificaciones += 1;
    EstadoSaldoHelpi.instancia.addListener(oyente);
    addTearDown(() => EstadoSaldoHelpi.instancia.removeListener(oyente));

    await EstadoSaldoHelpi.instancia.sincronizar(repo);
    expect(EstadoSaldoHelpi.instancia.saldoCentavos, 850);
    expect(EstadoSaldoHelpi.instancia.comisionPorcentaje, 10);
    expect(notificaciones, 1);

    repo.estado = {
      'disponibleCentavos': 1850,
      'retenidoCentavos': 0,
      'comisionPorcentaje': 10,
    };
    EstadoSaldoHelpi.instancia.notificarCambio();
    await EstadoSaldoHelpi.instancia.sincronizar(repo);
    expect(EstadoSaldoHelpi.instancia.saldoCentavos, 1850);
    expect(notificaciones, greaterThanOrEqualTo(2));
  });

  testWidgets('PantallaBilletera deshabilita recargas con mensaje limpio cuando Stripe no está configurado', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = _RepositorioBilleteraFalso(
      estado: {
        'disponibleCentavos': 500,
        'retenidoCentavos': 0,
        'totalRecargadoCentavos': 500,
        'totalComisionesCentavos': 0,
        'comisionPorcentaje': 10,
        'recargasPendientes': 0,
        'modoPago': null,
        'recargasDisponibles': false,
        'esModoPrueba': false,
        'ultimaRecargaAcreditada': null,
        'movimientos': [
          {
            'id': 'mov_old',
            'tipo': 'recarga',
            'montoCentavos': 500,
            'descripcion': 'Recarga con Payphone (Visa 1234)',
            'creada': '2026-10-01T10:00:00.000Z',
          },
        ],
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: TemaApp.claro,
        home: PantallaBilletera(repositorio: repo),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Las recargas no están disponibles en este momento.'),
      findsOneWidget,
    );
    // Conserva visualización de movimientos históricos sin errores.
    expect(find.text('Recarga con Payphone (Visa 1234)'), findsOneWidget);
    // No muestra mensajes técnicos ni tarjetas del simulador antiguo.
    expect(find.textContaining('STRIPE_SECRET_KEY'), findsNothing);
    expect(find.textContaining('PayPhone'), findsNothing);
    expect(find.textContaining('4242'), findsNothing);

    final boton = tester.widget<ButtonStyleButton>(
      find.byKey(const Key('boton_recargar_billetera')),
    );
    expect(boton.onPressed, isNull);
  });

  testWidgets('PantallaBilletera con Stripe configurado solo muestra ¡Recarga acreditada! ante recarga real', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = _RepositorioBilleteraFalso(
      estado: {
        'disponibleCentavos': 500,
        'retenidoCentavos': 0,
        'totalRecargadoCentavos': 500,
        'totalComisionesCentavos': 0,
        'comisionPorcentaje': 13,
        'recargasPendientes': 0,
        'modoPago': 'stripe',
        'recargasDisponibles': true,
        'esModoPrueba': true,
        'ultimaRecargaAcreditada': {
          'id': 'HLP_OLD',
          'montoCentavos': 500,
        },
        'movimientos': const [],
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: TemaApp.claro,
        home: PantallaBilletera(repositorio: repo),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Modo prueba · Stripe'), findsOneWidget);
    expect(find.textContaining('4242'), findsNothing);
    final boton = tester.widget<ButtonStyleButton>(
      find.byKey(const Key('boton_recargar_billetera')),
    );
    expect(boton.onPressed, isNotNull);

    // 1) Si el saldo sube por liberación de comisión o ajuste (mismo ID de recarga),
    // NO debe mostrar "Recarga acreditada correctamente.", sino "Saldo actualizado.".
    repo.estado = {
      ...repo.estado,
      'disponibleCentavos': 1200,
    };
    await tester.tap(find.byTooltip('Actualizar'));
    await tester.pumpAndSettle();
    expect(find.text('Recarga acreditada correctamente.'), findsNothing);
    expect(find.text('Saldo actualizado.'), findsOneWidget);
    expect(find.text(r'$12,00'), findsOneWidget);

    // 2) Si llega una recarga acreditada con ID nuevo, SÍ muestra "Recarga acreditada correctamente.".
    repo.estado = {
      ...repo.estado,
      'disponibleCentavos': 2200,
      'ultimaRecargaAcreditada': {
        'id': 'HLP_NEW',
        'montoCentavos': 1000,
      },
      'resumenSincronizacion': {'acreditadasAhora': 1},
    };
    await tester.tap(find.byTooltip('Actualizar'));
    await tester.pumpAndSettle();
    expect(find.text('Recarga acreditada correctamente.'), findsOneWidget);
  });

  testWidgets('PantallaBilletera: Actualizar muestra mensajes exactos, elimina aviso pendiente y maneja errores', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = _RepositorioBilleteraFalso(
      estado: {
        'disponibleCentavos': 500,
        'retenidoCentavos': 0,
        'totalRecargadoCentavos': 500,
        'totalComisionesCentavos': 0,
        'comisionPorcentaje': 13,
        'recargasPendientes': 1,
        'modoPago': 'stripe',
        'recargasDisponibles': true,
        'esModoPrueba': true,
        'ultimaRecargaAcreditada': null,
        'movimientos': const [],
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: TemaApp.claro,
        home: PantallaBilletera(repositorio: repo),
      ),
    );
    await tester.pumpAndSettle();

    // Aviso amarillo visible mientras existe recarga pendiente.
    expect(find.textContaining('Tienes un pago en proceso'), findsOneWidget);

    // 1) Tocar Actualizar del aviso amarillo cuando sigue pendiente -> "Tu pago todavía está en proceso."
    await tester.tap(find.byKey(const Key('boton_actualizar_pendiente_billetera')));
    await tester.pumpAndSettle();
    expect(find.text('Tu pago todavía está en proceso.'), findsOneWidget);

    // 2) El pago fue cancelado -> desaparece el aviso amarillo y muestra "El pago fue cancelado."
    repo.estado = {
      ...repo.estado,
      'recargasPendientes': 0,
      'resumenSincronizacion': {'canceladas': 1},
    };
    await tester.tap(find.byKey(const Key('boton_actualizar_billetera')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tienes un pago en proceso'), findsNothing);
    expect(find.text('El pago fue cancelado.'), findsOneWidget);

    // 3) Error al actualizar -> "No se pudo actualizar el saldo. Inténtalo nuevamente."
    repo.fallarAlSincronizar = true;
    await tester.tap(find.byKey(const Key('boton_actualizar_billetera')));
    await tester.pumpAndSettle();
    expect(
      find.text('No se pudo actualizar el saldo. Inténtalo nuevamente.'),
      findsOneWidget,
    );
  });

  test('ServicioEnlacesPago parsea Deep Links de Android y parámetros de retorno Web', () {
    final androidOk = ServicioEnlacesPago.parsearUri(
      Uri.parse('helpi://billetera/resultado?estado=exitosa&recargaId=HLP123'),
    );
    expect(androidOk, isNotNull);
    expect(androidOk!.estado, 'exitosa');
    expect(androidOk.recargaId, 'HLP123');

    final webCancel = ServicioEnlacesPago.parsearUri(
      Uri.parse('http://localhost:5000/?recarga=cancelada&recargaId=HLP456'),
    );
    expect(webCancel, isNotNull);
    expect(webCancel!.estado, 'cancelada');
    expect(webCancel.recargaId, 'HLP456');

    final ajeno = ServicioEnlacesPago.parsearUri(
      Uri.parse('https://example.com/otra-ruta'),
    );
    expect(ajeno, isNull);
  });

  testWidgets('VistaPrestador muestra desglose dinámico (15% -> 10%) y reconfirma si la comisión cambia al aceptar', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repoBilletera = _RepositorioBilleteraFalso(
      estado: {
        'disponibleCentavos': 1000,
        'retenidoCentavos': 0,
        'comisionPorcentaje': 15,
      },
    );
    final repoSolicitudes = _RepositorioSolicitudesComisionFalso(
      fallarPrimeraConCambioComision: true,
      solicitudes: [
        {
          'id': 'sol_com_1',
          'titulo': 'Instalar lámpara',
          'descripcion': 'Colocar lámpara de techo en sala principal.',
          'categoria': 'Hogar',
          'ciudad': 'Riobamba',
          'sector': 'ESPOCH',
          'horario': '10:00',
          'fechaServicio': '2026-12-20T15:00:00.000Z',
          'montoCentavos': 2000,
          'solicitanteUid': 'cliente_1',
          'distanciaKm': 1.2,
          'ubicacion': {'latitud': -1.6636, 'longitud': -78.6546},
        },
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: TemaApp.claro,
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: VistaPrestador(
              nombre: 'Pedro',
              uid: 'pres_1',
              latitud: -1.6636,
              longitud: -78.6546,
              disponibleParaTrabajar: true,
              repositorioSolicitudes: repoSolicitudes,
              repositorioBilletera: repoBilletera,
              tileProviderMapa: _TileProviderFalso(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Abrir aceptación: primero muestra el 15 % vigente ($3,00 de $20,00).
    await tester.ensureVisible(find.text('Aceptar servicio').first);
    await tester.tap(find.text('Aceptar servicio').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining(r'Valor del servicio: $20,00'), findsOneWidget);
    expect(find.textContaining(r'Comisión Helpi (15 %): $3,00'), findsOneWidget);
    expect(find.textContaining(r'Ganancia neta estimada: $17,00'), findsOneWidget);
    expect(find.textContaining(r'Saldo disponible: $10,00'), findsOneWidget);
    expect(find.textContaining(r'Saldo después de aceptar: $7,00'), findsOneWidget);

    // Simular que el admin bajó la comisión a 10 % antes de confirmar.
    repoBilletera.estado = {
      'disponibleCentavos': 1000,
      'retenidoCentavos': 0,
      'comisionPorcentaje': 10,
    };

    await tester.tap(find.text('Aceptar servicio').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Se envió 15 %, backend devolvió 409 COMISION_ACTUALIZADA y se reabrió el diálogo con 10 %.
    expect(repoSolicitudes.datosAceptacion.length, 1);
    expect(repoSolicitudes.datosAceptacion.first?['comisionPorcentajeEsperado'], 15);
    expect(find.textContaining(r'Comisión Helpi (10 %): $2,00'), findsOneWidget);
    expect(find.textContaining(r'Ganancia neta estimada: $18,00'), findsOneWidget);
    expect(find.textContaining(r'Saldo después de aceptar: $8,00'), findsOneWidget);

    // Confirmar nuevamente con la comisión actualizada (10 %).
    await tester.tap(find.text('Aceptar servicio').last);
    await tester.pumpAndSettle();

    expect(repoSolicitudes.datosAceptacion.length, 2);
    expect(repoSolicitudes.datosAceptacion.last?['comisionPorcentajeEsperado'], 10);
  });
}

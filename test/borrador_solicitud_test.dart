import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aplicacion_helpi/funcionalidades/solicitudes/datos/repositorio_borrador_solicitud.dart';
import 'package:aplicacion_helpi/funcionalidades/solicitudes/datos/repositorio_solicitudes.dart';
import 'package:aplicacion_helpi/funcionalidades/solicitudes/modelos/borrador_solicitud.dart';
import 'package:aplicacion_helpi/funcionalidades/solicitudes/presentacion/pantalla_solicitud.dart';
import 'package:aplicacion_helpi/nucleo/servicios/cliente_api.dart';
import 'package:aplicacion_helpi/nucleo/tema/tema_app.dart';

class _AlmacenMemoriaBorrador implements AlmacenLocalBorrador {
  final Map<String, String> datos = {};
  bool fallarEscritura = false;
  int conteoEscrituras = 0;
  Completer<void>? pausaEscritura;

  @override
  Future<String?> leer(String clave) async => datos[clave];

  @override
  Future<void> escribir(String clave, String valor) async {
    if (pausaEscritura != null) {
      await pausaEscritura!.future;
    }
    if (fallarEscritura) {
      throw Exception('Error simulado de disco lleno');
    }
    conteoEscrituras++;
    datos[clave] = valor;
  }

  @override
  Future<void> eliminar(String clave) async {
    datos.remove(clave);
  }
}

class _RepositorioSolicitudesFalso extends RepositorioSolicitudes {
  Object? errorAlGuardar;
  Completer<Map<String, dynamic>>? pausaGuardar;
  final List<Map<String, dynamic>> guardadas = [];
  final List<Map<String, dynamic>> duplicadas = [];

  @override
  Future<Map<String, dynamic>> guardar(
    Map<String, dynamic> datos, {
    String? id,
  }) async {
    guardadas.add({'id': id, 'datos': Map<String, dynamic>.from(datos)});
    if (pausaGuardar != null) {
      return pausaGuardar!.future;
    }
    if (errorAlGuardar != null) {
      throw errorAlGuardar!;
    }
    return {'id': id ?? 'sol_nueva_1', ...datos};
  }

  @override
  Future<Map<String, dynamic>> duplicar(
    String idOrigen,
    Map<String, dynamic> datos,
  ) async {
    duplicadas.add({'idOrigen': idOrigen, 'datos': Map<String, dynamic>.from(datos)});
    if (errorAlGuardar != null) {
      throw errorAlGuardar!;
    }
    return {'id': 'sol_dup_1', ...datos};
  }
}

void main() {
  final fechaBase = DateTime(2026, 12, 12, 14, 0);
  final fechaFutura = DateTime(2026, 12, 20, 10, 30);
  final fechaVencida = DateTime(2026, 11, 1, 9, 0);

  group('RepositorioBorradorSolicitud y modelo (escenarios 1, 2, 5, 12, 17, 20, 26)', () {
    test('Crea, actualiza, aisla por UID, previene vacíos y detecta datos dañados', () async {
      final almacen = _AlmacenMemoriaBorrador();
      final repo = RepositorioBorradorSolicitud(almacen: almacen);

      // 20. Prevención de borradores vacíos
      final vacio = BorradorSolicitud(
        uid: 'uid_a',
        categoria: 'Soporte técnico',
        ultimaModificacion: fechaBase,
      );
      await repo.guardarBorrador(vacio);
      expect(await repo.existeBorrador('uid_a'), isFalse);
      expect(almacen.conteoEscrituras, 0);

      // 1 y 2. Creación y guardado de formulario incompleto (monto parcial)
      final incompletoA = BorradorSolicitud(
        uid: 'uid_a',
        titulo: 'Mantenimiento',
        montoTexto: '25.',
        ultimaModificacion: fechaBase,
      );
      await repo.guardarBorrador(incompletoA);
      expect(await repo.existeBorrador('uid_a'), isTrue);

      // 5. Actualización de borrador existente
      final actualizadoA = incompletoA.copiarCon(
        descripcion: 'Limpieza completa de ventilador y pasta térmica.',
        montoTexto: '25.50',
        montoCentavos: 2550,
        ultimaModificacion: fechaBase.add(const Duration(minutes: 5)),
      );
      await repo.actualizarBorrador(actualizadoA);
      final recuperadoA = await repo.obtenerBorrador('uid_a');
      expect(recuperadoA?.titulo, 'Mantenimiento');
      expect(recuperadoA?.montoTexto, '25.50');
      expect(recuperadoA?.montoCentavos, 2550);

      // 12. Independencia entre usuarios
      expect(await repo.existeBorrador('uid_b'), isFalse);
      await repo.guardarBorrador(
        BorradorSolicitud(
          uid: 'uid_b',
          titulo: 'Paseo de perro',
          ultimaModificacion: fechaBase,
        ),
      );
      expect((await repo.obtenerBorrador('uid_a'))?.titulo, 'Mantenimiento');
      expect((await repo.obtenerBorrador('uid_b'))?.titulo, 'Paseo de perro');

      // Eliminar borrador A no afecta al de B
      await repo.eliminarBorrador('uid_a');
      expect(await repo.existeBorrador('uid_a'), isFalse);
      expect(await repo.existeBorrador('uid_b'), isTrue);

      // 17. Datos locales dañados
      almacen.datos[RepositorioBorradorSolicitud.claveUsuario('uid_danado')] =
          '{json_corrupto_sin_cierre';
      final lecturaDanada = await repo.leerBorradorConEstado('uid_danado');
      expect(lecturaDanada.estado, EstadoLecturaBorrador.danado);
      expect(await repo.obtenerBorrador('uid_danado'), isNull);

      // 26. Error de escritura en almacenamiento local
      almacen.fallarEscritura = true;
      await expectLater(
        repo.guardarBorrador(actualizadoA),
        throwsException,
      );
    });
  });

  group('PantallaSolicitud - Guardado automático, ciclo de vida y errores (escenarios 4, 6, 7, 13, 21, 23, 26)', () {
    testWidgets(
      'Debounce 700ms, cambio de cuenta durante escritura, minimizar app, error de disco y recreación con recuperación completa',
      (tester) async {
        final almacen = _AlmacenMemoriaBorrador();
        final repoBorrador = RepositorioBorradorSolicitud(almacen: almacen);
        final repoSol = _RepositorioSolicitudesFalso();
        var uidActivo = 'uid_1';

        Widget construirApp({Key? key}) {
          return MaterialApp(
            theme: TemaApp.claro,
            home: PantallaSolicitud(
              key: key,
              repositorio: repoSol,
              repositorioBorrador: repoBorrador,
              obtenerUidActual: () => uidActivo,
              debounceGuardado: const Duration(milliseconds: 700),
              reloj: () => fechaBase,
              selectorUbicacionPrueba: () async => {
                'ciudad': 'Riobamba',
                'sector': 'ESPOCH',
                'latitud': '-1.654',
                'longitud': '-78.678',
              },
            ),
          );
        }

        await tester.pumpWidget(construirApp(key: const ValueKey('form_1')));
        await tester.pumpAndSettle();

        // 20. Abrir formulario sin cambios no crea borrador
        expect(almacen.conteoEscrituras, 0);
        expect(find.byKey(const Key('texto_indicador_borrador')), findsNothing);

        // 4. Escribir activa debounce: antes de 700ms no escribe; al cumplir 700ms guarda
        await tester.enterText(
          find.byKey(const Key('campo_titulo_solicitud')),
          'Mantenimiento de computadora',
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(almacen.conteoEscrituras, 0);

        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();
        expect(almacen.conteoEscrituras, 1);
        expect(find.text('Borrador guardado'), findsOneWidget);

        // Selección de ubicación guarda inmediatamente
        await tester.ensureVisible(
          find.byKey(const Key('boton_ubicacion_solicitud')),
        );
        await tester.tap(find.byKey(const Key('boton_ubicacion_solicitud')));
        await tester.pumpAndSettle();
        expect(almacen.conteoEscrituras, 2);

        // 23. Minimizar la aplicación guarda inmediatamente cambios pendientes antes del debounce
        await tester.ensureVisible(
          find.byKey(const Key('campo_descripcion_solicitud')),
        );
        await tester.enterText(
          find.byKey(const Key('campo_descripcion_solicitud')),
          'Limpieza interna de ventilador y cambio de pasta térmica.',
        );
        await tester.ensureVisible(
          find.byKey(const Key('campo_horario_solicitud')),
        );
        await tester.enterText(
          find.byKey(const Key('campo_horario_solicitud')),
          'Tarde 14:00',
        );
        await tester.ensureVisible(
          find.byKey(const Key('campo_monto_solicitud')),
        );
        await tester.enterText(
          find.byKey(const Key('campo_monto_solicitud')),
          '25.50',
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();

        final guardadoPausa = await repoBorrador.obtenerBorrador('uid_1');
        expect(guardadoPausa, isNotNull);
        expect(guardadoPausa!.titulo, 'Mantenimiento de computadora');
        expect(guardadoPausa.montoTexto, '25.50');
        expect(guardadoPausa.ciudad, 'Riobamba');
        expect(guardadoPausa.sector, 'ESPOCH');

        // 26. Error de escritura en almacenamiento local muestra indicador controlado
        almacen.fallarEscritura = true;
        await tester.ensureVisible(
          find.byKey(const Key('campo_horario_solicitud')),
        );
        await tester.enterText(
          find.byKey(const Key('campo_horario_solicitud')),
          'Tarde 15:00',
        );
        await tester.pump(const Duration(milliseconds: 750));
        await tester.pumpAndSettle();
        expect(find.text('No se pudo guardar el borrador.'), findsOneWidget);
        almacen.fallarEscritura = false;

        // 13. Cambio de cuenta durante escritura pendiente no escribe en la cuenta anterior ni en la nueva
        final escriturasAntesCambio = almacen.conteoEscrituras;
        await tester.enterText(
          find.byKey(const Key('campo_horario_solicitud')),
          'Tarde 16:00',
        );
        uidActivo = 'uid_2';
        await tester.pump(const Duration(milliseconds: 750));
        await tester.pumpAndSettle();
        expect(almacen.conteoEscrituras, escriturasAntesCambio);
        expect(await repoBorrador.existeBorrador('uid_2'), isFalse);

        // 3 y 6. Recrear el formulario con uid_1 recupera todos los campos
        uidActivo = 'uid_1';
        await tester.pumpWidget(construirApp(key: const ValueKey('form_2')));
        await tester.pumpAndSettle();

        expect(find.text('Tienes una solicitud sin terminar'), findsOneWidget);
        expect(find.text('Mantenimiento de computadora'), findsOneWidget);
        await tester.tap(find.byKey(const Key('boton_continuar_borrador')));
        await tester.pumpAndSettle();

        expect(find.text('Mantenimiento de computadora'), findsOneWidget);
        expect(find.text('Riobamba · ESPOCH'), findsOneWidget);
        expect(find.text('25.50'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('PantallaSolicitud - Publicación sin conexión, duplicados y descarte (escenarios 8, 9, 10, 11, 21, 22, 24, 27)', () {
    testWidgets(
      'Conserva borrador ante fallo sin conexión, evita publicaciones duplicadas y elimina borrador tras publicar',
      (tester) async {
        final almacen = _AlmacenMemoriaBorrador();
        final repoBorrador = RepositorioBorradorSolicitud(almacen: almacen);
        final repoSol = _RepositorioSolicitudesFalso();

        // Precargamos un borrador completo listo para publicar (simulando retorno sin conexión)
        await repoBorrador.guardarBorrador(
          BorradorSolicitud(
            uid: 'uid_pub',
            titulo: 'Reparación de impresora',
            descripcion: 'Atasco constante de papel en bandeja principal.',
            categoria: 'Soporte técnico',
            categoriaModificada: true,
            fechaServicioIso: fechaFutura.toUtc().toIso8601String(),
            horario: 'Mañana 10:00',
            montoTexto: '30',
            montoCentavos: 3000,
            ciudad: 'Riobamba',
            sector: 'Centro',
            latitud: -1.67,
            longitud: -78.65,
            claveIdempotencia: 'op_fija_123',
            ultimaModificacion: fechaBase,
          ),
        );

        // 27. Backend desconectado no impide recuperar el borrador
        repoSol.errorAlGuardar = const ErrorApiHelpi(
          mensaje: 'No tienes conexión a Internet.',
          esErrorConexion: true,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: TemaApp.claro,
            home: PantallaSolicitud(
              repositorio: repoSol,
              repositorioBorrador: repoBorrador,
              obtenerUidActual: () => 'uid_pub',
              reloj: () => fechaBase,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('boton_continuar_borrador')));
        await tester.pumpAndSettle();

        // 8. Intentar publicar sin conexión conserva el borrador y muestra mensaje claro
        await tester.ensureVisible(
          find.byKey(const Key('boton_publicar_solicitud')),
        );
        await tester.tap(find.byKey(const Key('boton_publicar_solicitud')));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('Publicar'));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'No tienes conexión a Internet. Tu solicitud se ha guardado como borrador. Podrás publicarla cuando recuperes la conexión.',
          ),
          findsOneWidget,
        );
        expect(
          find.text('Sin conexión. Tus cambios se guardan en este dispositivo.'),
          findsOneWidget,
        );
        expect(await repoBorrador.existeBorrador('uid_pub'), isTrue);

        // 24, 9 y 22. Al volver la conexión: evita publicaciones duplicadas y elimina borrador sin recrearlo
        repoSol.errorAlGuardar = null;
        final pausa = Completer<Map<String, dynamic>>();
        repoSol.pausaGuardar = pausa;

        await tester.ensureVisible(
          find.byKey(const Key('boton_publicar_solicitud')),
        );
        await tester.tap(find.byKey(const Key('boton_publicar_solicitud')));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('Publicar'));
        await tester.pump();
        // Segundo toque mientras está procesando no dispara otra petición
        await tester.tap(
          find.byKey(const Key('boton_publicar_solicitud')),
          warnIfMissed: false,
        );
        await tester.pump();
        expect(repoSol.guardadas.length, 2); // 1 fallida offline + 1 única nueva
        expect(repoSol.guardadas.last['datos']['claveIdempotencia'], 'op_fija_123');

        pausa.complete({'id': 'sol_ok'});
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 800));

        expect(await repoBorrador.existeBorrador('uid_pub'), isFalse);
      },
    );

    testWidgets(
      'Descarte manual: cancelar conserva borrador; confirmar elimina y bloquea escrituras posteriores',
      (tester) async {
        final almacen = _AlmacenMemoriaBorrador();
        final repoBorrador = RepositorioBorradorSolicitud(almacen: almacen);

        await tester.pumpWidget(
          MaterialApp(
            theme: TemaApp.claro,
            home: PantallaSolicitud(
              repositorio: _RepositorioSolicitudesFalso(),
              repositorioBorrador: repoBorrador,
              obtenerUidActual: () => 'uid_desc',
              debounceGuardado: const Duration(milliseconds: 500),
              reloj: () => fechaBase,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('campo_titulo_solicitud')),
          'Limpieza de jardín',
        );
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(await repoBorrador.existeBorrador('uid_desc'), isTrue);

        // 11. Cancelar descarte conserva borrador
        await tester.tap(
          find.byKey(const Key('boton_descartar_borrador_formulario')),
        );
        await tester.pumpAndSettle();
        expect(find.text('¿Descartar borrador?'), findsOneWidget);
        await tester.tap(
          find.byKey(const Key('boton_cancelar_descarte_borrador')),
        );
        await tester.pumpAndSettle();
        expect(await repoBorrador.existeBorrador('uid_desc'), isTrue);
        expect(find.text('Limpieza de jardín'), findsOneWidget);

        // 10 y 21. Confirmar descarte elimina borrador y no vuelve a escribir tras debounce
        await tester.tap(
          find.byKey(const Key('boton_descartar_borrador_formulario')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('boton_confirmar_descarte_borrador')),
        );
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 700));

        expect(await repoBorrador.existeBorrador('uid_desc'), isFalse);
        expect(find.text('Limpieza de jardín'), findsNothing);
      },
    );
  });

  group('Validación de datos recuperados, edición/duplicación y responsividad (escenarios 14, 15, 16, 17, 18, 19, 25)', () {
    testWidgets(
      'Recupera conservando datos válidos cuando fecha venció, categoría no existe o coordenadas son inválidas',
      (tester) async {
        final almacen = _AlmacenMemoriaBorrador();
        final repoBorrador = RepositorioBorradorSolicitud(almacen: almacen);

        await repoBorrador.guardarBorrador(
          BorradorSolicitud(
            uid: 'uid_val',
            titulo: 'Instalación de cortinas',
            descripcion: 'Instalar tres cortinas en sala principal.',
            categoria: 'Categoría Eliminada',
            categoriaModificada: true,
            fechaServicioIso: fechaVencida.toUtc().toIso8601String(),
            horario: 'Por la tarde',
            montoTexto: '20',
            ciudad: 'Riobamba',
            sector: 'La Condamine',
            latitud: 999.0,
            longitud: -500.0,
            ultimaModificacion: fechaBase,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: TemaApp.claro,
            home: PantallaSolicitud(
              repositorio: _RepositorioSolicitudesFalso(),
              repositorioBorrador: repoBorrador,
              obtenerUidActual: () => 'uid_val',
              reloj: () => fechaBase,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('boton_continuar_borrador')));
        await tester.pumpAndSettle();

        // 14, 15 y 16: conserva el resto del formulario y avisa qué campos corregir
        expect(find.text('Instalación de cortinas'), findsOneWidget);
        expect(
          find.text(
            'La fecha guardada ya pasó. Selecciona una nueva fecha para continuar.',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            'La categoría guardada ya no está disponible. Selecciona una categoría vigente.',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            'Las coordenadas guardadas no son válidas. Vuelve a seleccionar la ubicación.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Edición y duplicación respetan el borrador de creación sin sobrescribirlo; pantallas de 320px sin overflow',
      (tester) async {
        final almacen = _AlmacenMemoriaBorrador();
        final repoBorrador = RepositorioBorradorSolicitud(almacen: almacen);

        await repoBorrador.guardarBorrador(
          BorradorSolicitud(
            uid: 'uid_modos',
            titulo: 'Borrador independiente',
            ultimaModificacion: fechaBase,
          ),
        );

        final solicitudExistente = {
          'id': 'sol_pub_9',
          'version': 2,
          'titulo': 'Solicitud publicada',
          'descripcion': 'Descripción original de solicitud publicada.',
          'categoria': 'Hogar',
          'fechaServicio': fechaFutura.toUtc().toIso8601String(),
          'horario': 'Mañana',
          'montoCentavos': 1500,
          'ciudad': 'Riobamba',
          'sector': 'Centro',
          'ubicacion': {'latitud': -1.67, 'longitud': -78.65},
        };

        // 18. Edición carga la solicitud publicada y mantiene el borrador intacto
        await tester.pumpWidget(
          MaterialApp(
            theme: TemaApp.claro,
            home: PantallaSolicitud(
              key: const ValueKey('modo_editar'),
              modo: ModoFormularioSolicitud.editar,
              solicitudInicial: solicitudExistente,
              repositorio: _RepositorioSolicitudesFalso(),
              repositorioBorrador: repoBorrador,
              obtenerUidActual: () => 'uid_modos',
              reloj: () => fechaBase,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Editar solicitud'), findsOneWidget);
        expect(find.text('Solicitud publicada'), findsOneWidget);
        expect(find.text('Tienes una solicitud sin terminar'), findsNothing);
        expect(
          (await repoBorrador.obtenerBorrador('uid_modos'))?.titulo,
          'Borrador independiente',
        );

        // 19. Duplicación solicita confirmación por conflicto y conserva ambos intactos
        await tester.pumpWidget(
          MaterialApp(
            theme: TemaApp.claro,
            home: PantallaSolicitud(
              key: const ValueKey('modo_duplicar'),
              modo: ModoFormularioSolicitud.duplicar,
              solicitudInicial: solicitudExistente,
              repositorio: _RepositorioSolicitudesFalso(),
              repositorioBorrador: repoBorrador,
              obtenerUidActual: () => 'uid_modos',
              reloj: () => fechaBase,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Ya tienes un borrador guardado'), findsOneWidget);
        await tester.tap(find.text('Continuar duplicación'));
        await tester.pumpAndSettle();

        expect(
          (await repoBorrador.obtenerBorrador('uid_modos'))?.titulo,
          'Borrador independiente',
        );

        // 25. Responsividad sin desbordamientos en 320px de ancho
        tester.view.physicalSize = const Size(320, 680);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: TemaApp.claro,
            home: PantallaSolicitud(
              key: const ValueKey('modo_crear_320'),
              repositorio: _RepositorioSolicitudesFalso(),
              repositorioBorrador: repoBorrador,
              obtenerUidActual: () => 'uid_modos',
              reloj: () => fechaBase,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Tienes una solicitud sin terminar'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}

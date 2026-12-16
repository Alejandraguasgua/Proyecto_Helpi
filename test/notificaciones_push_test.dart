import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aplicacion_helpi/funcionalidades/notificaciones/datos/repositorio_notificaciones.dart';
import 'package:aplicacion_helpi/funcionalidades/solicitudes/datos/repositorio_solicitudes.dart';
import 'package:aplicacion_helpi/funcionalidades/solicitudes/presentacion/pantalla_detalle_servicio.dart';
import 'package:aplicacion_helpi/nucleo/servicios/configuracion_push.dart';
import 'package:aplicacion_helpi/nucleo/servicios/navegacion_notificaciones.dart';
import 'package:aplicacion_helpi/nucleo/servicios/servicio_notificaciones.dart';
import 'package:aplicacion_helpi/nucleo/tema/tema_app.dart';

class _AdaptadorFcmFalso implements AdaptadorFcm {
  _AdaptadorFcmFalso({
    this.compatible = true,
    this.estadoActual = AuthorizationStatus.notDetermined,
    this.estadoTrasSolicitar = AuthorizationStatus.authorized,
    this.mensajeInicial,
  });

  bool compatible;
  AuthorizationStatus estadoActual;
  AuthorizationStatus estadoTrasSolicitar;
  MensajePushHelpi? mensajeInicial;

  int registrosSolicitados = 0;
  int desregistros = 0;
  int ajustesAbiertos = 0;
  String? ultimoVapid;
  String? ultimoSw;

  final controladorToken = StreamController<String>.broadcast();
  final controladorPrimerPlano = StreamController<MensajePushHelpi>.broadcast();
  final controladorApertura = StreamController<MensajePushHelpi>.broadcast();

  @override
  Future<bool> esCompatible() async => compatible;

  @override
  Future<AuthorizationStatus> obtenerEstadoPermiso() async => estadoActual;

  @override
  Future<AuthorizationStatus> solicitarPermiso() async {
    estadoActual = estadoTrasSolicitar;
    return estadoTrasSolicitar;
  }

  @override
  Future<void> registrar({
    String? vapidKey,
    String? serviceWorkerScriptPath,
  }) async {
    registrosSolicitados += 1;
    ultimoVapid = vapidKey;
    ultimoSw = serviceWorkerScriptPath;
  }

  @override
  Future<void> desregistrar() async {
    desregistros += 1;
  }

  @override
  Stream<String> get alRegistrarToken => controladorToken.stream;

  @override
  Stream<MensajePushHelpi> get alRecibirEnPrimerPlano =>
      controladorPrimerPlano.stream;

  @override
  Stream<MensajePushHelpi> get alAbrirDesdeSegundoPlano =>
      controladorApertura.stream;

  @override
  Future<MensajePushHelpi?> obtenerMensajeInicial() async => mensajeInicial;

  @override
  Future<bool> abrirAjustesSistema() async {
    ajustesAbiertos += 1;
    return true;
  }
}

class _RepositorioDispositivosFalso implements RepositorioDispositivos {
  final List<Map<String, String?>> registros = [];
  final List<String> desvinculaciones = [];
  bool fallarDesvinculacion = false;

  @override
  Future<void> registrarDispositivo({
    required String token,
    required String plataforma,
    String? tokenAnterior,
  }) async {
    registros.add({
      'token': token,
      'plataforma': plataforma,
      'tokenAnterior': tokenAnterior,
    });
  }

  @override
  Future<void> desvincularDispositivo({required String token}) async {
    if (fallarDesvinculacion) {
      throw Exception('Sin conexión');
    }
    desvinculaciones.add(token);
  }
}

class _RepoSolicitudesFalso extends RepositorioSolicitudes {
  _RepoSolicitudesFalso(this.respuesta);

  final Future<Map<String, dynamic>> Function(String id) respuesta;

  @override
  Future<Map<String, dynamic>> obtener(String id) => respuesta(id);

  @override
  Future<Map<String, dynamic>?> obtenerPerfilPublico(
    String uid, {
    String? rol,
  }) async => null;
}

class _RepoNotifFalso extends RepositorioNotificaciones {
  final List<String> leidas = [];

  @override
  Future<Map<String, dynamic>?> marcarLeida(String id) async {
    leidas.add(id);
    return {'id': id, 'leida': true};
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ConfiguracionPush.configurarVapidPrueba(null);
  });

  tearDown(() {
    ConfiguracionPush.configurarVapidPrueba(null);
  });

  test(
    'Android: permiso concedido registra token, renovación envía tokenAnterior y cierre de sesión desvincula',
    () async {
      final adaptador = _AdaptadorFcmFalso(
        estadoActual: AuthorizationStatus.authorized,
      );
      final disp = _RepositorioDispositivosFalso();
      String? uid = 'uid_android_1';

      ServicioNotificaciones.configurarParaPruebas(
        adaptador: adaptador,
        dispositivos: disp,
        esWeb: false,
        plataforma: TargetPlatform.android,
        proveedorUid: () => uid,
      );

      await ServicioNotificaciones.iniciar();
      expect(ServicioNotificaciones.estadoPermiso.value, EstadoPermisoPush.concedido);
      expect(adaptador.registrosSolicitados, 1);

      adaptador.controladorToken.add('token_android_inicial_0000001');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(disp.registros.length, 1);
      expect(disp.registros.last['plataforma'], 'android');
      expect(disp.registros.last['tokenAnterior'], isNull);

      // Renovación de token envía tokenAnterior
      adaptador.controladorToken.add('token_android_renovado_0000002');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(disp.registros.length, 2);
      expect(disp.registros.last['tokenAnterior'], 'token_android_inicial_0000001');

      // Cierre de sesión desvincula y desregistra
      await ServicioNotificaciones.quitarToken();
      expect(disp.desvinculaciones, ['token_android_renovado_0000002']);
      expect(adaptador.desregistros, 1);
    },
  );

  test(
    'Web: clave pública VAPID configurada por defecto, enmascaramiento de token, ausencia de VAPID, navegador incompatible y registro Web con VAPID + SW',
    () async {
      // 0. Por defecto la clave pública VAPID del proyecto está configurada y el token se enmascara
      expect(ConfiguracionPush.tieneVapidWeb, isTrue);
      expect(ConfiguracionPush.vapidKeyWeb.startsWith('BOUPceC_'), isTrue);
      final enmascarado = ConfiguracionPush.enmascararToken(
        'token_fcm_completo_secreto_1234567890',
      );
      expect(enmascarado.contains('completo_secreto'), isFalse);
      expect(enmascarado.startsWith('token_'), isTrue);
      expect(enmascarado.endsWith('(len=37)'), isTrue);

      // 1. Sin VAPID -> estado sinVapid sin fallar
      ConfiguracionPush.configurarVapidPrueba('');
      final adaptadorSinVapid = _AdaptadorFcmFalso();
      final disp = _RepositorioDispositivosFalso();

      ServicioNotificaciones.configurarParaPruebas(
        adaptador: adaptadorSinVapid,
        dispositivos: disp,
        esWeb: true,
        proveedorUid: () => 'uid_web_1',
      );
      await ServicioNotificaciones.iniciar();
      expect(ServicioNotificaciones.estadoPermiso.value, EstadoPermisoPush.sinVapid);

      // 2. Navegador incompatible
      ConfiguracionPush.configurarVapidPrueba('BP_clave_publica_prueba_12345');
      final adaptadorIncomp = _AdaptadorFcmFalso(compatible: false);
      ServicioNotificaciones.configurarParaPruebas(
        adaptador: adaptadorIncomp,
        dispositivos: disp,
        esWeb: true,
        proveedorUid: () => 'uid_web_1',
      );
      await ServicioNotificaciones.iniciar();
      expect(
        ServicioNotificaciones.estadoPermiso.value,
        EstadoPermisoPush.incompatible,
      );

      // 3. Con VAPID y permiso tras acción explícita -> usa vapidKey y serviceWorker
      final adaptadorOk = _AdaptadorFcmFalso(
        estadoActual: AuthorizationStatus.notDetermined,
        estadoTrasSolicitar: AuthorizationStatus.authorized,
      );
      ServicioNotificaciones.configurarParaPruebas(
        adaptador: adaptadorOk,
        dispositivos: disp,
        esWeb: true,
        proveedorUid: () => 'uid_web_1',
      );
      await ServicioNotificaciones.iniciar();
      // En Web no solicita permiso automáticamente al iniciar
      expect(ServicioNotificaciones.estadoPermiso.value, EstadoPermisoPush.pendiente);
      expect(adaptadorOk.registrosSolicitados, 0);

      final estado = await ServicioNotificaciones.solicitarPermisoYRegistrar();
      expect(estado, EstadoPermisoPush.concedido);
      expect(adaptadorOk.ultimoVapid, 'BP_clave_publica_prueba_12345');
      expect(adaptadorOk.ultimoSw, '/firebase-messaging-sw.js');

      adaptadorOk.controladorToken.add('token_web_chrome_valido_000001');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(disp.registros.last['plataforma'], 'web');
    },
  );

  test(
    'Permiso rechazado, permiso bloqueado y apertura de ajustes del dispositivo',
    () async {
      final adaptador = _AdaptadorFcmFalso(
        estadoActual: AuthorizationStatus.notDetermined,
        estadoTrasSolicitar: AuthorizationStatus.denied,
      );
      final disp = _RepositorioDispositivosFalso();

      ServicioNotificaciones.configurarParaPruebas(
        adaptador: adaptador,
        dispositivos: disp,
        esWeb: false,
        proveedorUid: () => 'uid_perm_1',
      );
      await ServicioNotificaciones.iniciar();

      // Primer rechazo -> rechazado
      final e1 = await ServicioNotificaciones.solicitarPermisoYRegistrar();
      expect(e1, EstadoPermisoPush.rechazado);

      // Segundo rechazo estando ya denied -> bloqueado
      final e2 = await ServicioNotificaciones.solicitarPermisoYRegistrar();
      expect(e2, EstadoPermisoPush.bloqueado);

      final abrio = await ServicioNotificaciones.abrirAjustesDispositivo();
      expect(abrio, isTrue);
      expect(adaptador.ajustesAbiertos, 1);
    },
  );

  test(
    'Cierre de sesión sin conexión guarda desvinculación pendiente y la ejecuta al cambiar de cuenta',
    () async {
      final adaptador = _AdaptadorFcmFalso(
        estadoActual: AuthorizationStatus.authorized,
      );
      final disp = _RepositorioDispositivosFalso();
      final flujoAuth = StreamController<String?>.broadcast();
      String? uidActual = 'uid_cuenta_a';

      ServicioNotificaciones.configurarParaPruebas(
        adaptador: adaptador,
        dispositivos: disp,
        esWeb: false,
        proveedorUid: () => uidActual,
        flujoAuth: flujoAuth.stream,
      );
      await ServicioNotificaciones.iniciar();
      adaptador.controladorToken.add('token_dispositivo_compartido_01');
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Logout sin conexión
      disp.fallarDesvinculacion = true;
      await ServicioNotificaciones.quitarToken();
      expect(disp.desvinculaciones, isEmpty);

      // Usuario B inicia sesión con conexión restaurada -> procesa desvinculación pendiente
      disp.fallarDesvinculacion = false;
      uidActual = 'uid_cuenta_b';
      flujoAuth.add('uid_cuenta_b');
      await Future<void>.delayed(const Duration(milliseconds: 25));

      expect(disp.desvinculaciones, ['token_dispositivo_compartido_01']);
      await flujoAuth.close();
    },
  );

  testWidgets(
    'Primer plano: actualiza contador, deduplica por notificacionId e ignora avisos de otra cuenta',
    (WidgetTester tester) async {
      final adaptador = _AdaptadorFcmFalso(
        estadoActual: AuthorizationStatus.authorized,
      );
      final disp = _RepositorioDispositivosFalso();
      final eventos = <EventoNotificacionPush>[];

      ServicioNotificaciones.configurarParaPruebas(
        adaptador: adaptador,
        dispositivos: disp,
        esWeb: false,
        proveedorUid: () => 'uid_actual',
      );
      final sub = ServicioNotificaciones.eventosActualizacion.listen(
        eventos.add,
      );
      addTearDown(sub.cancel);

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          navigatorKey: ServicioNotificaciones.navegador,
          scaffoldMessengerKey: ServicioNotificaciones.mensajes,
          home: const Scaffold(body: Text('Inicio')),
        ),
      );
      await ServicioNotificaciones.iniciar();

      // 1. Aviso de otra cuenta -> ignorado completamente
      adaptador.controladorPrimerPlano.add(
        const MensajePushHelpi(
          titulo: 'Ajeno',
          cuerpo: 'No debería mostrarse',
          datos: {
            'notificacionId': 'n_ajena',
            'destinatarioUid': 'uid_otra_cuenta',
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(eventos, isEmpty);
      expect(find.text('Ajeno'), findsNothing);

      // 2. Aviso válido -> actualiza evento y muestra banner
      adaptador.controladorPrimerPlano.add(
        const MensajePushHelpi(
          titulo: 'Solicitud aceptada',
          cuerpo: 'Pedro aceptó tu solicitud.',
          datos: {
            'notificacionId': 'n_1',
            'solicitudId': 'sol_1',
            'tipo': 'solicitud_aceptada',
            'destinatarioUid': 'uid_actual',
          },
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(eventos.length, 1);
      expect(find.text('Solicitud aceptada'), findsOneWidget);

      // 3. Mismo notificacionId repetido -> deduplicado (no incrementa contador otra vez)
      adaptador.controladorPrimerPlano.add(
        const MensajePushHelpi(
          titulo: 'Solicitud aceptada',
          cuerpo: 'Pedro aceptó tu solicitud.',
          datos: {
            'notificacionId': 'n_1',
            'solicitudId': 'sol_1',
            'tipo': 'solicitud_aceptada',
            'destinatarioUid': 'uid_actual',
          },
        ),
      );
      await tester.pump();
      expect(eventos.length, 1);
    },
  );

  testWidgets(
    'Apertura desde app cerrada, invitación a calificar y servicio cancelado/expirado',
    (WidgetTester tester) async {
      final repoNotif = _RepoNotifFalso();
      final repoSol = _RepoSolicitudesFalso((id) async {
        if (id == 'sol_cancelada') {
          return {
            'id': id,
            'estado': 'Cancelada',
            'titulo': 'Trabajo cancelado',
            'fechaServicio': '2099-01-01T10:00:00.000Z',
          };
        }
        return {
          'id': id,
          'titulo': 'Reparación eléctrica',
          'descripcion': 'Cambio de interruptor en dormitorio.',
          'categoria': 'Reparaciones',
          'ciudad': 'Riobamba',
          'sector': 'Centro',
          'horario': '10:00 a 12:00',
          'fechaServicio': '2099-01-01T10:00:00.000Z',
          'montoCentavos': 2500,
          'estado': 'Completada',
          'solicitanteUid': 'uid_actual',
          'prestadorUid': 'uid_prestador',
        };
      });

      final adaptador = _AdaptadorFcmFalso(
        estadoActual: AuthorizationStatus.authorized,
        mensajeInicial: const MensajePushHelpi(
          titulo: 'Califica tu experiencia',
          cuerpo: 'Deja tu calificación.',
          datos: {
            'notificacionId': 'n_calif',
            'solicitudId': 'sol_ok',
            'tipo': 'calificar_servicio',
            'destinatarioUid': 'uid_actual',
          },
        ),
      );

      ServicioNotificaciones.configurarParaPruebas(
        adaptador: adaptador,
        dispositivos: _RepositorioDispositivosFalso(),
        repositorioSolicitudes: repoSol,
        repositorioNotificaciones: repoNotif,
        esWeb: false,
        proveedorUid: () => 'uid_actual',
      );
      await ServicioNotificaciones.iniciar();

      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          navigatorKey: ServicioNotificaciones.navegador,
          scaffoldMessengerKey: ServicioNotificaciones.mensajes,
          home: Builder(
            builder: (context) {
              ctx = context;
              return const Scaffold(body: Text('Home'));
            },
          ),
        ),
      );

      // 1. Servicio cancelado desde nueva_solicitud_zona -> aviso claro sin pantalla en blanco
      final resCancelada = await NavegacionNotificaciones.abrir(
        context: ctx,
        datos: const {
          'notificacionId': 'n_canc',
          'solicitudId': 'sol_cancelada',
          'tipo': 'nueva_solicitud_zona',
          'destinatarioUid': 'uid_actual',
        },
        uidAutenticado: 'uid_actual',
        repositorioSolicitudes: repoSol,
        repositorioNotificaciones: repoNotif,
      );
      expect(resCancelada, ResultadoNavegacionNotificacion.recursoNoDisponible);

      // 2. Notificación inicial de app cerrada (`calificar_servicio`) abre PantallaDetalleServicio
      final futuroPendiente = ServicioNotificaciones.procesarPendienteSiCorresponde(
        ctx,
        uidAutenticado: 'uid_actual',
      );
      await tester.pumpAndSettle();

      expect(find.byType(PantallaDetalleServicio), findsOneWidget);
      final detalle = tester.widget<PantallaDetalleServicio>(
        find.byType(PantallaDetalleServicio),
      );
      expect(detalle.abrirCalificacionSiPendiente, isTrue);
      expect(repoNotif.leidas, contains('n_calif'));

      Navigator.of(ctx).pop();
      await tester.pumpAndSettle();
      expect(await futuroPendiente, ResultadoNavegacionNotificacion.navegado);
    },
  );
}

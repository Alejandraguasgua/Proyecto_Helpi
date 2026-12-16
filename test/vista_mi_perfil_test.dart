import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aplicacion_helpi/funcionalidades/inicio/presentacion/componentes/vista_mi_perfil.dart';
import 'package:aplicacion_helpi/funcionalidades/inicio/presentacion/pantalla_inicio.dart';
import 'package:aplicacion_helpi/nucleo/tema/tema_app.dart';

/// PNG transparente 1x1 válido para simular una foto de perfil en memoria.
final Uint8List _fotoPrueba = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

Widget _envolverPerfil({
  required Map<String, dynamic> perfil,
  String nombre = 'Camila Morales',
  String uidActual = 'uid_1',
  Uint8List? foto,
  bool esPrestador = false,
  String estadoProveedor = '',
  bool proveedorAprobado = false,
  bool esAdmin = false,
  int? saldoCentavos,
  bool cargandoPerfil = false,
  String? errorPerfil,
  VoidCallback? alElegirFoto,
  VoidCallback? alQuitarFoto,
  VoidCallback? alVerResenas,
  VoidCallback? alVerificarTelefono,
  ValueChanged<String>? alCambiarRol,
  VoidCallback? alAbrirSolicitudProveedor,
  VoidCallback? alAbrirSaldo,
  VoidCallback? alAbrirAdministrador,
  VoidCallback? alCerrarSesion,
  VoidCallback? alEliminarCuenta,
}) {
  return MaterialApp(
    theme: TemaApp.claro,
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: VistaMiPerfil(
          perfil: perfil,
          nombre: nombre,
          uidActual: uidActual,
          foto: foto,
          esPrestador: esPrestador,
          estadoProveedor: estadoProveedor,
          proveedorAprobado: proveedorAprobado,
          esAdmin: esAdmin,
          saldoCentavos: saldoCentavos,
          cargandoPerfil: cargandoPerfil,
          errorPerfil: errorPerfil,
          guardandoFoto: false,
          guardandoRol: false,
          cerrandoSesion: false,
          eliminandoCuenta: false,
          alActualizarPerfil: () {},
          alReintentarCarga: () {},
          alEditarPerfil: () {},
          alElegirFoto: alElegirFoto ?? () {},
          alQuitarFoto: alQuitarFoto ?? () {},
          alVerResenas: alVerResenas ?? () {},
          alVerificarTelefono: alVerificarTelefono ?? () {},
          alCambiarRol: alCambiarRol ?? (_) {},
          alAbrirSolicitudProveedor: alAbrirSolicitudProveedor ?? () {},
          alAbrirSaldo: alAbrirSaldo ?? () {},
          alAbrirAdministrador: alAbrirAdministrador ?? () {},
          alAbrirTerminos: () {},
          alAbrirPrivacidad: () {},
          alAbrirAyuda: () {},
          alCerrarSesion: alCerrarSesion ?? () {},
          alEliminarCuenta: alEliminarCuenta ?? () {},
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'Perfil de solicitante sin foto ni calificaciones y teléfono sin verificar',
    (WidgetTester tester) async {
      var fotoTocada = false;
      var verificarTocado = false;
      var solicitudTocada = false;
      var cerrarSesionTocado = false;
      var eliminarTocado = false;

      await tester.pumpWidget(
        _envolverPerfil(
          perfil: {
            'telefono': '+593991234567',
            'telefonoVerificado': false,
            'ciudad': 'Riobamba',
            'sector': 'Sector ESPOCH',
          },
          alElegirFoto: () => fotoTocada = true,
          alVerificarTelefono: () => verificarTocado = true,
          alAbrirSolicitudProveedor: () => solicitudTocada = true,
          alCerrarSesion: () => cerrarSesionTocado = true,
          alEliminarCuenta: () => eliminarTocado = true,
        ),
      );
      await tester.pumpAndSettle();

      // Encabezado y tarjeta de identidad
      expect(find.text('Mi perfil'), findsOneWidget);
      expect(find.text('Editar perfil'), findsOneWidget);
      expect(find.text('Camila Morales'), findsOneWidget);
      expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
      expect(find.byTooltip('Cambiar foto de perfil'), findsOneWidget);
      expect(find.text('Quitar foto'), findsNothing);
      expect(find.text('Sin calificaciones todavía'), findsOneWidget);
      expect(find.text('Ver reseñas'), findsOneWidget);

      // Información personal con teléfono sin verificar
      expect(find.text('Información personal'), findsOneWidget);
      expect(find.text('+593991234567'), findsOneWidget);
      expect(find.text('Verificar'), findsOneWidget);
      expect(find.text('Riobamba'), findsOneWidget);
      expect(find.text('Sector ESPOCH'), findsOneWidget);

      // Rol activo y solicitud de proveedor
      expect(find.text('Rol activo'), findsOneWidget);
      expect(find.text('¿Quieres ofrecer tus servicios?'), findsOneWidget);
      expect(find.text('Quiero ser proveedor'), findsOneWidget);

      // No muestra Mi saldo ni Administración para solicitante regular
      expect(find.text('Mi saldo'), findsNothing);
      expect(find.text('Administración'), findsNothing);

      // Configuración y soporte
      expect(find.text('Configuración y soporte'), findsOneWidget);
      expect(find.text('Términos y condiciones'), findsOneWidget);
      expect(find.text('Política de privacidad'), findsOneWidget);
      expect(find.text('Ayuda y soporte'), findsOneWidget);

      // Único botón Cerrar sesión y tarjeta de eliminación
      expect(find.text('Cerrar sesión'), findsOneWidget);
      expect(find.text('Eliminar cuenta'), findsOneWidget);
      expect(find.text('Eliminar mi cuenta'), findsOneWidget);

      // Interacciones
      await tester.tap(find.byTooltip('Cambiar foto de perfil'));
      expect(fotoTocada, isTrue);

      await tester.ensureVisible(find.text('Verificar'));
      await tester.tap(find.text('Verificar'));
      expect(verificarTocado, isTrue);

      await tester.ensureVisible(find.text('Quiero ser proveedor'));
      await tester.tap(find.text('Quiero ser proveedor'));
      expect(solicitudTocada, isTrue);

      await tester.ensureVisible(find.text('Cerrar sesión'));
      await tester.tap(find.text('Cerrar sesión'));
      expect(cerrarSesionTocado, isTrue);

      await tester.ensureVisible(find.text('Eliminar mi cuenta'));
      await tester.tap(find.text('Eliminar mi cuenta'));
      expect(eliminarTocado, isTrue);

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Perfil de prestador aprobado con foto, calificaciones, teléfono verificado y saldo',
    (WidgetTester tester) async {
      var saldoTocado = false;
      String? rolSolicitado;

      await tester.pumpWidget(
        _envolverPerfil(
          perfil: {
            'telefono': '+593987654321',
            'telefonoVerificado': true,
            'telefonoVerificadoNumero': '+593987654321',
            'ciudad': 'Riobamba',
            'sector': 'Centro',
            'categorias': ['Hogar', 'Reparaciones'],
            'habilidades': 'Electricidad y plomería residencial.',
            'presentacion': 'Más de 5 años ayudando en la comunidad.',
            'disponibilidad': 'Lunes a sábado de 08:00 a 18:00',
            'promedio': 4.9,
            'totalCalificaciones': 12,
          },
          nombre: 'Mateo Andrade',
          foto: _fotoPrueba,
          esPrestador: true,
          estadoProveedor: 'aprobado',
          proveedorAprobado: true,
          saldoCentavos: 1850,
          alAbrirSaldo: () => saldoTocado = true,
          alCambiarRol: (rol) => rolSolicitado = rol,
        ),
      );
      await tester.pumpAndSettle();

      // Identidad con foto y calificaciones
      expect(find.text('Mateo Andrade'), findsOneWidget);
      expect(find.text('Quitar foto'), findsOneWidget);
      expect(find.textContaining('4.9'), findsOneWidget);
      expect(find.textContaining('12 reseñas'), findsOneWidget);
      expect(find.text('Verificado'), findsWidgets);

      // Teléfono verificado: muestra etiqueta Verificado y no botón Verificar
      expect(find.text('Verificar'), findsNothing);
      expect(find.text('Hogar, Reparaciones'), findsOneWidget);
      expect(
        find.text('Electricidad y plomería residencial.'),
        findsOneWidget,
      );
      expect(
        find.text('Más de 5 años ayudando en la comunidad.'),
        findsOneWidget,
      );
      expect(find.text('Lunes a sábado de 08:00 a 18:00'), findsOneWidget);

      // Estado proveedor aprobado
      expect(find.text('Proveedor verificado'), findsOneWidget);

      // Tarjeta Mi saldo interactiva con saldo disponible
      expect(find.text('Mi saldo'), findsOneWidget);
      expect(find.text('\$18.50'), findsOneWidget);
      await tester.ensureVisible(find.text('Mi saldo'));
      await tester.tap(find.text('Mi saldo'));
      expect(saldoTocado, isTrue);

      // Selector de rol
      await tester.ensureVisible(find.text('Solicitante').last);
      await tester.tap(find.text('Solicitante').last);
      expect(rolSolicitado, 'solicitante');

      // Único botón Cerrar sesión
      expect(find.text('Cerrar sesión'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Perfil de prestador pendiente muestra estado en revisión', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _envolverPerfil(
        perfil: {'ciudad': 'Quito'},
        estadoProveedor: 'pendiente',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('En revisión'), findsOneWidget);
    expect(find.text('Solicitud de proveedor en revisión'), findsOneWidget);
    expect(find.text('Ver solicitud'), findsOneWidget);
    expect(find.text('Mi saldo'), findsNothing);
    expect(find.text('Cerrar sesión'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Perfil de prestador rechazado muestra motivo y reenvío', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _envolverPerfil(
        perfil: {
          'ciudad': 'Cuenca',
          'motivoRechazoProveedor': 'Foto de cédula borrosa',
        },
        estadoProveedor: 'rechazado',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Solicitud rechazada'), findsOneWidget);
    expect(find.text('Solicitud de proveedor rechazada'), findsOneWidget);
    expect(find.text('Motivo: Foto de cédula borrosa'), findsOneWidget);
    expect(find.text('Enviar de nuevo'), findsOneWidget);
    expect(find.text('Cerrar sesión'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Perfil de administrador agrupa privilegios y acceso en tarjeta Administración',
    (WidgetTester tester) async {
      var adminTocado = false;

      await tester.pumpWidget(
        _envolverPerfil(
          perfil: {'ciudad': 'Riobamba'},
          esAdmin: true,
          proveedorAprobado: true,
          alAbrirAdministrador: () => adminTocado = true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Administrador'), findsOneWidget);
      expect(find.text('Administración'), findsOneWidget);
      expect(
        find.text(
          'Como administrador puedes usar el rol Prestador sin verificar tu cédula.',
        ),
        findsOneWidget,
      );
      expect(find.text('Panel de administración'), findsOneWidget);
      expect(find.text('Mi saldo'), findsOneWidget);

      await tester.ensureVisible(find.text('Panel de administración'));
      await tester.tap(find.text('Panel de administración'));
      expect(adminTocado, isTrue);

      expect(find.text('Cerrar sesión'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Mi perfil con nombre largo se adapta sin desbordamientos en móvil pequeño, Galaxy A17, Android grande y Chrome',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final perfilLargo = <String, dynamic>{
        'uid': 'uid_resp_perfil',
        'nombre': 'María Fernanda Guadalupe Villavicencio Santamaría',
        'telefono': '+593991234567',
        'telefonoVerificado': false,
        'ciudad': 'San Pedro de Riobamba',
        'sector': 'Ciudadela Politécnica Nacional Sector Norte',
        'rol': 'prestador',
        'estadoProveedor': 'aprobado',
        'categorias': ['Hogar', 'Tecnología', 'Clases particulares'],
        'habilidades':
            'Mantenimiento de computadoras, redes domésticas y asesoría escolar.',
        'presentacion':
            'Profesional responsable y puntual con disponibilidad flexible en toda la ciudad.',
        'disponibilidad': 'Lunes a viernes tardes y fines de semana',
        'promedio': 4.85,
        'totalCalificaciones': 27,
      };

      for (final tamano in const [
        Size(320, 640), // Android pequeño
        Size(384, 854), // Samsung Galaxy A17 aprox.
        Size(412, 915), // Android grande
        Size(1280, 800), // Flutter Web en Chrome
      ]) {
        tester.view.physicalSize = tamano;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          MaterialApp(
            theme: TemaApp.claro,
            home: PantallaInicio(
              key: ValueKey(tamano),
              perfil: perfilLargo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Mi perfil').last);
        await tester.pumpAndSettle();

        expect(
          find.text('María Fernanda Guadalupe Villavicencio Santamaría'),
          findsOneWidget,
        );
        expect(find.text('Información personal'), findsOneWidget);
        expect(find.text('Rol activo'), findsOneWidget);
        expect(find.text('Mi saldo'), findsOneWidget);
        expect(find.text('Configuración y soporte'), findsOneWidget);
        expect(find.text('Cerrar sesión'), findsOneWidget);
        expect(find.text('Eliminar cuenta'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );
}

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aplicacion_helpi/funcionalidades/inicio/presentacion/componentes/barra_superior_helpi.dart';
import 'package:aplicacion_helpi/funcionalidades/inicio/presentacion/componentes/selector_categorias.dart';
import 'package:aplicacion_helpi/funcionalidades/inicio/presentacion/pantalla_elegir_ubicacion.dart';
import 'package:aplicacion_helpi/funcionalidades/inicio/presentacion/pantalla_inicio.dart';
import 'package:aplicacion_helpi/nucleo/tema/tema_app.dart';

void main() {
  testWidgets(
    'Navega a Mi perfil sin fallos de layout y permite volver a otras pestañas',
    (WidgetTester tester) async {
      final perfilPrueba = <String, dynamic>{
        'uid': 'uid_prueba_1',
        'nombre': 'Camila Morales',
        'telefono': '+593991234567',
        'ciudad': 'Riobamba',
        'sector': 'Centro',
        'rol': 'solicitante',
        'categorias': ['Hogar', 'Reparaciones'],
        'habilidades': 'Organización y mantenimiento básico.',
        'presentacion': 'Vecina activa de la comunidad.',
        'disponibilidad': 'Fines de semana',
        'promedio': 4.8,
        'totalCalificaciones': 5,
      };

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: PantallaInicio(perfil: perfilPrueba),
        ),
      );
      await tester.pumpAndSettle();

      // Abre la pestaña "Mi perfil" desde la barra inferior de navegación.
      await tester.tap(find.text('Mi perfil'));
      await tester.pumpAndSettle();

      // Verifica que "Mi perfil" y sus secciones del módulo 4 se muestran sin excepciones.
      expect(find.text('Editar perfil'), findsOneWidget);
      expect(find.text('Rol activo'), findsOneWidget);
      expect(find.text('Camila Morales'), findsOneWidget);
      expect(find.text('Cerrar sesión'), findsOneWidget);
      expect(find.text('Eliminar cuenta'), findsOneWidget);

      // Si no hay Firebase inicializado en el entorno de test, muestra el aviso con Reintentar sin quedar en blanco.
      expect(find.text('Reintentar'), findsOneWidget);

      // Sale de "Mi perfil" hacia "Inicio" y verifica que responde correctamente.
      await tester.tap(find.text('Inicio'));
      await tester.pumpAndSettle();
      expect(find.text('¿En qué podemos ayudarte?'), findsOneWidget);

      // Navega hacia "Mis servicios".
      await tester.tap(find.text('Mis servicios'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('campo_busqueda_mis_servicios')),
        findsOneWidget,
      );
      expect(find.text('Todos'), findsOneWidget);
    },
  );

  testWidgets(
    'PantallaElegirUbicacion permite cambiar ciudad y confirma coordenadas sin fallar con token de ejemplo',
    (WidgetTester tester) async {
      dotenv.loadFromString(
        envString: 'MAPBOX_ACCESS_TOKEN=PEGA_AQUI_MI_TOKEN_PUBLICO_PK',
      );
      addTearDown(dotenv.clean);

      Map<String, String>? resultado;

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: Builder(
            builder: (contexto) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    resultado = await Navigator.push<Map<String, String>>(
                      contexto,
                      MaterialPageRoute<Map<String, String>>(
                        builder: (_) => const PantallaElegirUbicacion(
                          ciudad: 'Riobamba',
                          sector: 'Centro',
                        ),
                      ),
                    );
                  },
                  child: const Text('Abrir selector'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir selector'));
      await tester.pumpAndSettle();

      expect(find.text('Elegir ubicación'), findsOneWidget);
      expect(
        find.text('Mapa interactivo pendiente de token público'),
        findsOneWidget,
      );

      // Seleccionar Quito mediante el buscador flotante
      await tester.enterText(
        find.byKey(const Key('campo_busqueda_direccion')),
        'Quito',
      );
      await tester.pumpAndSettle();

      final finderQuito = find.text('Quito').last;
      await tester.tap(finderQuito);
      await tester.pumpAndSettle();

      expect(find.text('Centro, Quito'), findsOneWidget);

      final finderConfirmar = find.text('Confirmar ubicación');
      await tester.tap(finderConfirmar);
      await tester.pumpAndSettle();

      expect(resultado, isNotNull);
      expect(resultado!['ciudad'], 'Quito');
      expect(resultado!['sector'], 'Centro');
      expect(resultado!['latitud'], '-0.1807');
      expect(resultado!['longitud'], '-78.4678');
    },
  );

  testWidgets(
    'PantallaElegirUbicacion rechaza tokens privados sk. en .env.mapbox sin cerrar la app',
    (WidgetTester tester) async {
      dotenv.loadFromString(
        envString: 'MAPBOX_ACCESS_TOKEN=sk.ejemplo_no_permitido',
      );
      addTearDown(dotenv.clean);

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: const PantallaElegirUbicacion(
            ciudad: 'Riobamba',
            sector: 'Centro',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Token de Mapbox no válido para cliente'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Seleccionar una categoría actualiza el botón principal y restaura Todas',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final perfilPrueba = <String, dynamic>{
        'uid': 'uid_cat_1',
        'nombre': 'Alejandra Pérez',
        'ciudad': 'Riobamba',
        'sector': '',
        'rol': 'solicitante',
      };

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: PantallaInicio(perfil: perfilPrueba),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Crear solicitud'), findsOneWidget);

      await tester.ensureVisible(find.text('Hogar'));
      await tester.tap(find.text('Hogar'));
      await tester.pumpAndSettle();

      expect(find.text('Crear solicitud'), findsOneWidget);

      await tester.ensureVisible(find.text('Todas'));
      await tester.tap(find.text('Todas'));
      await tester.pumpAndSettle();

      expect(find.text('Crear solicitud'), findsOneWidget);
    },
  );

  testWidgets(
    'La pantalla de inicio y las categorías se adaptan sin desbordamientos en móvil, tablet y escritorio',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final perfilPrueba = <String, dynamic>{
        'uid': 'uid_resp_1',
        'nombre': 'Alejandra Pérez',
        'ciudad': 'Riobamba',
        'sector': 'Centro',
        'rol': 'solicitante',
      };

      for (final tamano in const [
        Size(360, 780),
        Size(768, 1024),
        Size(1280, 800),
      ]) {
        tester.view.physicalSize = tamano;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          MaterialApp(
            theme: TemaApp.claro,
            home: PantallaInicio(perfil: perfilPrueba),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('¿En qué podemos ayudarte?'), findsOneWidget);
        expect(find.text('¡Hola, Alejandra!'), findsOneWidget);
        expect(find.text('Mudanzas'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'BarraSuperiorHelpi muestra el rol Prestador con saldo sin desbordar en móvil estrecho',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String categoriaSeleccionada = 'Todas';

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: Scaffold(
            body: Column(
              children: [
                BarraSuperiorHelpi(
                  seccion: 0,
                  rol: 'prestador',
                  ciudad: 'Riobamba',
                  sector: 'La Politécnica',
                  nombre: 'Alejandra Pérez',
                  notificacionesSinLeer: 3,
                  saldoCentavos: 250,
                  alAbrirSaldo: () {},
                  alCambiarSeccion: (_) {},
                  alCambiarRol: (_) {},
                  alCambiarUbicacion: () {},
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: SelectorCategorias(
                    seleccionada: categoriaSeleccionada,
                    alSeleccionar: (valor) => categoriaSeleccionada = valor,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('\$2,50'), findsOneWidget);
      expect(find.text('Solicitante'), findsOneWidget);
      expect(find.text('Prestador'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

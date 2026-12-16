import 'package:flutter/material.dart';

import 'barra_superior_admin.dart';
import 'estilos_admin.dart';
import 'menu_admin.dart';

/// Contenedor responsive del panel administrativo:
/// - `< 600 px`: AppBar compacta + Drawer.
/// - `600..1023 px`: NavigationRail compacto + BarraSuperiorAdmin.
/// - `>= 1024 px`: Menú lateral fijo/colapsable + BarraSuperiorAdmin.
///
/// Mantiene el mismo `contenido` sin destruir estado ni repetir consultas al redimensionar.
class LayoutAdminResponsive extends StatefulWidget {
  const LayoutAdminResponsive({
    super.key,
    required this.seccionActual,
    required this.alCambiarSeccion,
    required this.alVolverAHelpi,
    required this.alCerrarSesion,
    required this.contenido,
    this.alActualizar,
    this.nombreAdmin,
    this.fotoAdminUrl,
  });

  final SeccionAdmin seccionActual;
  final ValueChanged<SeccionAdmin> alCambiarSeccion;
  final VoidCallback alVolverAHelpi;
  final VoidCallback alCerrarSesion;
  final VoidCallback? alActualizar;
  final String? nombreAdmin;
  final String? fotoAdminUrl;
  final Widget contenido;

  @override
  State<LayoutAdminResponsive> createState() => _EstadoLayoutAdminResponsive();
}

class _EstadoLayoutAdminResponsive extends State<LayoutAdminResponsive> {
  final _claveScaffold = GlobalKey<ScaffoldState>();
  bool _colapsadoEscritorio = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, restricciones) {
        final tipo = EstilosAdmin.tipoPorAncho(restricciones.maxWidth);

        final areaContenido = ColoredBox(
          color: EstilosAdmin.fondoGeneral,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: EstilosAdmin.anchoMaximoContenido,
              ),
              child: widget.contenido,
            ),
          ),
        );

        if (tipo == TipoPantallaAdmin.movil) {
          return Scaffold(
            key: _claveScaffold,
            backgroundColor: EstilosAdmin.fondoGeneral,
            appBar: AppBar(
              backgroundColor: EstilosAdmin.tarjeta,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              bottom: const PreferredSize(
                preferredSize: Size.fromHeight(1),
                child: Divider(height: 1, color: EstilosAdmin.bordeSuave),
              ),
              leading: IconButton(
                key: const Key('admin_boton_menu_movil'),
                tooltip: 'Abrir menú',
                icon: const Icon(
                  Icons.menu_rounded,
                  color: EstilosAdmin.azulMarino,
                ),
                onPressed: () => _claveScaffold.currentState?.openDrawer(),
              ),
              title: Text(
                widget.seccionActual.titulo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: EstilosAdmin.azulMarino,
                ),
              ),
              actions: [
                if (widget.alActualizar != null)
                  IconButton(
                    tooltip: 'Actualizar',
                    icon: const Icon(
                      Icons.refresh_rounded,
                      color: EstilosAdmin.turquesa,
                    ),
                    onPressed: widget.alActualizar,
                  ),
              ],
            ),
            drawer: Drawer(
              width: 272,
              backgroundColor: EstilosAdmin.tarjeta,
              child: MenuAdmin(
                seleccionada: widget.seccionActual,
                nombreAdmin: widget.nombreAdmin,
                fotoAdminUrl: widget.fotoAdminUrl,
                alSeleccionar: (seccion) {
                  Navigator.of(context).pop();
                  widget.alCambiarSeccion(seccion);
                },
                alVolverAHelpi: () {
                  Navigator.of(context).pop();
                  widget.alVolverAHelpi();
                },
                alCerrarSesion: () {
                  Navigator.of(context).pop();
                  widget.alCerrarSesion();
                },
              ),
            ),
            body: SafeArea(top: false, child: areaContenido),
          );
        }

        if (tipo == TipoPantallaAdmin.tablet) {
          return Scaffold(
            key: _claveScaffold,
            backgroundColor: EstilosAdmin.fondoGeneral,
            body: SafeArea(
              child: Row(
                children: [
                  Container(
                    decoration: const BoxDecoration(
                      color: EstilosAdmin.tarjeta,
                      border: Border(
                        right: BorderSide(color: EstilosAdmin.bordeSuave),
                      ),
                    ),
                    child: LayoutBuilder(
                      builder: (context, railRestricciones) {
                        return SingleChildScrollView(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: railRestricciones.maxHeight,
                            ),
                            child: IntrinsicHeight(
                              child: NavigationRail(
                                key: const Key('admin_navigation_rail'),
                                backgroundColor: EstilosAdmin.tarjeta,
                                selectedIndex: widget.seccionActual.index,
                                labelType: NavigationRailLabelType.all,
                                indicatorColor: EstilosAdmin.turquesaPastel,
                                selectedIconTheme: const IconThemeData(
                                  color: EstilosAdmin.turquesa,
                                ),
                                selectedLabelTextStyle: const TextStyle(
                                  color: EstilosAdmin.turquesa,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11,
                                ),
                                unselectedIconTheme: const IconThemeData(
                                  color: EstilosAdmin.textoSecundario,
                                ),
                                unselectedLabelTextStyle: const TextStyle(
                                  color: EstilosAdmin.textoSecundario,
                                  fontSize: 11,
                                ),
                                leading: Padding(
                                  padding: const EdgeInsets.only(
                                    top: 10,
                                    bottom: 8,
                                  ),
                                  child: Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color: EstilosAdmin.turquesa,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Icon(
                                      Icons.volunteer_activism_rounded,
                                      color: Colors.white,
                                      size: 20,
                                    ),
                                  ),
                                ),
                                trailing: Padding(
                                  padding: const EdgeInsets.only(
                                    top: 12,
                                    bottom: 12,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: 'Volver a Helpi',
                                        icon: const Icon(
                                          Icons.arrow_back_rounded,
                                          color: EstilosAdmin.azulMarino,
                                        ),
                                        onPressed: widget.alVolverAHelpi,
                                      ),
                                      IconButton(
                                        tooltip: 'Cerrar sesión',
                                        icon: const Icon(
                                          Icons.logout_rounded,
                                          color: EstilosAdmin.rojo,
                                        ),
                                        onPressed: widget.alCerrarSesion,
                                      ),
                                    ],
                                  ),
                                ),
                                onDestinationSelected: (indice) => widget
                                    .alCambiarSeccion(
                                      SeccionAdmin.values[indice],
                                    ),
                                destinations: [
                                  for (final s in SeccionAdmin.values)
                                    NavigationRailDestination(
                                      icon: Icon(s.icono),
                                      selectedIcon: Icon(s.iconoActivo),
                                      label: Text(s.titulo),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        BarraSuperiorAdmin(
                          titulo: widget.seccionActual.titulo,
                          nombreAdmin: widget.nombreAdmin,
                          fotoAdminUrl: widget.fotoAdminUrl,
                          alActualizar: widget.alActualizar,
                        ),
                        Expanded(child: areaContenido),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        // Escritorio (>= 1024 px)
        return Scaffold(
          key: _claveScaffold,
          backgroundColor: EstilosAdmin.fondoGeneral,
          body: Row(
            children: [
              MenuAdmin(
                key: const Key('admin_menu_escritorio'),
                seleccionada: widget.seccionActual,
                nombreAdmin: widget.nombreAdmin,
                fotoAdminUrl: widget.fotoAdminUrl,
                colapsado: _colapsadoEscritorio,
                alAlternarColapso: () => setState(
                  () => _colapsadoEscritorio = !_colapsadoEscritorio,
                ),
                alSeleccionar: widget.alCambiarSeccion,
                alVolverAHelpi: widget.alVolverAHelpi,
                alCerrarSesion: widget.alCerrarSesion,
              ),
              Expanded(
                child: Column(
                  children: [
                    BarraSuperiorAdmin(
                      titulo: widget.seccionActual.titulo,
                      nombreAdmin: widget.nombreAdmin,
                      fotoAdminUrl: widget.fotoAdminUrl,
                      alActualizar: widget.alActualizar,
                    ),
                    Expanded(child: areaContenido),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

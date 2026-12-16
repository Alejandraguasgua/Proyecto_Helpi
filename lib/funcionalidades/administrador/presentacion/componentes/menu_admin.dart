import 'package:flutter/material.dart';

import 'estilos_admin.dart';

/// Apartados principales del panel administrativo de Helpi.
enum SeccionAdmin {
  dashboard(
    titulo: 'Dashboard',
    icono: Icons.dashboard_outlined,
    iconoActivo: Icons.dashboard_rounded,
  ),
  usuarios(
    titulo: 'Usuarios',
    icono: Icons.people_outline_rounded,
    iconoActivo: Icons.people_rounded,
  ),
  verificaciones(
    titulo: 'Verificaciones',
    icono: Icons.verified_user_outlined,
    iconoActivo: Icons.verified_user_rounded,
  ),
  solicitudes(
    titulo: 'Solicitudes',
    icono: Icons.work_outline_rounded,
    iconoActivo: Icons.work_rounded,
  ),
  reportes(
    titulo: 'Reportes',
    icono: Icons.flag_outlined,
    iconoActivo: Icons.flag_rounded,
  ),
  soporte(
    titulo: 'Soporte',
    icono: Icons.support_agent_outlined,
    iconoActivo: Icons.support_agent_rounded,
  ),
  historial(
    titulo: 'Historial',
    icono: Icons.history_rounded,
    iconoActivo: Icons.history_rounded,
  ),
  configuracion(
    titulo: 'Configuración',
    icono: Icons.settings_outlined,
    iconoActivo: Icons.settings_rounded,
  );

  const SeccionAdmin({
    required this.titulo,
    required this.icono,
    required this.iconoActivo,
  });

  final String titulo;
  final IconData icono;
  final IconData iconoActivo;
}

/// Menú lateral administrativo reutilizado tanto en escritorio (fijo o colapsable)
/// como dentro del Drawer en celular.
class MenuAdmin extends StatelessWidget {
  const MenuAdmin({
    super.key,
    required this.seleccionada,
    required this.alSeleccionar,
    required this.alVolverAHelpi,
    required this.alCerrarSesion,
    this.nombreAdmin,
    this.fotoAdminUrl,
    this.colapsado = false,
    this.alAlternarColapso,
  });

  final SeccionAdmin seleccionada;
  final ValueChanged<SeccionAdmin> alSeleccionar;
  final VoidCallback alVolverAHelpi;
  final VoidCallback alCerrarSesion;
  final String? nombreAdmin;
  final String? fotoAdminUrl;
  final bool colapsado;
  final VoidCallback? alAlternarColapso;

  Widget _avatarAdmin({double radio = 16}) {
    final url = (fotoAdminUrl ?? '').trim();
    if (url.isNotEmpty) {
      return CircleAvatar(
        radius: radio,
        backgroundColor: EstilosAdmin.turquesaPastel,
        backgroundImage: NetworkImage(url),
      );
    }
    final inicial = (nombreAdmin ?? '').trim().isNotEmpty
        ? nombreAdmin!.trim()[0].toUpperCase()
        : 'A';
    return CircleAvatar(
      radius: radio,
      backgroundColor: EstilosAdmin.turquesaPastel,
      child: Text(
        inicial,
        style: const TextStyle(
          color: EstilosAdmin.turquesa,
          fontWeight: FontWeight.w800,
          fontSize: 13,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nombre = (nombreAdmin ?? '').trim();

    return Container(
      width: colapsado ? 76 : 252,
      decoration: const BoxDecoration(
        color: EstilosAdmin.tarjeta,
        border: Border(right: BorderSide(color: EstilosAdmin.bordeSuave)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            // Cabecera de marca e identidad administrativa
            Padding(
              padding: EdgeInsets.fromLTRB(
                colapsado ? 12 : 18,
                16,
                colapsado ? 12 : 12,
                12,
              ),
              child: Row(
                children: [
                  Container(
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
                  if (!colapsado) ...[
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Helpi',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: EstilosAdmin.azulMarino,
                              height: 1.1,
                            ),
                          ),
                          Text(
                            'Administración',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: EstilosAdmin.turquesa,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (alAlternarColapso != null && !colapsado)
                    IconButton(
                      tooltip: 'Colapsar menú',
                      icon: const Icon(
                        Icons.chevron_left_rounded,
                        color: EstilosAdmin.textoSecundario,
                      ),
                      onPressed: alAlternarColapso,
                    ),
                ],
              ),
            ),
            if (alAlternarColapso != null && colapsado)
              IconButton(
                tooltip: 'Expandir menú',
                icon: const Icon(
                  Icons.chevron_right_rounded,
                  color: EstilosAdmin.textoSecundario,
                ),
                onPressed: alAlternarColapso,
              ),
            if (!colapsado)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: EstilosAdmin.fondoGeneral,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: EstilosAdmin.bordeSuave),
                  ),
                  child: Row(
                    children: [
                      _avatarAdmin(radio: 14),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              nombre.isNotEmpty ? nombre : 'Administrador',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: EstilosAdmin.azulMarino,
                              ),
                            ),
                            const Text(
                              'Administrador',
                              style: TextStyle(
                                fontSize: 11,
                                color: EstilosAdmin.textoSecundario,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const Divider(height: 1, color: EstilosAdmin.bordeSuave),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                children: [
                  for (final seccion in SeccionAdmin.values)
                    _ElementoMenuAdmin(
                      seccion: seccion,
                      activo: seccion == seleccionada,
                      colapsado: colapsado,
                      alPulsar: () => alSeleccionar(seccion),
                    ),
                ],
              ),
            ),
            const Divider(height: 1, color: EstilosAdmin.bordeSuave),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _AccionInferiorMenu(
                    icono: Icons.arrow_back_rounded,
                    etiqueta: 'Volver a Helpi',
                    colapsado: colapsado,
                    color: EstilosAdmin.azulMarino,
                    alPulsar: alVolverAHelpi,
                  ),
                  const SizedBox(height: 4),
                  _AccionInferiorMenu(
                    icono: Icons.logout_rounded,
                    etiqueta: 'Cerrar sesión',
                    colapsado: colapsado,
                    color: EstilosAdmin.rojo,
                    alPulsar: alCerrarSesion,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ElementoMenuAdmin extends StatelessWidget {
  const _ElementoMenuAdmin({
    required this.seccion,
    required this.activo,
    required this.colapsado,
    required this.alPulsar,
  });

  final SeccionAdmin seccion;
  final bool activo;
  final bool colapsado;
  final VoidCallback alPulsar;

  @override
  Widget build(BuildContext context) {
    final contenido = InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: alPulsar,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: colapsado ? 0 : 12,
          vertical: 11,
        ),
        decoration: BoxDecoration(
          color: activo ? EstilosAdmin.turquesaPastel : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: colapsado
              ? MainAxisAlignment.center
              : MainAxisAlignment.start,
          children: [
            Icon(
              activo ? seccion.iconoActivo : seccion.icono,
              size: 20,
              color: activo
                  ? EstilosAdmin.turquesa
                  : EstilosAdmin.textoSecundario,
            ),
            if (!colapsado) ...[
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  seccion.titulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: activo ? FontWeight.w700 : FontWeight.w500,
                    color: activo
                        ? EstilosAdmin.turquesa
                        : EstilosAdmin.textoPrincipal,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: colapsado
          ? Tooltip(message: seccion.titulo, child: contenido)
          : contenido,
    );
  }
}

class _AccionInferiorMenu extends StatelessWidget {
  const _AccionInferiorMenu({
    required this.icono,
    required this.etiqueta,
    required this.colapsado,
    required this.color,
    required this.alPulsar,
  });

  final IconData icono;
  final String etiqueta;
  final bool colapsado;
  final Color color;
  final VoidCallback alPulsar;

  @override
  Widget build(BuildContext context) {
    final boton = InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: alPulsar,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: colapsado ? 0 : 12,
          vertical: 10,
        ),
        child: Row(
          mainAxisAlignment: colapsado
              ? MainAxisAlignment.center
              : MainAxisAlignment.start,
          children: [
            Icon(icono, size: 19, color: color),
            if (!colapsado) ...[
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  etiqueta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );

    return colapsado ? Tooltip(message: etiqueta, child: boton) : boton;
  }
}

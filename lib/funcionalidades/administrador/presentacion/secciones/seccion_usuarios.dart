import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../nucleo/componentes/componentes_helpi.dart';
import '../../../billetera/datos/estado_saldo.dart';
import '../../datos/repositorio_admin.dart';
import '../componentes/dialogos_admin.dart';
import '../componentes/estilos_admin.dart';
import '../componentes/etiqueta_estado.dart';

/// Sección Usuarios unificada: agrupa Solicitantes y Prestadores con
/// selector interno, filtros específicos por vista, tabla adaptable en escritorio
/// y tarjetas compactas en móvil, conservando todas las acciones existentes.
class SeccionUsuarios extends StatefulWidget {
  const SeccionUsuarios({super.key, required this.repo});

  final RepositorioAdmin repo;

  @override
  State<SeccionUsuarios> createState() => _EstadoSeccionUsuarios();
}

class _EstadoSeccionUsuarios extends State<SeccionUsuarios> {
  late final Stream<List<Map<String, dynamic>>> _flujo = widget.repo.usuarios();
  final _controladorBusqueda = TextEditingController();

  bool _verPrestadores = false;
  String _texto = '';
  String _filtro = 'Todos';

  List<String> get _filtros => _verPrestadores
      ? const ['Todos', 'Suspendidos', 'Con reportes', 'Administradores']
      : const [
          'Todos',
          'Quieren ser proveedor',
          'Rechazados',
          'Suspendidos',
          'Con reportes',
          'Administradores',
        ];

  @override
  void dispose() {
    _controladorBusqueda.dispose();
    super.dispose();
  }

  void _cambiarVista(bool prestadores) {
    if (_verPrestadores == prestadores) return;
    setState(() {
      _verPrestadores = prestadores;
      if (!_filtros.contains(_filtro)) {
        _filtro = 'Todos';
      }
    });
  }

  bool _pasaFiltro(Map<String, dynamic> u) {
    if (RepositorioAdmin.esProveedor(u) != _verPrestadores) return false;

    switch (_filtro) {
      case 'Quieren ser proveedor':
        return u['estadoProveedor'] == 'pendiente';
      case 'Rechazados':
        return u['estadoProveedor'] == 'rechazado' ||
            u['estadoProveedor'] == 'revocado';
      case 'Suspendidos':
        return RepositorioAdmin.estaSuspendido(u);
      case 'Con reportes':
        return ((u['reportesActivos'] as num?) ?? 0) > 0;
      case 'Administradores':
        return u['esAdmin'] == true;
      default:
        return true;
    }
  }

  void _abrirDetalle(Map<String, dynamic> usuario) {
    final ancho = MediaQuery.sizeOf(context).width;
    if (ancho >= 800) {
      showDialog<void>(
        context: context,
        builder: (_) => Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620, maxHeight: 760),
            child: DetalleUsuarioAdmin(repo: widget.repo, usuario: usuario),
          ),
        ),
      );
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: EstilosAdmin.tarjeta,
      builder: (_) => DetalleUsuarioAdmin(repo: widget.repo, usuario: usuario),
    );
  }

  Widget _avatarUsuario(Map<String, dynamic> u, {required bool suspendido}) {
    final fotoUrl = (u['fotoUrl'] ?? '').toString().trim();
    if (fotoUrl.isNotEmpty) {
      return CircleAvatar(
        radius: 19,
        backgroundColor: EstilosAdmin.turquesaPastel,
        backgroundImage: NetworkImage(fotoUrl),
      );
    }
    return CircleAvatar(
      radius: 19,
      backgroundColor: suspendido
          ? EstilosAdmin.rojoPastel
          : EstilosAdmin.turquesaPastel,
      child: Icon(
        suspendido
            ? Icons.block_rounded
            : u['rol'] == 'prestador'
            ? Icons.volunteer_activism_outlined
            : Icons.person_outline_rounded,
        size: 19,
        color: suspendido ? EstilosAdmin.rojo : EstilosAdmin.turquesa,
      ),
    );
  }

  EtiquetaEstado _etiquetaVerificacion(Map<String, dynamic> u) {
    switch (u['estadoProveedor']) {
      case 'aprobado':
        return EtiquetaEstado.activo('Verificado', icono: Icons.verified);
      case 'pendiente':
        return EtiquetaEstado.pendiente('En revisión');
      case 'rechazado':
        return EtiquetaEstado.peligro('Rechazado');
      case 'revocado':
        return EtiquetaEstado.peligro('Revocado');
      default:
        return EtiquetaEstado.inactivo('Sin solicitud');
    }
  }

  Widget _menuAccionesRapidas(Map<String, dynamic> u) {
    final uid = '${u['uid'] ?? ''}';
    final nombre = nombreUsuarioAdmin(u);
    final suspendido = RepositorioAdmin.estaSuspendido(u);
    final esYo = uid == widget.repo.uidActual;
    final acciones = AccionesUsuarioAdmin(widget.repo);

    return PopupMenuButton<String>(
      tooltip: 'Acciones',
      onSelected: (opcion) async {
        switch (opcion) {
          case 'detalle':
            _abrirDetalle(u);
          case 'alerta':
            await acciones.advertir(context, uid, nombre);
          case 'suspender':
            await acciones.suspender(context, uid, nombre);
          case 'reactivar':
            await acciones.reactivar(context, uid, nombre);
          case 'copiar':
            await Clipboard.setData(ClipboardData(text: uid));
            if (mounted) aviso(context, 'UID copiado.');
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: 'detalle',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.visibility_outlined),
            title: Text('Ver detalles y saldo'),
          ),
        ),
        if (!esYo) ...[
          const PopupMenuItem(
            value: 'alerta',
            child: ListTile(
              dense: true,
              leading: Icon(Icons.campaign_outlined),
              title: Text('Enviar alerta'),
            ),
          ),
          if (suspendido)
            const PopupMenuItem(
              value: 'reactivar',
              child: ListTile(
                dense: true,
                leading: Icon(Icons.lock_open, color: EstilosAdmin.verde),
                title: Text('Reactivar cuenta'),
              ),
            )
          else
            const PopupMenuItem(
              value: 'suspender',
              child: ListTile(
                dense: true,
                leading: Icon(Icons.block, color: EstilosAdmin.rojo),
                title: Text('Suspender'),
              ),
            ),
        ],
        const PopupMenuItem(
          value: 'copiar',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.copy, size: 18),
            title: Text('Copiar UID'),
          ),
        ),
      ],
    );
  }

  Widget _tablaEscritorio(List<Map<String, dynamic>> lista) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: TarjetaAdmin(
        padding: EdgeInsets.zero,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowColor: WidgetStateProperty.all(EstilosAdmin.fondoGeneral),
            dataRowMinHeight: 56,
            dataRowMaxHeight: 68,
            columnSpacing: 20,
            columns: const [
              DataColumn(label: Text('Usuario')),
              DataColumn(label: Text('Rol')),
              DataColumn(label: Text('Ciudad')),
              DataColumn(label: Text('Estado')),
              DataColumn(label: Text('Verificación')),
              DataColumn(label: Text('Reportes')),
              DataColumn(label: Text('Acciones')),
            ],
            rows: [
              for (final u in lista)
                DataRow(
                  cells: [
                    DataCell(
                      InkWell(
                        onTap: () => _abrirDetalle(u),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _avatarUsuario(
                              u,
                              suspendido: RepositorioAdmin.estaSuspendido(u),
                            ),
                            const SizedBox(width: 10),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 210),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    nombreUsuarioAdmin(u),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: EstilosAdmin.azulMarino,
                                    ),
                                  ),
                                  Text(
                                    '${u['correo'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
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
                    DataCell(
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          EtiquetaEstado.turquesa(
                            u['rol'] == 'prestador'
                                ? 'Prestador'
                                : 'Solicitante',
                          ),
                          if (u['esAdmin'] == true)
                            EtiquetaEstado.enProceso('Admin'),
                        ],
                      ),
                    ),
                    DataCell(Text('${u['ciudad'] ?? '—'}')),
                    DataCell(
                      RepositorioAdmin.estaSuspendido(u)
                          ? EtiquetaEstado.peligro('Suspendido')
                          : EtiquetaEstado.activo('Activo'),
                    ),
                    DataCell(_etiquetaVerificacion(u)),
                    DataCell(
                      (((u['reportesActivos'] as num?)?.toInt() ?? 0) > 0)
                          ? EtiquetaEstado.pendiente(
                              '${(u['reportesActivos'] as num).toInt()}',
                              icono: Icons.flag_outlined,
                            )
                          : const Text(
                              '0',
                              style: TextStyle(
                                color: EstilosAdmin.textoSecundario,
                              ),
                            ),
                    ),
                    DataCell(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: () => _abrirDetalle(u),
                            child: const Text('Detalles'),
                          ),
                          _menuAccionesRapidas(u),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tarjetasMovil(List<Map<String, dynamic>> lista, double ancho) {
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(
        ancho >= 600 ? 20 : 14,
        0,
        ancho >= 600 ? 20 : 14,
        24,
      ),
      itemCount: lista.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final u = lista[i];
        final suspendido = RepositorioAdmin.estaSuspendido(u);
        final suspension = textoSuspensionAdmin(u);
        final reportes = (u['reportesActivos'] as num?)?.toInt() ?? 0;

        return InkWell(
          borderRadius: BorderRadius.circular(EstilosAdmin.radioTarjeta),
          onTap: () => _abrirDetalle(u),
          child: TarjetaAdmin(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _avatarUsuario(u, suspendido: suspendido),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nombreUsuarioAdmin(u),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: EstilosAdmin.azulMarino,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${u['correo'] ?? ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: EstilosAdmin.textoSecundario,
                        ),
                      ),
                      if ('${u['ciudad'] ?? ''}'.trim().isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          _verPrestadores && u['categorias'] is List
                              ? '${(u['categorias'] as List).join(', ')} · ${u['ciudad'] ?? ''}'
                              : '${u['ciudad'] ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: EstilosAdmin.textoSecundario,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (suspension != null)
                            EtiquetaEstado.peligro(suspension)
                          else
                            EtiquetaEstado.activo('Activo'),
                          EtiquetaEstado.turquesa(
                            u['rol'] == 'prestador'
                                ? 'Prestador'
                                : 'Solicitante',
                          ),
                          if (u['estadoProveedor'] == 'pendiente')
                            EtiquetaEstado.pendiente('Por verificar'),
                          if (reportes > 0)
                            EtiquetaEstado.pendiente('$reportes reporte(s)'),
                          if (u['esAdmin'] == true)
                            EtiquetaEstado.enProceso('Admin'),
                        ],
                      ),
                    ],
                  ),
                ),
                _menuAccionesRapidas(u),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, restricciones) {
        final ancho = restricciones.maxWidth;
        final esEscritorio = ancho >= 1024;
        final padH = ancho >= 1024
            ? 24.0
            : ancho >= 600
            ? 20.0
            : 14.0;

        return Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(padH, 16, padH, 8),
              child: Wrap(
                spacing: 12,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  SegmentedButton<bool>(
                    key: const Key('admin_selector_tipo_usuario'),
                    segments: const [
                      ButtonSegment(
                        value: false,
                        label: Text('Solicitantes'),
                        icon: Icon(Icons.person_outline_rounded, size: 18),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text('Prestadores'),
                        icon: Icon(
                          Icons.volunteer_activism_outlined,
                          size: 18,
                        ),
                      ),
                    ],
                    selected: {_verPrestadores},
                    onSelectionChanged: (valor) => _cambiarVista(valor.first),
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: esEscritorio ? 380 : double.infinity,
                    ),
                    child: TextField(
                      key: const Key('admin_busqueda_usuarios'),
                      controller: _controladorBusqueda,
                      decoration: InputDecoration(
                        hintText: 'Buscar por nombre, correo, teléfono o ciudad',
                        prefixIcon: const Icon(Icons.search),
                        isDense: true,
                        filled: true,
                        fillColor: EstilosAdmin.tarjeta,
                        suffixIcon: _texto.isNotEmpty
                            ? IconButton(
                                tooltip: 'Limpiar búsqueda',
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () {
                                  _controladorBusqueda.clear();
                                  setState(() => _texto = '');
                                },
                              )
                            : null,
                      ),
                      onChanged: (valor) =>
                          setState(() => _texto = valor.trim().toLowerCase()),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: double.infinity,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: padH, vertical: 6),
                child: Row(
                  children: [
                    for (final filtro in _filtros)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(filtro),
                          selected: _filtro == filtro,
                          selectedColor: EstilosAdmin.turquesaPastel,
                          onSelected: (_) => setState(() => _filtro = filtro),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: StreamBuilder<List<Map<String, dynamic>>>(
                stream: _flujo,
                builder: (context, instantanea) {
                  if (instantanea.hasError) {
                    return const EstadoVacioAdmin(
                      icono: Icons.cloud_off_outlined,
                      titulo: 'No se pudieron cargar los usuarios',
                      descripcion:
                          'Verifica tu conexión y permisos en Firestore.',
                    );
                  }
                  if (!instantanea.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final lista = instantanea.data!.where((u) {
                    final contenido =
                        '${u['nombre']} ${u['correo']} ${u['telefono']} ${u['ciudad']}'
                            .toLowerCase();
                    return contenido.contains(_texto) && _pasaFiltro(u);
                  }).toList()
                    ..sort(
                      (a, b) => nombreUsuarioAdmin(a)
                          .toLowerCase()
                          .compareTo(nombreUsuarioAdmin(b).toLowerCase()),
                    );

                  if (lista.isEmpty) {
                    return EstadoVacioAdmin(
                      icono: Icons.people_outline_rounded,
                      titulo: _verPrestadores
                          ? 'No hay prestadores con este filtro.'
                          : 'No hay solicitantes con este filtro.',
                      descripcion:
                          'Prueba con otro término de búsqueda o cambia el filtro activo.',
                    );
                  }

                  return esEscritorio
                      ? _tablaEscritorio(lista)
                      : _tarjetasMovil(lista, ancho);
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Ficha detallada del usuario con todas las acciones administrativas y zona peligrosa diferenciada.
class DetalleUsuarioAdmin extends StatelessWidget {
  const DetalleUsuarioAdmin({
    super.key,
    required this.repo,
    required this.usuario,
  });

  final RepositorioAdmin repo;
  final Map<String, dynamic> usuario;

  Widget _fila(String etiqueta, String valor) {
    if (valor.trim().isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 132,
            child: Text(
              etiqueta,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: EstilosAdmin.textoSecundario,
                fontSize: 13,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              valor,
              style: const TextStyle(
                color: EstilosAdmin.textoPrincipal,
                fontSize: 13.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _hacer(
    BuildContext context,
    Future<bool> Function(BuildContext) accion,
  ) async {
    final navegador = Navigator.of(context);
    final hecho = await accion(context);
    if (hecho) navegador.pop();
  }

  @override
  Widget build(BuildContext context) {
    final uid = '${usuario['uid'] ?? ''}';
    final nombre = nombreUsuarioAdmin(usuario);
    final suspendido = RepositorioAdmin.estaSuspendido(usuario);
    final hasta = RepositorioAdmin.suspendidoHasta(usuario);
    final esAdmin = usuario['esAdmin'] == true;
    final esYo = uid == repo.uidActual;
    final acciones = AccionesUsuarioAdmin(repo);

    final categorias = usuario['categorias'];
    final promedio = usuario['promedio'];
    final total = (usuario['totalCalificaciones'] as num?)?.toInt() ?? 0;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          22,
          12,
          22,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    nombre,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: EstilosAdmin.azulMarino,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Cerrar',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (suspendido)
                  EtiquetaEstado.peligro(textoSuspensionAdmin(usuario)!)
                else
                  EtiquetaEstado.activo('Activo'),
                if (esAdmin) EtiquetaEstado.enProceso('Admin'),
                if (esYo) EtiquetaEstado.turquesa('Tú'),
              ],
            ),
            const SizedBox(height: 16),
            _fila('Correo', '${usuario['correo'] ?? ''}'),
            _fila('Teléfono', '${usuario['telefono'] ?? ''}'),
            _fila('Rol', '${usuario['rol'] ?? ''}'),
            _fila(
              'Ubicación',
              [usuario['ciudad'], usuario['sector']]
                  .where((v) => v != null && '$v'.trim().isNotEmpty)
                  .join(' · '),
            ),
            _fila(
              'Categorías',
              categorias is List ? categorias.join(', ') : '${categorias ?? ''}',
            ),
            _fila(
              'Calificación',
              promedio is num
                  ? '${promedio.toStringAsFixed(1)} ★ ($total reseña(s))'
                  : 'Sin calificaciones',
            ),
            _fila('Reportes activos', '${usuario['reportesActivos'] ?? 0}'),
            _fila('Proveedor', switch (usuario['estadoProveedor']) {
              'aprobado' => 'Verificado ✓',
              'pendiente' => 'Solicitud en revisión',
              'rechazado' => 'Solicitud rechazada',
              'revocado' => 'Verificación retirada',
              _ => 'No lo ha solicitado',
            }),
            _fila(
              'Términos aceptados',
              formatoFechaAdmin(
                (usuario['terminosAceptados'] is Map)
                    ? (usuario['terminosAceptados'] as Map)['fechaAceptacion']
                    : null,
              ),
            ),
            if (suspendido) ...[
              _fila(
                'Suspendido hasta',
                hasta == null ? 'Indefinido' : formatoFechaAdmin(hasta),
              ),
              _fila('Motivo', '${usuario['motivoSuspension'] ?? ''}'),
              _fila('Suspendido el', formatoFechaAdmin(usuario['suspendidoEn'])),
            ],
            _fila('UID', uid),
            const SizedBox(height: 14),
            _SaldoUsuarioAdmin(repo: repo, uid: uid, nombre: nombre),
            const SizedBox(height: 18),
            const Divider(color: EstilosAdmin.bordeSuave),
            const SizedBox(height: 12),
            if (esYo)
              const Text(
                'Esta es tu cuenta: no puedes suspenderte ni quitarte el permiso.',
                style: TextStyle(
                  fontSize: 13,
                  color: EstilosAdmin.textoSecundario,
                ),
              )
            else ...[
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  if (suspendido)
                    FilledButton.icon(
                      onPressed: () => _hacer(
                        context,
                        (c) => acciones.reactivar(c, uid, nombre),
                      ),
                      icon: const Icon(Icons.lock_open, size: 18),
                      label: const Text('Reactivar cuenta'),
                    )
                  else
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: EstilosAdmin.naranja,
                      ),
                      onPressed: () => _hacer(
                        context,
                        (c) => acciones.suspender(c, uid, nombre),
                      ),
                      icon: const Icon(Icons.block, size: 18),
                      label: const Text('Suspender'),
                    ),
                  if (suspendido)
                    OutlinedButton.icon(
                      onPressed: () => _hacer(
                        context,
                        (c) => acciones.suspender(c, uid, nombre),
                      ),
                      icon: const Icon(Icons.schedule, size: 18),
                      label: const Text('Cambiar duración'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => _hacer(
                      context,
                      (c) => acciones.advertir(c, uid, nombre),
                    ),
                    icon: const Icon(Icons.campaign_outlined, size: 18),
                    label: const Text('Enviar alerta'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _hacer(
                      context,
                      (c) => acciones.cambiarAdmin(
                        c,
                        uid,
                        nombre,
                        darPermiso: !esAdmin,
                      ),
                    ),
                    icon: Icon(
                      esAdmin
                          ? Icons.remove_moderator_outlined
                          : Icons.admin_panel_settings_outlined,
                      size: 18,
                    ),
                    label: Text(
                      esAdmin
                          ? 'Quitar permiso de administrador'
                          : 'Dar permiso de administrador',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              // Zona peligrosa diferenciada
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: EstilosAdmin.rojoPastel.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: EstilosAdmin.rojo.withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Operaciones sensibles',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: EstilosAdmin.rojoOscuro,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (RepositorioAdmin.esProveedor(usuario)) ...[
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: EstilosAdmin.rojo,
                          side: const BorderSide(color: EstilosAdmin.rojo),
                        ),
                        onPressed: () => _hacer(
                          context,
                          (c) => acciones.revocarProveedor(c, uid, nombre),
                        ),
                        icon: const Icon(Icons.gpp_bad_outlined, size: 18),
                        label: const Text('Quitar verificación de proveedor'),
                      ),
                      const SizedBox(height: 8),
                    ],
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: EstilosAdmin.rojoOscuro,
                      ),
                      onPressed: () => _hacer(
                        context,
                        (c) => acciones.eliminarUsuario(c, uid, nombre),
                      ),
                      icon: const Icon(Icons.delete_forever, size: 18),
                      label: const Text('Eliminar usuario y todos sus datos'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: uid));
                  aviso(context, 'UID copiado.');
                },
                icon: const Icon(Icons.copy, size: 18),
                label: const Text('Copiar UID'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SaldoUsuarioAdmin extends StatefulWidget {
  const _SaldoUsuarioAdmin({
    required this.repo,
    required this.uid,
    required this.nombre,
  });

  final RepositorioAdmin repo;
  final String uid;
  final String nombre;

  @override
  State<_SaldoUsuarioAdmin> createState() => _EstadoSaldoUsuarioAdmin();
}

class _EstadoSaldoUsuarioAdmin extends State<_SaldoUsuarioAdmin> {
  late Future<Map<String, dynamic>> _futuro = widget.repo.billeteraDe(
    widget.uid,
  );

  Future<void> _ajustar() async {
    final controladorMonto = TextEditingController();
    final controladorMotivo = TextEditingController();
    var sumar = true;

    final resultado = await showDialog<(int, String)>(
      context: context,
      builder: (dialogo) => StatefulBuilder(
        builder: (dialogo, actualizar) {
          final dolares = double.tryParse(
            controladorMonto.text.trim().replaceAll(',', '.'),
          );
          final centavos = dolares == null ? 0 : (dolares * 100).round();
          final valido =
              centavos > 0 &&
              centavos <= 100000 &&
              controladorMotivo.text.trim().length >= 3;

          return AlertDialog(
            title: Text('Ajustar saldo de ${widget.nombre}'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(
                          value: true,
                          label: Text('Sumar'),
                          icon: Icon(Icons.add),
                        ),
                        ButtonSegment(
                          value: false,
                          label: Text('Restar'),
                          icon: Icon(Icons.remove),
                        ),
                      ],
                      selected: {sumar},
                      onSelectionChanged: (valor) =>
                          actualizar(() => sumar = valor.first),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: controladorMonto,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Monto',
                        prefixText: '\$ ',
                      ),
                      onChanged: (_) => actualizar(() {}),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: controladorMotivo,
                      maxLength: 200,
                      decoration: const InputDecoration(
                        labelText: 'Motivo',
                        hintText: 'Ej. Saldo de cortesía para pruebas',
                      ),
                      onChanged: (_) => actualizar(() {}),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogo),
                child: const Text('Volver'),
              ),
              FilledButton(
                onPressed: valido
                    ? () => Navigator.pop(dialogo, (
                        sumar ? centavos : -centavos,
                        controladorMotivo.text.trim(),
                      ))
                    : null,
                child: const Text('Guardar'),
              ),
            ],
          );
        },
      ),
    );

    if (resultado == null || !mounted) return;

    try {
      await widget.repo.ajustarSaldo(widget.uid, resultado.$1, resultado.$2);
      EstadoSaldoHelpi.instancia.notificarCambio();
      if (!mounted) return;
      aviso(context, 'Saldo actualizado.');
      setState(() => _futuro = widget.repo.billeteraDe(widget.uid));
    } catch (error) {
      if (mounted) aviso(context, mensajeErrorAdmin(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    return TarjetaAdmin(
      color: EstilosAdmin.turquesaPastel,
      colorBorde: EstilosAdmin.turquesa.withValues(alpha: 0.2),
      padding: const EdgeInsets.all(14),
      child: FutureBuilder<Map<String, dynamic>>(
        future: _futuro,
        builder: (context, instantanea) {
          final datos = instantanea.data;

          return Row(
            children: [
              const Icon(
                Icons.account_balance_wallet_outlined,
                color: EstilosAdmin.turquesa,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: instantanea.connectionState != ConnectionState.done
                    ? const Text('Cargando saldo…')
                    : instantanea.hasError || datos == null
                    ? const Text('No se pudo cargar el saldo.')
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Saldo: ${formatoDolaresAdmin(datos['disponibleCentavos'])}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: EstilosAdmin.azulMarino,
                            ),
                          ),
                          Text(
                            'Retenido: ${formatoDolaresAdmin(datos['retenidoCentavos'])} · '
                            'Comisiones pagadas: ${formatoDolaresAdmin(datos['totalComisionesCentavos'])}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: EstilosAdmin.textoSecundario,
                            ),
                          ),
                        ],
                      ),
              ),
              TextButton(onPressed: _ajustar, child: const Text('Ajustar')),
            ],
          );
        },
      ),
    );
  }
}

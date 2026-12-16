import 'package:flutter/material.dart';

import '../../../../nucleo/componentes/componentes_helpi.dart';
import '../../datos/repositorio_admin.dart';
import '../componentes/dialogos_admin.dart';
import '../componentes/estilos_admin.dart';
import '../componentes/etiqueta_estado.dart';

/// Sección Solicitudes: tabla adaptable en escritorio y tarjetas compactas en móvil,
/// diferenciando visualmente Retirar (Cancelada) de Eliminar definitivamente.
class SeccionSolicitudes extends StatefulWidget {
  const SeccionSolicitudes({super.key, required this.repo});

  final RepositorioAdmin repo;

  @override
  State<SeccionSolicitudes> createState() => _EstadoSeccionSolicitudes();
}

class _EstadoSeccionSolicitudes extends State<SeccionSolicitudes> {
  static const _estados = [
    'Todas',
    'Publicada',
    'Aceptada',
    'En Proceso',
    'Completada',
    'Cancelada',
  ];

  late final Stream<List<Map<String, dynamic>>> _flujo =
      widget.repo.solicitudes();
  final _controladorBusqueda = TextEditingController();

  String _estado = 'Todas';
  String _texto = '';

  @override
  void dispose() {
    _controladorBusqueda.dispose();
    super.dispose();
  }

  Future<void> _retirar(Map<String, dynamic> solicitud) async {
    final ok = await confirmarAccionAdmin(
      context,
      titulo: 'Retirar solicitud',
      mensaje:
          '¿Retirar "${solicitud['titulo'] ?? 'esta solicitud'}"? '
          'Quedará como Cancelada y seguirá guardada.',
      accion: 'Retirar',
    );
    if (!ok) return;

    try {
      await widget.repo.retirarSolicitud(solicitud['id'] as String);
      if (mounted) aviso(context, 'Solicitud retirada (Cancelada).');
    } catch (error) {
      if (mounted) aviso(context, mensajeErrorAdmin(error));
    }
  }

  Future<void> _eliminar(Map<String, dynamic> solicitud) async {
    final titulo = '${solicitud['titulo'] ?? 'esta solicitud'}';

    final motivo = await pedirTextoAdmin(
      context,
      titulo: 'Eliminar definitivamente',
      descripcion:
          'Se borrará "$titulo" de la base de datos junto con sus '
          'calificaciones y notificaciones. Esta acción NO se puede deshacer.\n\n'
          'Los participantes recibirán un aviso.',
      etiqueta: 'Motivo (opcional)',
      accion: 'Eliminar',
      peligrosa: true,
    );
    if (motivo == null) return;

    try {
      await widget.repo.eliminarSolicitud(
        solicitud['id'] as String,
        motivo: motivo,
      );
      if (mounted) aviso(context, 'Solicitud eliminada de la base de datos.');
    } catch (error) {
      if (mounted) aviso(context, mensajeErrorAdmin(error));
    }
  }

  EtiquetaEstado _badgeEstado(String estado) {
    switch (estado) {
      case 'Completada':
        return EtiquetaEstado.activo('Completada');
      case 'Cancelada':
        return EtiquetaEstado.peligro('Cancelada');
      case 'En Proceso':
        return EtiquetaEstado.enProceso('En Proceso');
      case 'Aceptada':
        return EtiquetaEstado.pendiente('Aceptada');
      default:
        return EtiquetaEstado.turquesa(estado);
    }
  }

  Widget _menuAcciones(Map<String, dynamic> s, bool sePuedeRetirar) {
    return PopupMenuButton<String>(
      tooltip: 'Acciones',
      onSelected: (opcion) {
        if (opcion == 'retirar') _retirar(s);
        if (opcion == 'eliminar') _eliminar(s);
      },
      itemBuilder: (_) => [
        if (sePuedeRetirar)
          const PopupMenuItem(
            value: 'retirar',
            child: ListTile(
              dense: true,
              leading: Icon(Icons.block, color: EstilosAdmin.naranja),
              title: Text('Retirar solicitud'),
              subtitle: Text('Queda como Cancelada'),
            ),
          ),
        const PopupMenuItem(
          value: 'eliminar',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.delete_forever, color: EstilosAdmin.rojo),
            title: Text(
              'Eliminar definitivamente',
              style: TextStyle(color: EstilosAdmin.rojo),
            ),
            subtitle: Text('Se borra de la base de datos'),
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
            dataRowMaxHeight: 70,
            columnSpacing: 18,
            columns: const [
              DataColumn(label: Text('Título')),
              DataColumn(label: Text('Categoría')),
              DataColumn(label: Text('Solicitante / Prestador')),
              DataColumn(label: Text('Monto')),
              DataColumn(label: Text('Fecha')),
              DataColumn(label: Text('Estado')),
              DataColumn(label: Text('Acciones')),
            ],
            rows: [
              for (final s in lista) ...[
                DataRow(
                  cells: [
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 220),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${s['titulo'] ?? 'Solicitud'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: EstilosAdmin.azulMarino,
                              ),
                            ),
                            Text(
                              '${s['ciudad'] ?? ''} · ${s['sector'] ?? ''}',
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
                    ),
                    DataCell(Text('${s['categoria'] ?? '—'}')),
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 170),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Sol: ${s['solicitanteNombre'] ?? s['solicitanteUid'] ?? '—'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                            if ('${s['prestadorNombre'] ?? s['prestadorUid'] ?? ''}'
                                .trim()
                                .isNotEmpty)
                              Text(
                                'Prest: ${s['prestadorNombre'] ?? s['prestadorUid']}',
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
                    ),
                    DataCell(
                      Text(
                        formatoDolaresAdmin(s['montoCentavos']),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: EstilosAdmin.turquesa,
                        ),
                      ),
                    ),
                    DataCell(Text(formatoFechaAdmin(s['creada']))),
                    DataCell(
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          _badgeEstado('${s['estado'] ?? 'Publicada'}'),
                          if (s['retiradaPorAdmin'] == true)
                            EtiquetaEstado.inactivo('Retirada'),
                        ],
                      ),
                    ),
                    DataCell(
                      _menuAcciones(
                        s,
                        '${s['estado'] ?? 'Publicada'}' != 'Cancelada' &&
                            '${s['estado'] ?? 'Publicada'}' != 'Completada',
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _tarjetasMovil(List<Map<String, dynamic>> lista, double ancho) {
    final padH = ancho >= 600 ? 20.0 : 14.0;
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(padH, 0, padH, 24),
      itemCount: lista.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final s = lista[i];
        final estado = '${s['estado'] ?? 'Publicada'}';
        final sePuedeRetirar = estado != 'Cancelada' && estado != 'Completada';

        return TarjetaAdmin(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${s['titulo'] ?? 'Solicitud'}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: EstilosAdmin.azulMarino,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${s['categoria'] ?? ''} · ${s['ciudad'] ?? ''} · ${s['sector'] ?? ''}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: EstilosAdmin.textoSecundario,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _badgeEstado(estado),
                        Text(
                          formatoDolaresAdmin(s['montoCentavos']),
                          style: const TextStyle(
                            color: EstilosAdmin.turquesa,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (s['retiradaPorAdmin'] == true)
                          EtiquetaEstado.inactivo('Retirada por admin'),
                      ],
                    ),
                    if (formatoFechaAdmin(s['creada']).isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Creada: ${formatoFechaAdmin(s['creada'])}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: EstilosAdmin.textoSecundario,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              _menuAcciones(s, sePuedeRetirar),
            ],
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
              child: TextField(
                key: const Key('admin_busqueda_solicitudes'),
                controller: _controladorBusqueda,
                decoration: InputDecoration(
                  hintText: 'Buscar por título, categoría o ciudad',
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
            SizedBox(
              width: double.infinity,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: padH, vertical: 6),
                child: Row(
                  children: [
                    for (final estado in _estados)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(estado),
                          selected: _estado == estado,
                          selectedColor: EstilosAdmin.turquesaPastel,
                          onSelected: (_) => setState(() => _estado = estado),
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
                      titulo: 'No se pudieron cargar las solicitudes.',
                      descripcion:
                          'Revisa que existan en Firestore y las reglas.',
                    );
                  }
                  if (!instantanea.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final lista = instantanea.data!.where((s) {
                    final estado = s['estado'] ?? 'Publicada';
                    final contenido =
                        '${s['titulo']} ${s['categoria']} ${s['ciudad']} ${s['sector']}'
                            .toLowerCase();
                    return (_estado == 'Todas' || estado == _estado) &&
                        contenido.contains(_texto);
                  }).toList()
                    ..sort(
                      (a, b) =>
                          '${b['creada'] ?? ''}'.compareTo('${a['creada'] ?? ''}'),
                    );

                  if (lista.isEmpty) {
                    return const EstadoVacioAdmin(
                      icono: Icons.work_outline_rounded,
                      titulo: 'Sin solicitudes.',
                      descripcion:
                          'No hay solicitudes que coincidan con el filtro actual.',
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

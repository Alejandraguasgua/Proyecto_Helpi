import 'package:flutter/material.dart';

import '../../../../nucleo/componentes/componentes_helpi.dart';
import '../../datos/repositorio_admin.dart';
import '../componentes/dialogos_admin.dart';
import '../componentes/estilos_admin.dart';
import '../componentes/etiqueta_estado.dart';

/// Sección Reportes: filtros Abiertos/Resueltos/Descartados,
/// tabla en escritorio, tarjetas en celular y distinción visual para pendientes.
class SeccionReportes extends StatefulWidget {
  const SeccionReportes({super.key, required this.repo});

  final RepositorioAdmin repo;

  @override
  State<SeccionReportes> createState() => EstadoSeccionReportes();
}

class EstadoSeccionReportes extends State<SeccionReportes> {
  static const _estados = {
    'abierto': 'Abiertos',
    'resuelto': 'Resueltos',
    'descartado': 'Descartados',
  };

  String _estado = 'abierto';
  late Future<List<Map<String, dynamic>>> _futuro = widget.repo.reportes(
    estado: _estado,
  );

  void recargar() {
    setState(() => _futuro = widget.repo.reportes(estado: _estado));
  }

  Future<void> _atender(Map<String, dynamic> reporte, String estado) async {
    final nota = await pedirTextoAdmin(
      context,
      titulo: estado == 'resuelto'
          ? 'Marcar como resuelto'
          : 'Descartar reporte',
      descripcion: estado == 'resuelto'
          ? 'El reporte se cierra y se descuenta de los reportes activos del usuario.'
          : 'El reporte se considera sin fundamento y se descuenta de los reportes activos.',
      etiqueta: 'Nota interna (opcional)',
      accion: estado == 'resuelto' ? 'Resolver' : 'Descartar',
    );
    if (nota == null) return;

    try {
      await widget.repo.atenderReporte('${reporte['id']}', estado, nota: nota);
      if (!mounted) return;
      aviso(
        context,
        estado == 'resuelto' ? 'Reporte resuelto.' : 'Reporte descartado.',
      );
      recargar();
    } catch (error) {
      if (mounted) aviso(context, mensajeErrorAdmin(error));
    }
  }

  Future<void> _suspenderReportado(Map<String, dynamic> reporte) async {
    final uid = '${reporte['destinoUid'] ?? ''}';
    if (uid.isEmpty) return;

    await AccionesUsuarioAdmin(widget.repo).suspender(
      context,
      uid,
      '${reporte['destinoNombre'] ?? 'el usuario reportado'}',
    );
  }

  EtiquetaEstado _badgeEstado(String estado) {
    switch (estado) {
      case 'resuelto':
        return EtiquetaEstado.activo('Resuelto');
      case 'descartado':
        return EtiquetaEstado.inactivo('Descartado');
      default:
        return EtiquetaEstado.pendiente('Abierto', icono: Icons.flag_outlined);
    }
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
            dataRowMinHeight: 60,
            dataRowMaxHeight: 84,
            columnSpacing: 18,
            columns: const [
              DataColumn(label: Text('Reportado')),
              DataColumn(label: Text('Autor')),
              DataColumn(label: Text('Motivo')),
              DataColumn(label: Text('Fecha')),
              DataColumn(label: Text('Estado')),
              DataColumn(label: Text('Acciones')),
            ],
            rows: [
              for (final r in lista)
                DataRow(
                  cells: [
                    DataCell(
                      Text(
                        '${r['destinoNombre'] ?? r['destinoUid'] ?? '—'}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: EstilosAdmin.azulMarino,
                        ),
                      ),
                    ),
                    DataCell(
                      Text('${r['autorNombre'] ?? r['autorUid'] ?? '—'}'),
                    ),
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 260),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${r['motivo'] ?? ''}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if ((r['nota'] ?? '').toString().isNotEmpty)
                              Text(
                                'Nota: ${r['nota']}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontStyle: FontStyle.italic,
                                  color: EstilosAdmin.textoSecundario,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    DataCell(Text(formatoFechaAdmin(r['creada']))),
                    DataCell(_badgeEstado('${r['estado'] ?? _estado}')),
                    DataCell(
                      r['estado'] == 'abierto'
                          ? Wrap(
                              spacing: 6,
                              children: [
                                TextButton(
                                  onPressed: () => _suspenderReportado(r),
                                  child: const Text('Suspender'),
                                ),
                                OutlinedButton(
                                  onPressed: () => _atender(r, 'descartado'),
                                  child: const Text('Descartar'),
                                ),
                                FilledButton(
                                  onPressed: () => _atender(r, 'resuelto'),
                                  child: const Text('Resolver'),
                                ),
                              ],
                            )
                          : Text(
                              formatoFechaAdmin(r['atendidoEn']),
                              style: const TextStyle(
                                fontSize: 12,
                                color: EstilosAdmin.textoSecundario,
                              ),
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
    final padH = ancho >= 600 ? 20.0 : 14.0;
    return RefreshIndicator(
      onRefresh: () async => recargar(),
      child: ListView.separated(
        padding: EdgeInsets.fromLTRB(padH, 0, padH, 24),
        itemCount: lista.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          final r = lista[i];
          final abierto = r['estado'] == 'abierto';

          return TarjetaAdmin(
            colorBorde: abierto
                ? EstilosAdmin.naranja.withValues(alpha: 0.45)
                : EstilosAdmin.bordeSuave,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        '${r['motivo'] ?? ''}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: EstilosAdmin.azulMarino,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _badgeEstado('${r['estado'] ?? _estado}'),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Reportado: ${r['destinoNombre'] ?? r['destinoUid'] ?? ''}',
                  style: const TextStyle(fontSize: 13),
                ),
                Text(
                  'Por: ${r['autorNombre'] ?? r['autorUid'] ?? ''}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: EstilosAdmin.textoSecundario,
                  ),
                ),
                Text(
                  formatoFechaAdmin(r['creada']),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: EstilosAdmin.textoSecundario,
                  ),
                ),
                if (!abierto) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Atendido el ${formatoFechaAdmin(r['atendidoEn'])}'
                    '${(r['nota'] ?? '').toString().isNotEmpty ? ' · ${r['nota']}' : ''}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontStyle: FontStyle.italic,
                      color: EstilosAdmin.textoSecundario,
                    ),
                  ),
                ],
                if (abierto) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      TextButton.icon(
                        onPressed: () => _suspenderReportado(r),
                        icon: const Icon(Icons.block, size: 17),
                        label: const Text('Suspender reportado'),
                      ),
                      OutlinedButton(
                        onPressed: () => _atender(r, 'descartado'),
                        child: const Text('Descartar'),
                      ),
                      FilledButton(
                        onPressed: () => _atender(r, 'resuelto'),
                        child: const Text('Resolver'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          );
        },
      ),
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
              child: Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final entrada in _estados.entries)
                          ChoiceChip(
                            label: Text(entrada.value),
                            selected: _estado == entrada.key,
                            selectedColor: EstilosAdmin.turquesaPastel,
                            onSelected: (_) {
                              _estado = entrada.key;
                              recargar();
                            },
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Actualizar',
                    onPressed: recargar,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: _futuro,
                builder: (context, instantanea) {
                  if (instantanea.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (instantanea.hasError) {
                    return MensajeConReintentoAdmin(
                      mensaje: mensajeErrorAdmin(instantanea.error!),
                      alReintentar: recargar,
                    );
                  }

                  final lista = instantanea.data ?? [];

                  if (lista.isEmpty) {
                    return EstadoVacioAdmin(
                      icono: Icons.flag_outlined,
                      titulo:
                          'No hay reportes ${_estados[_estado]!.toLowerCase()}.',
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

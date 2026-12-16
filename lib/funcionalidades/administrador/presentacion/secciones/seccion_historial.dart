import 'package:flutter/material.dart';

import '../../datos/repositorio_admin.dart';
import '../componentes/estilos_admin.dart';

/// Sección Historial administrativo:
/// - Escritorio (`>= 1024 px`): tabla cronológica con datos reales de auditoría.
/// - Tablet/Celular (`< 1024 px`): tarjetas cronológicas compactas.
class SeccionHistorial extends StatefulWidget {
  const SeccionHistorial({super.key, required this.repo});

  final RepositorioAdmin repo;

  @override
  State<SeccionHistorial> createState() => EstadoSeccionHistorial();
}

class EstadoSeccionHistorial extends State<SeccionHistorial> {
  late Future<List<Map<String, dynamic>>> _futuro = widget.repo.historial();

  void recargar() {
    setState(() => _futuro = widget.repo.historial());
  }

  static IconData _icono(String? accion) {
    switch (accion) {
      case 'suspension_temporal':
        return Icons.timer_outlined;
      case 'suspension_indefinida':
        return Icons.block;
      case 'reactivacion':
        return Icons.lock_open;
      case 'aviso_enviado':
        return Icons.campaign_outlined;
      case 'admin_otorgado':
        return Icons.admin_panel_settings_outlined;
      case 'admin_retirado':
        return Icons.remove_moderator_outlined;
      case 'solicitud_retirada':
        return Icons.cancel_outlined;
      case 'solicitud_eliminada':
        return Icons.delete_forever;
      case 'reporte_resuelto':
        return Icons.task_alt;
      case 'reporte_descartado':
        return Icons.flag_outlined;
      case 'proveedor_aprobado':
        return Icons.verified;
      case 'proveedor_rechazado':
        return Icons.person_off_outlined;
      case 'proveedor_revocado':
        return Icons.gpp_bad_outlined;
      case 'usuario_eliminado':
        return Icons.person_remove_outlined;
      case 'saldo_ajustado':
        return Icons.account_balance_wallet_outlined;
      case 'configuracion_actualizada':
        return Icons.settings_outlined;
      case 'ticket_atendido':
        return Icons.support_agent;
      default:
        return Icons.history;
    }
  }

  static String _describir(Map<String, dynamic> a) {
    final detalle = a['detalle'] is Map
        ? Map<String, dynamic>.from(a['detalle'] as Map)
        : <String, dynamic>{};
    final nombre = detalle['nombre'] ?? a['objetivoId'] ?? '';
    final titulo = detalle['titulo'] ?? a['objetivoId'] ?? '';
    final motivo = (detalle['motivo'] ?? '').toString();
    final conMotivo = motivo.isNotEmpty ? ' · Motivo: $motivo' : '';

    switch (a['accion']) {
      case 'suspension_temporal':
        return 'Suspendió a $nombre por ${detalle['dias']} día(s)$conMotivo';
      case 'suspension_indefinida':
        return 'Suspendió a $nombre indefinidamente$conMotivo';
      case 'reactivacion':
        return 'Reactivó a $nombre';
      case 'aviso_enviado':
        return 'Envió la alerta "${detalle['titulo'] ?? 'Aviso'}" a $nombre';
      case 'admin_otorgado':
        return 'Dio permiso de administrador a $nombre';
      case 'admin_retirado':
        return 'Quitó el permiso de administrador a $nombre';
      case 'solicitud_retirada':
        return 'Retiró la solicitud "$titulo"';
      case 'solicitud_eliminada':
        return 'Eliminó la solicitud "$titulo"$conMotivo';
      case 'reporte_resuelto':
        return 'Resolvió un reporte$conMotivo';
      case 'reporte_descartado':
        return 'Descartó un reporte$conMotivo';
      case 'proveedor_aprobado':
        return 'Aprobó a $nombre como proveedor';
      case 'proveedor_rechazado':
        return 'Rechazó la solicitud de proveedor de $nombre$conMotivo';
      case 'proveedor_revocado':
        return 'Quitó la verificación de proveedor a $nombre$conMotivo';
      case 'usuario_eliminado':
        return 'Eliminó al usuario $nombre y todos sus datos$conMotivo';
      case 'configuracion_actualizada':
        return 'Cambió la configuración (categorías o comisión)';
      case 'ticket_atendido':
        return 'Atendió un mensaje de soporte';
      case 'saldo_ajustado':
        final centavos = (detalle['montoCentavos'] as num?) ?? 0;
        return '${centavos >= 0 ? 'Sumó' : 'Restó'} '
            '${formatoDolaresAdmin(centavos.abs())} al saldo de $nombre$conMotivo';
      default:
        return '${a['accion'] ?? 'Acción'}';
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, restricciones) {
        final ancho = restricciones.maxWidth;
        final esEscritorio = ancho >= 1024;
        final pad = EstilosAdmin.paddingPagina(ancho);

        return FutureBuilder<List<Map<String, dynamic>>>(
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
              return const EstadoVacioAdmin(
                icono: Icons.history_rounded,
                titulo: 'Todavía no hay acciones registradas.',
                descripcion:
                    'Aquí aparecerá cada suspensión, aviso o eliminación.',
              );
            }

            if (esEscritorio) {
              return SingleChildScrollView(
                padding: pad,
                child: TarjetaAdmin(
                  padding: EdgeInsets.zero,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      headingRowColor: WidgetStateProperty.all(
                        EstilosAdmin.fondoGeneral,
                      ),
                      dataRowMinHeight: 54,
                      dataRowMaxHeight: 74,
                      columnSpacing: 20,
                      columns: const [
                        DataColumn(label: Text('Fecha y hora')),
                        DataColumn(label: Text('Administrador')),
                        DataColumn(label: Text('Acción y detalle')),
                        DataColumn(label: Text('Recurso')),
                      ],
                      rows: [
                        for (final a in lista)
                          DataRow(
                            cells: [
                              DataCell(Text(formatoFechaAdmin(a['creada']))),
                              DataCell(
                                Text(
                                  '${a['adminCorreo'] ?? a['adminUid'] ?? '—'}',
                                ),
                              ),
                              DataCell(
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _icono(a['accion']?.toString()),
                                      size: 18,
                                      color: EstilosAdmin.turquesa,
                                    ),
                                    const SizedBox(width: 8),
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 420,
                                      ),
                                      child: Text(
                                        _describir(a),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: EstilosAdmin.azulMarino,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              DataCell(
                                Text(
                                  '${a['objetivoId'] ?? '—'}',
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

            return RefreshIndicator(
              onRefresh: () async => recargar(),
              child: ListView.separated(
                padding: pad,
                itemCount: lista.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, i) {
                  final a = lista[i];
                  return TarjetaAdmin(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: EstilosAdmin.turquesaPastel,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            _icono(a['accion']?.toString()),
                            size: 18,
                            color: EstilosAdmin.turquesa,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _describir(a),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: EstilosAdmin.azulMarino,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${a['adminCorreo'] ?? a['adminUid'] ?? ''} · '
                                '${formatoFechaAdmin(a['creada'])}',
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
                  );
                },
              ),
            );
          },
        );
      },
    );
  }
}

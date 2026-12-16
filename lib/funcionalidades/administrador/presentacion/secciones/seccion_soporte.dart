import 'package:flutter/material.dart';

import '../../../../nucleo/componentes/componentes_helpi.dart';
import '../../datos/repositorio_admin.dart';
import '../componentes/dialogos_admin.dart';
import '../componentes/estilos_admin.dart';
import '../componentes/etiqueta_estado.dart';

/// Sección Soporte:
/// - Escritorio (`>= 1024 px`): distribución lista y detalle con respuesta directa.
/// - Tablet/Celular (`< 1024 px`): tarjetas compactas con diálogo adaptable de respuesta.
class SeccionSoporte extends StatefulWidget {
  const SeccionSoporte({super.key, required this.repo});

  final RepositorioAdmin repo;

  @override
  State<SeccionSoporte> createState() => EstadoSeccionSoporte();
}

class EstadoSeccionSoporte extends State<SeccionSoporte> {
  static const _estados = {'abierto': 'Pendientes', 'atendido': 'Respondidos'};
  static const _temas = {
    'cuenta': 'Cuenta',
    'pagos': 'Pagos y saldo',
    'servicio': 'Servicio',
    'seguridad': 'Seguridad',
    'otro': 'Otro',
  };

  String _estado = 'abierto';
  String? _idSeleccionado;
  late Future<List<Map<String, dynamic>>> _futuro = widget.repo.mensajesSoporte(
    estado: _estado,
  );

  void recargar() {
    setState(() => _futuro = widget.repo.mensajesSoporte(estado: _estado));
  }

  Future<void> _responder(Map<String, dynamic> ticket) async {
    final respuesta = await pedirTextoAdmin(
      context,
      titulo: 'Responder a ${ticket['nombre'] ?? 'el usuario'}',
      descripcion:
          'Le llegará como alerta en Helpi (y por correo si está configurado).',
      etiqueta: 'Respuesta',
      accion: 'Enviar',
      obligatorio: true,
      minimo: 5,
    );
    if (respuesta == null || respuesta.trim().isEmpty) return;

    try {
      await widget.repo.responderSoporte('${ticket['id']}', respuesta);
      if (!mounted) return;
      aviso(context, 'Respuesta enviada.');
      _idSeleccionado = null;
      recargar();
    } catch (error) {
      if (mounted) aviso(context, mensajeErrorAdmin(error));
    }
  }

  Widget _panelDetalle(Map<String, dynamic> t) {
    final atendido = t['estado'] == 'atendido';

    return SingleChildScrollView(
      child: TarjetaAdmin(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                EtiquetaEstado.turquesa(_temas[t['tema']] ?? 'Otro'),
                atendido
                    ? EtiquetaEstado.activo('Respondido')
                    : EtiquetaEstado.pendiente('Pendiente'),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${t['asunto'] ?? ''}',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: EstilosAdmin.azulMarino,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${t['nombre'] ?? 'Usuario'} · ${t['correo'] ?? ''} · '
              '${formatoFechaAdmin(t['creada'])}',
              style: const TextStyle(
                fontSize: 12.5,
                color: EstilosAdmin.textoSecundario,
              ),
            ),
            const Divider(height: 24, color: EstilosAdmin.bordeSuave),
            SelectableText(
              '${t['mensaje'] ?? ''}',
              style: const TextStyle(
                fontSize: 14,
                height: 1.5,
                color: EstilosAdmin.textoPrincipal,
              ),
            ),
            const SizedBox(height: 18),
            if (atendido)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: EstilosAdmin.turquesaPastel,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Respuesta administrativa (${formatoFechaAdmin(t['atendidoEn'])})',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: EstilosAdmin.turquesa,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('${t['respuesta'] ?? ''}'),
                  ],
                ),
              )
            else
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: () => _responder(t),
                  icon: const Icon(Icons.reply, size: 18),
                  label: const Text('Responder'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, restricciones) {
        final ancho = restricciones.maxWidth;
        final dosColumnas = ancho >= 1024;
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
                              setState(() {
                                _estado = entrada.key;
                                _idSeleccionado = null;
                                _futuro = widget.repo.mensajesSoporte(
                                  estado: _estado,
                                );
                              });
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
                      icono: Icons.support_agent_outlined,
                      titulo:
                          'No hay mensajes ${_estados[_estado]!.toLowerCase()}.',
                    );
                  }

                  if (dosColumnas) {
                    final seleccionado = lista.firstWhere(
                      (t) => '${t['id']}' == _idSeleccionado,
                      orElse: () => lista.first,
                    );
                    final idActivo = '${seleccionado['id']}';

                    return Padding(
                      padding: EdgeInsets.fromLTRB(padH, 4, padH, 24),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 360,
                            child: ListView.separated(
                              itemCount: lista.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, i) {
                                final t = lista[i];
                                final activo = '${t['id']}' == idActivo;
                                return InkWell(
                                  borderRadius: BorderRadius.circular(
                                    EstilosAdmin.radioTarjeta,
                                  ),
                                  onTap: () => setState(
                                    () => _idSeleccionado = '${t['id']}',
                                  ),
                                  child: TarjetaAdmin(
                                    color: activo
                                        ? EstilosAdmin.turquesaPastel
                                              .withValues(alpha: 0.55)
                                        : EstilosAdmin.tarjeta,
                                    colorBorde: activo
                                        ? EstilosAdmin.turquesa
                                        : EstilosAdmin.bordeSuave,
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                '${t['asunto'] ?? ''}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  color:
                                                      EstilosAdmin.azulMarino,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            EtiquetaEstado.turquesa(
                                              _temas[t['tema']] ?? 'Otro',
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${t['nombre'] ?? 'Usuario'} · ${formatoFechaAdmin(t['creada'])}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: EstilosAdmin.textoSecundario,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 18),
                          Expanded(child: _panelDetalle(seleccionado)),
                        ],
                      ),
                    );
                  }

                  return ListView.separated(
                    padding: EdgeInsets.fromLTRB(padH, 4, padH, 24),
                    itemCount: lista.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, indice) =>
                        _panelDetalle(lista[indice]),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

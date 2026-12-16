import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../nucleo/componentes/componentes_helpi.dart';
import '../../datos/repositorio_admin.dart';
import '../componentes/dialogos_admin.dart';
import '../componentes/estilos_admin.dart';
import '../componentes/etiqueta_estado.dart';

const _motivosRechazoProveedor = [
  'La foto de la cédula está borrosa o no se lee.',
  'Los datos no coinciden con la cédula.',
  'La cédula no es válida o está vencida.',
  'Falta información sobre los servicios que ofrece.',
  'La selfie no coincide con la foto de la cédula.',
];

/// Sección Verificaciones de prestadores:
/// - Escritorio (`>= 1024 px`): distribución de dos columnas (lista + panel de revisión).
/// - Tablet/Celular (`< 1024 px`): lista de tarjetas + pantalla independiente de revisión.
class SeccionVerificaciones extends StatefulWidget {
  const SeccionVerificaciones({super.key, required this.repo});

  final RepositorioAdmin repo;

  @override
  State<SeccionVerificaciones> createState() => EstadoSeccionVerificaciones();
}

class EstadoSeccionVerificaciones extends State<SeccionVerificaciones> {
  static const _estados = {
    'pendiente': 'Pendientes',
    'aprobada': 'Aprobadas',
    'rechazada': 'Rechazadas',
    'revocada': 'Revocadas',
  };

  String _estado = 'pendiente';
  String? _uidSeleccionado;
  late Future<List<Map<String, dynamic>>> _futuro = widget.repo
      .solicitudesProveedor(estado: _estado);

  void recargar() {
    setState(() {
      _futuro = widget.repo.solicitudesProveedor(estado: _estado);
    });
  }

  Future<void> _abrirEnPantalla(Map<String, dynamic> solicitud) async {
    final cambio = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => PantallaRevisionProveedorAdmin(
          repo: widget.repo,
          uid: '${solicitud['uid']}',
        ),
      ),
    );

    if (cambio == true && mounted) recargar();
  }

  EtiquetaEstado _badgeEstado(String estado) {
    switch (estado) {
      case 'aprobada':
        return EtiquetaEstado.activo('Aprobada');
      case 'rechazada':
        return EtiquetaEstado.peligro('Rechazada');
      case 'revocada':
        return EtiquetaEstado.peligro('Revocada');
      default:
        return EtiquetaEstado.pendiente('Pendiente');
    }
  }

  Widget _itemLista(
    Map<String, dynamic> s, {
    required bool seleccionada,
    required VoidCallback alTocar,
  }) {
    final categorias = s['categorias'] is List
        ? (s['categorias'] as List).join(', ')
        : '';
    final estado = '${s['estado'] ?? _estado}';

    return InkWell(
      borderRadius: BorderRadius.circular(EstilosAdmin.radioTarjeta),
      onTap: alTocar,
      child: TarjetaAdmin(
        color: seleccionada
            ? EstilosAdmin.turquesaPastel.withValues(alpha: 0.55)
            : EstilosAdmin.tarjeta,
        colorBorde: seleccionada
            ? EstilosAdmin.turquesa
            : EstilosAdmin.bordeSuave,
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const CircleAvatar(
              backgroundColor: EstilosAdmin.turquesaPastel,
              child: Icon(Icons.badge_outlined, color: EstilosAdmin.turquesa),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${s['nombre'] ?? 'Sin nombre'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: EstilosAdmin.azulMarino,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      _badgeEstado(estado),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${s['correo'] ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: EstilosAdmin.textoSecundario,
                    ),
                  ),
                  if (categorias.isNotEmpty ||
                      '${s['ciudad'] ?? ''}'.isNotEmpty)
                    Text(
                      '$categorias · ${s['ciudad'] ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: EstilosAdmin.textoSecundario,
                      ),
                    ),
                  Text(
                    'Enviada: ${formatoFechaAdmin(s['enviada'])}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: EstilosAdmin.textoSecundario,
                    ),
                  ),
                  if ((s['motivoRechazo'] ?? '').toString().isNotEmpty)
                    Text(
                      'Motivo: ${s['motivoRechazo']}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                        color: EstilosAdmin.rojo,
                      ),
                    ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right,
              color: EstilosAdmin.textoSecundario,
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
                                _uidSeleccionado = null;
                                _futuro = widget.repo.solicitudesProveedor(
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
                      icono: Icons.verified_user_outlined,
                      titulo: _estado == 'pendiente'
                          ? 'No hay solicitudes de proveedor por revisar.'
                          : 'No hay solicitudes ${_estados[_estado]!.toLowerCase()}.',
                    );
                  }

                  final uidActivo =
                      _uidSeleccionado != null &&
                          lista.any((s) => '${s['uid']}' == _uidSeleccionado)
                      ? _uidSeleccionado
                      : '${lista.first['uid']}';

                  if (dosColumnas) {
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
                                final s = lista[i];
                                final uid = '${s['uid']}';
                                return _itemLista(
                                  s,
                                  seleccionada: uid == uidActivo,
                                  alTocar: () =>
                                      setState(() => _uidSeleccionado = uid),
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 18),
                          Expanded(
                            child: PanelRevisionProveedorAdmin(
                              key: ValueKey('rev_$uidActivo'),
                              repo: widget.repo,
                              uid: uidActivo!,
                              alDecidir: () {
                                setState(() => _uidSeleccionado = null);
                                recargar();
                              },
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  return RefreshIndicator(
                    onRefresh: () async => recargar(),
                    child: ListView.separated(
                      padding: EdgeInsets.fromLTRB(padH, 4, padH, 24),
                      itemCount: lista.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        final s = lista[i];
                        return _itemLista(
                          s,
                          seleccionada: false,
                          alTocar: () => _abrirEnPantalla(s),
                        );
                      },
                    ),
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

/// Pantalla completa de revisión para móvil y tablet.
class PantallaRevisionProveedorAdmin extends StatelessWidget {
  const PantallaRevisionProveedorAdmin({
    super.key,
    required this.repo,
    required this.uid,
  });

  final RepositorioAdmin repo;
  final String uid;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: EstilosAdmin.fondoGeneral,
      appBar: AppBar(
        backgroundColor: EstilosAdmin.tarjeta,
        title: const Text('Revisar solicitud de proveedor'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: PanelRevisionProveedorAdmin(
            repo: repo,
            uid: uid,
            alDecidir: () => Navigator.of(context).pop(true),
          ),
        ),
      ),
    );
  }
}

/// Panel reutilizable con datos, documentos ampliables y decisiones Aprobar/Rechazar.
class PanelRevisionProveedorAdmin extends StatefulWidget {
  const PanelRevisionProveedorAdmin({
    super.key,
    required this.repo,
    required this.uid,
    required this.alDecidir,
  });

  final RepositorioAdmin repo;
  final String uid;
  final VoidCallback alDecidir;

  @override
  State<PanelRevisionProveedorAdmin> createState() =>
      _EstadoPanelRevisionProveedorAdmin();
}

class _EstadoPanelRevisionProveedorAdmin
    extends State<PanelRevisionProveedorAdmin> {
  late Future<Map<String, dynamic>> _futuro = widget.repo
      .detalleSolicitudProveedor(widget.uid);

  bool _procesando = false;

  void _recargar() {
    setState(() {
      _futuro = widget.repo.detalleSolicitudProveedor(widget.uid);
    });
  }

  Future<void> _aprobar(String nombre) async {
    final ok = await confirmarAccionAdmin(
      context,
      titulo: 'Aprobar a $nombre',
      mensaje:
          '¿Revisaste que los datos y las fotos de la cédula sean correctos? '
          'Podrá cambiar su rol a Prestador y aceptar servicios.',
      accion: 'Aprobar',
    );
    if (!ok || !mounted) return;

    await _decidir(
      () => widget.repo.revisarSolicitudProveedor(widget.uid, aprobar: true),
      '$nombre ahora es proveedor verificado.',
    );
  }

  Future<void> _rechazar(String nombre) async {
    final motivo = await _pedirMotivoRechazo(nombre);
    if (motivo == null || !mounted) return;

    await _decidir(
      () => widget.repo.revisarSolicitudProveedor(
        widget.uid,
        aprobar: false,
        motivo: motivo,
      ),
      'Solicitud de $nombre rechazada.',
    );
  }

  Future<void> _decidir(Future<void> Function() accion, String exito) async {
    setState(() => _procesando = true);

    try {
      await accion();
      if (!mounted) return;
      aviso(context, exito);
      widget.alDecidir();
    } catch (error) {
      if (mounted) aviso(context, mensajeErrorAdmin(error));
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  Future<String?> _pedirMotivoRechazo(String nombre) {
    final controlador = TextEditingController();
    int? seleccion;

    return showDialog<String>(
      context: context,
      builder: (dialogo) => StatefulBuilder(
        builder: (dialogo, actualizar) {
          final otro = seleccion == -1;
          final motivo = seleccion == null
              ? ''
              : otro
              ? controlador.text.trim()
              : _motivosRechazoProveedor[seleccion!];

          return AlertDialog(
            title: Text('Rechazar a $nombre'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'El usuario verá el motivo y podrá enviar la solicitud '
                      'de nuevo. Las fotos de la cédula se borrarán.',
                      style: TextStyle(fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    for (var i = 0; i < _motivosRechazoProveedor.length; i++)
                      ListTile(
                        dense: true,
                        selected: seleccion == i,
                        selectedColor: EstilosAdmin.rojo,
                        leading: Icon(
                          seleccion == i
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                        ),
                        title: Text(_motivosRechazoProveedor[i]),
                        onTap: () => actualizar(() => seleccion = i),
                      ),
                    ListTile(
                      dense: true,
                      selected: otro,
                      selectedColor: EstilosAdmin.rojo,
                      leading: Icon(
                        otro
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                      ),
                      title: const Text('Otro motivo (escribir)'),
                      onTap: () => actualizar(() => seleccion = -1),
                    ),
                    if (otro)
                      TextField(
                        controller: controlador,
                        autofocus: true,
                        maxLength: 300,
                        minLines: 2,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          labelText: 'Escribe el motivo',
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
                style: FilledButton.styleFrom(
                  backgroundColor: EstilosAdmin.rojo,
                ),
                onPressed: motivo.length >= 5
                    ? () => Navigator.pop(dialogo, motivo)
                    : null,
                child: const Text('Rechazar'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _verFoto(String titulo, Uint8List bytes) {
    showDialog<void>(
      context: context,
      builder: (dialogo) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(titulo),
              trailing: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(dialogo),
              ),
            ),
            Flexible(
              child: InteractiveViewer(maxScale: 5, child: Image.memory(bytes)),
            ),
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text(
                'Usa la rueda del mouse o dos dedos para hacer zoom.',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Uint8List? _decodificar(Object? documento) {
    if (documento is! Map || documento['imagenBase64'] is! String) return null;
    try {
      return base64Decode(documento['imagenBase64'] as String);
    } catch (_) {
      return null;
    }
  }

  Widget _foto(String titulo, Object? documento) {
    final bytes = _decodificar(documento);

    return SizedBox(
      width: 230,
      child: TarjetaAdmin(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titulo,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: EstilosAdmin.azulMarino,
              ),
            ),
            const SizedBox(height: 8),
            if (bytes == null)
              const SizedBox(
                height: 120,
                child: Center(
                  child: Text(
                    'No la subió',
                    style: TextStyle(color: EstilosAdmin.textoSecundario),
                  ),
                ),
              )
            else
              InkWell(
                onTap: () => _verFoto(titulo, bytes),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(
                    bytes,
                    height: 140,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            if (bytes != null)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Toca para ampliar',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: EstilosAdmin.turquesa,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _fila(String etiqueta, String valor) {
    if (valor.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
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

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _futuro,
      builder: (context, instantanea) {
        if (instantanea.connectionState != ConnectionState.done) {
          return const TarjetaAdmin(
            child: Center(child: CircularProgressIndicator()),
          );
        }

        if (instantanea.hasError || instantanea.data == null) {
          return MensajeConReintentoAdmin(
            mensaje: mensajeErrorAdmin(
              instantanea.error ?? 'Error al cargar la solicitud.',
            ),
            alReintentar: _recargar,
          );
        }

        final s = instantanea.data!;
        final nombre = '${s['nombre'] ?? 'Sin nombre'}';
        final estado = '${s['estado'] ?? ''}';
        final pendiente = estado == 'pendiente';
        final documentos = s['documentos'] is Map
            ? Map<String, dynamic>.from(s['documentos'] as Map)
            : <String, dynamic>{};
        final categorias = s['categorias'] is List
            ? (s['categorias'] as List).join(', ')
            : '';

        return SingleChildScrollView(
          child: TarjetaAdmin(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      nombre,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: EstilosAdmin.azulMarino,
                      ),
                    ),
                    pendiente
                        ? EtiquetaEstado.pendiente('Pendiente')
                        : estado == 'aprobada'
                        ? EtiquetaEstado.activo('Aprobada')
                        : EtiquetaEstado.peligro(estado),
                  ],
                ),
                const SizedBox(height: 14),
                _fila('Cédula', '${s['cedula'] ?? ''}'),
                _fila('Correo', '${s['correo'] ?? ''}'),
                _fila('Teléfono', '${s['telefono'] ?? ''}'),
                _fila(
                  'Ubicación',
                  '${s['ciudad'] ?? ''} · ${s['sector'] ?? ''}',
                ),
                _fila('Categorías', categorias),
                _fila('Experiencia', '${s['experienciaAnios'] ?? 0} año(s)'),
                _fila('Servicios', '${s['descripcion'] ?? ''}'),
                _fila('Disponibilidad', '${s['disponibilidad'] ?? ''}'),
                _fila('Enviada', formatoFechaAdmin(s['enviada'])),
                if (!pendiente) ...[
                  _fila('Revisada', formatoFechaAdmin(s['revisadaEn'])),
                  if ((s['motivoRechazo'] ?? '').toString().isNotEmpty)
                    _fila('Motivo', '${s['motivoRechazo']}'),
                ],
                const SizedBox(height: 16),
                const Text(
                  'Fotos de identificación',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: EstilosAdmin.turquesa,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _foto('Cédula (frente)', documentos['cedula_frente']),
                    _foto('Cédula (reverso)', documentos['cedula_reverso']),
                    _foto('Selfie con la cédula', documentos['selfie']),
                  ],
                ),
                if (pendiente) ...[
                  const SizedBox(height: 20),
                  const Text(
                    'Revisa que el nombre y la foto de la cédula coincidan '
                    'con los datos del usuario antes de aprobar.',
                    style: TextStyle(
                      fontSize: 13,
                      color: EstilosAdmin.textoSecundario,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    alignment: WrapAlignment.end,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: EstilosAdmin.rojo,
                          side: const BorderSide(color: EstilosAdmin.rojo),
                        ),
                        onPressed: _procesando ? null : () => _rechazar(nombre),
                        icon: const Icon(Icons.close, size: 18),
                        label: const Text('Rechazar'),
                      ),
                      FilledButton.icon(
                        onPressed: _procesando ? null : () => _aprobar(nombre),
                        icon: const Icon(Icons.verified, size: 18),
                        label: const Text('Aprobar proveedor'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

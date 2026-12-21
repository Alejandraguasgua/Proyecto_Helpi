import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../nucleo/componentes/componentes_helpi.dart';
import '../../../nucleo/servicios/rutas_mapa.dart';
import '../../../nucleo/tema/colores_app.dart';
import '../../billetera/datos/estado_saldo.dart';
import '../../billetera/datos/repositorio_billetera.dart';
import '../../chat/presentacion/pantalla_chat.dart';
import '../../inicio/presentacion/pantalla_perfil_prestador.dart';
import '../datos/repositorio_solicitudes.dart';
import 'componentes/panel_calificacion_mutua.dart';
import 'pantalla_solicitud.dart';

class PantallaDetalleServicio extends StatefulWidget {
  const PantallaDetalleServicio({
    super.key,
    required this.id,
    this.repositorio,
    this.uidActualPrueba,
    this.abrirCalificacionSiPendiente = false,
  });

  final String id;
  final RepositorioSolicitudes? repositorio;
  final String? uidActualPrueba;
  final bool abrirCalificacionSiPendiente;

  @override
  State<PantallaDetalleServicio> createState() =>
      _EstadoPantallaDetalleServicio();
}

class _EstadoPantallaDetalleServicio extends State<PantallaDetalleServicio> {
  late final RepositorioSolicitudes _repositorio;

  Map<String, dynamic>? _servicio;
  Map<String, dynamic>? _perfilSolicitante;
  Map<String, dynamic>? _perfilPrestador;

  String? _error;
  bool _cargando = true;
  bool _procesando = false;
  bool _huboCambios = false;
  bool _panelCalificacionAbierto = false;
  bool _invitacionAutomaticaMostrada = false;

  @override
  void initState() {
    super.initState();
    _repositorio = widget.repositorio ?? RepositorioSolicitudes();
    _cargar();
  }

  String? get _uidActual {
    if (widget.uidActualPrueba != null) return widget.uidActualPrueba;
    try {
      return FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  String _mensaje(Object error) {
    return error.toString().replaceFirst('Exception: ', '');
  }

  String _codigoCorto(String id) {
    if (id.length <= 8) return id.toUpperCase();
    return id.substring(0, 8).toUpperCase();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });

    try {
      final servicio = await _repositorio.obtener(widget.id);

      if (!mounted) return;

      setState(() {
        _servicio = servicio;
      });

      // Carga información pública de los participantes si están disponibles
      final solicitanteUid = servicio['solicitanteUid']?.toString();
      final prestadorUid = servicio['prestadorUid']?.toString();

      if (solicitanteUid != null && solicitanteUid.isNotEmpty) {
        _repositorio
            .obtenerPerfilPublico(solicitanteUid, rol: 'solicitante')
            .then((perfil) {
              if (mounted && perfil != null) {
                setState(() => _perfilSolicitante = perfil);
              }
            });
      }

      if (prestadorUid != null && prestadorUid.isNotEmpty) {
        _repositorio
            .obtenerPerfilPublico(prestadorUid, rol: 'prestador')
            .then((perfil) {
              if (mounted && perfil != null) {
                setState(() => _perfilPrestador = perfil);
              }
            });
      }

      if (widget.abrirCalificacionSiPendiente &&
          !_invitacionAutomaticaMostrada &&
          _puedeCalificarServicio(servicio)) {
        _invitacionAutomaticaMostrada = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _abrirDialogoCalificar();
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = _mensaje(error);
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _cargando = false;
        });
      }
    }
  }

  Future<void> _abrirChat(
    Map<String, dynamic> servicio,
    bool esSolicitante,
  ) async {
    final perfil = esSolicitante ? _perfilPrestador : _perfilSolicitante;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PantallaChat(
          solicitudId: widget.id,
          tituloServicio: servicio['titulo']?.toString(),
          nombreContraparte: perfil?['nombre']?.toString(),
        ),
      ),
    );
  }

  Future<void> _editarSolicitud() async {
    if (_procesando || _cargando || _servicio == null) return;

    final editada = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => PantallaSolicitud(
          modo: ModoFormularioSolicitud.editar,
          solicitudInicial: _servicio,
        ),
      ),
    );

    if (!mounted) return;

    if (editada == true) {
      _huboCambios = true;
      aviso(context, 'Solicitud actualizada.');
      await _cargar();
    }
  }

  Future<void> _duplicarSolicitud() async {
    if (_procesando || _cargando || _servicio == null) return;

    final duplicada = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => PantallaSolicitud(
          modo: ModoFormularioSolicitud.duplicar,
          solicitudInicial: _servicio,
        ),
      ),
    );

    if (!mounted) return;

    if (duplicada == true) {
      _huboCambios = true;
      aviso(context, 'Solicitud similar publicada correctamente.');
      await _cargar();
    }
  }

  bool _puedeCalificarServicio(Map<String, dynamic> servicio) {
    if (servicio['estado'] != 'Completada') return false;
    final uid = _uidActual;
    if (uid == null || uid.isEmpty) return false;
    final esSolicitante = servicio['solicitanteUid'] == uid;
    final esPrestador = servicio['prestadorUid'] == uid;
    if (esSolicitante) {
      final prestador = servicio['prestadorUid']?.toString().trim() ?? '';
      return prestador.isNotEmpty &&
          prestador != uid &&
          servicio['calificadaPorSolicitante'] != true;
    }
    if (esPrestador) {
      final solicitante = servicio['solicitanteUid']?.toString().trim() ?? '';
      return solicitante.isNotEmpty &&
          solicitante != uid &&
          servicio['calificadaPorPrestador'] != true;
    }
    return false;
  }

  Future<void> _abrirDialogoCalificar() async {
    if (_procesando ||
        _cargando ||
        _servicio == null ||
        _panelCalificacionAbierto) {
      return;
    }

    final servicio = _servicio!;
    if (!_puedeCalificarServicio(servicio)) return;

    final uid = _uidActual;
    final esSolicitante = uid != null && servicio['solicitanteUid'] == uid;
    final perfilContraparte = esSolicitante
        ? _perfilPrestador
        : _perfilSolicitante;
    final nombreContraparte =
        (perfilContraparte?['nombre'] ??
                (esSolicitante ? 'Prestador' : 'Solicitante'))
            .toString();

    _panelCalificacionAbierto = true;
    Map<String, dynamic>? resultado;
    try {
      resultado = await mostrarPanelCalificacionMutua(
        context: context,
        calificandoAPrestador: esSolicitante,
        nombreContraparte: nombreContraparte,
        tituloServicio: (servicio['titulo'] ?? '').toString(),
        fotoBase64: perfilContraparte?['fotoBase64'],
        fotoUrl: perfilContraparte?['fotoUrl'],
        alEnviar: (estrellas, comentario) => _repositorio.calificar(
          widget.id,
          estrellas: estrellas,
          comentario: comentario,
        ),
      );
    } finally {
      _panelCalificacionAbierto = false;
    }

    if (!mounted || resultado == null) return;

    _huboCambios = true;
    aviso(context, '¡Gracias por compartir tu experiencia!');
    await _cargar();
  }

  Future<bool> _confirmarAccion(String titulo, String mensaje) async {
    final resultado = await showDialog<bool>(
      context: context,
      builder: (dialogo) => AlertDialog(
        title: Text(titulo),
        content: Text(mensaje),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogo, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogo, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );

    return resultado == true;
  }

  /// Motivos frecuentes según quién cancela.
  static const _motivosSolicitante = [
    'Ya no necesito el servicio',
    'Encontré a otra persona para hacerlo',
    'El prestador no respondió o no llegó',
    'Cambió el precio o las condiciones',
    'Necesito cambiar la fecha u horario',
    'Me equivoqué al publicar la solicitud',
  ];

  static const _motivosPrestador = [
    'Tuve un imprevisto y no puedo asistir',
    'El solicitante no responde',
    'El trabajo es diferente a lo descrito',
    'No tengo las herramientas o materiales',
    'El lugar está fuera de mi zona',
    'No me siento seguro con este servicio',
  ];

  /// Muestra la lista de motivos para elegir y un campo para explicar.
  /// Devuelve el texto final del motivo, o null si se cancela el diálogo.
  Future<String?> _pedirMotivoCancelacion({required bool soySolicitante}) {
    final motivos = soySolicitante ? _motivosSolicitante : _motivosPrestador;
    final controlador = TextEditingController();
    int? seleccion; // índice en `motivos`; -1 = otro motivo

    return showDialog<String>(
      context: context,
      builder: (dialogo) => StatefulBuilder(
        builder: (dialogo, actualizar) {
          final otro = seleccion == -1;
          final detalle = controlador.text.trim();

          String? motivoFinal;
          if (seleccion != null) {
            if (otro) {
              motivoFinal = detalle.length >= 5 ? detalle : null;
            } else {
              final razon = motivos[seleccion!];
              motivoFinal = detalle.isEmpty ? razon : '$razon. $detalle';
            }
          }

          Widget opcion(int indice, String texto) {
            final elegida = seleccion == indice;

            return ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              selected: elegida,
              selectedColor: ColoresApp.coral,
              selectedTileColor: const Color(0xFFFFF1EC),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              leading: Icon(
                elegida ? Icons.radio_button_checked : Icons.radio_button_off,
              ),
              title: Text(texto),
              onTap: () => actualizar(() => seleccion = indice),
            );
          }

          return AlertDialog(
            title: const Text('¿Por qué cancelas?'),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Tu contraparte verá el motivo de la cancelación.',
                      style: TextStyle(
                        fontSize: 13,
                        color: ColoresApp.grisOscuro,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (var i = 0; i < motivos.length; i++)
                      opcion(i, motivos[i]),
                    opcion(-1, 'Otro motivo'),
                    if (seleccion != null) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: controlador,
                        autofocus: otro,
                        minLines: 2,
                        maxLines: 4,
                        maxLength: 200,
                        decoration: InputDecoration(
                          labelText: otro
                              ? 'Escribe el motivo'
                              : 'Cuéntanos más (opcional)',
                          helperText: otro
                              ? 'Escribe al menos 5 caracteres.'
                              : null,
                        ),
                        onChanged: (_) => actualizar(() {}),
                      ),
                    ],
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
                  backgroundColor: ColoresApp.coral,
                ),
                onPressed: motivoFinal == null
                    ? null
                    : () => Navigator.pop(dialogo, motivoFinal),
                child: const Text('Confirmar cancelación'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _ejecutar(
    String accion,
    String titulo,
    String explicacion,
  ) async {
    if (_procesando || _cargando || _servicio == null) return;

    Map<String, dynamic>? datos;

    if (accion == 'cancelar') {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      final motivo = await _pedirMotivoCancelacion(
        soySolicitante: uid != null && _servicio?['solicitanteUid'] == uid,
      );
      if (!mounted || motivo == null) return;
      datos = {'motivo': motivo};
    } else {
      final confirmado = await _confirmarAccion(titulo, explicacion);
      if (!mounted || !confirmado) return;
    }

    setState(() {
      _procesando = true;
    });

    var ofrecerCalificacion = false;

    try {
      await _repositorio.accion(widget.id, accion, datos: datos);

      if (!mounted) return;

      _huboCambios = true;

      String mensajeExito;
      switch (accion) {
        case 'iniciar':
          mensajeExito = 'El servicio ha sido iniciado.';
          break;
        case 'finalizar':
          mensajeExito = 'Finalización solicitada al solicitante.';
          break;
        case 'confirmar':
          mensajeExito = '¡Servicio completado con éxito!';
          ofrecerCalificacion = true;
          EstadoSaldoHelpi.instancia.notificarCambio();
          break;
        case 'cancelar':
          mensajeExito = 'El servicio ha sido cancelado.';
          EstadoSaldoHelpi.instancia.notificarCambio();
          break;
        default:
          mensajeExito = 'Operación realizada correctamente.';
      }

      aviso(context, mensajeExito);
      await _cargar();
    } catch (error) {
      if (!mounted) return;

      aviso(context, _mensaje(error));

      // Recupera el estado real por si otra persona lo modificó en paralelo
      await _cargar();
    } finally {
      if (mounted) {
        setState(() {
          _procesando = false;
        });
      }
    }

    if (ofrecerCalificacion &&
        mounted &&
        !_invitacionAutomaticaMostrada &&
        _servicio != null &&
        _puedeCalificarServicio(_servicio!)) {
      _invitacionAutomaticaMostrada = true;
      await _abrirDialogoCalificar();
    }
  }

  String _fecha(dynamic valor) {
    final fecha = DateTime.tryParse(valor?.toString() ?? '')?.toLocal();

    if (fecha == null) return 'Sin fecha';

    String dos(int n) => n.toString().padLeft(2, '0');

    return '${dos(fecha.day)}/${dos(fecha.month)}/${fecha.year} ${dos(fecha.hour)}:${dos(fecha.minute)}';
  }

  IconData _iconoCategoria(String? categoria) {
    switch (categoria) {
      case 'Soporte técnico':
        return Icons.computer_outlined;
      case 'Tutorías':
        return Icons.menu_book_outlined;
      case 'Reparaciones':
        return Icons.handyman_outlined;
      case 'Hogar':
        return Icons.chair_outlined;
      case 'Mascotas':
        return Icons.pets_outlined;
      case 'Mudanzas':
        return Icons.local_shipping_outlined;
      default:
        return Icons.handshake_outlined;
    }
  }

  Widget _badgeEstado(String estado) {
    Color fondo;
    Color texto;
    String etiqueta = estado;

    switch (estado) {
      case 'Publicada':
        fondo = ColoresApp.verdeMenta;
        texto = ColoresApp.verdeAzulado;
        etiqueta = 'Disponible';
        break;
      case 'Aceptada':
        fondo = const Color(0xFFEDF3F9);
        texto = const Color(0xFF315F7C);
        break;
      case 'En Proceso':
        fondo = const Color(0xFFFEF3C7);
        texto = const Color(0xFF92400E);
        break;
      case 'Completada':
        fondo = const Color(0xFFE6F4EA);
        texto = const Color(0xFF137333);
        break;
      case 'Cancelada':
        fondo = const Color(0xFFFCE8E6);
        texto = const Color(0xFFC5221F);
        break;
      default:
        fondo = const Color(0xFFEDF2F7);
        texto = ColoresApp.grisOscuro;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        etiqueta,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: texto,
        ),
      ),
    );
  }

  Widget _tarjetaParticipante({
    required String rol,
    required String? uid,
    required Map<String, dynamic>? perfil,
    required bool esTuUsuario,
  }) {
    final nombre =
        perfil?['nombre']?.toString() ??
        (uid != null
            ? (rol == 'Solicitante' ? 'Solicitante' : 'Prestador')
            : 'Aún no asignado');
    final promedio = perfil?['promedio'];
    final totalCalificaciones = perfil?['totalCalificaciones'] ?? 0;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ColoresApp.grisClaro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: ColoresApp.verdeMenta,
            child: Text(
              nombre.isNotEmpty ? nombre[0].toUpperCase() : '?',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: ColoresApp.verdeAzulado,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      rol.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                        color: ColoresApp.verdeAzulado,
                      ),
                    ),
                    if (esTuUsuario) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: ColoresApp.verdeMenta,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'TÚ',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: ColoresApp.verdeAzulado,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  nombre,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: ColoresApp.azulMarino,
                  ),
                ),
                if (promedio != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    '★ ${(promedio is num ? promedio.toDouble().toStringAsFixed(1) : promedio)} ($totalCalificaciones calificaciones)',
                    style: const TextStyle(
                      fontSize: 11,
                      color: ColoresApp.grisOscuro,
                    ),
                  ),
                ] else if (uid != null && uid.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  const Text(
                    'Sin calificaciones todavía · Ver perfil',
                    style: TextStyle(
                      fontSize: 11,
                      color: ColoresApp.verdeAzulado,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (uid != null && uid.isNotEmpty)
            IconButton(
              key: Key(
                rol == 'Solicitante'
                    ? 'boton_ver_perfil_solicitante'
                    : 'boton_ver_perfil_prestador',
              ),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PantallaPerfilPrestador(
                      uidPrestador: uid,
                      rol: rol == 'Solicitante'
                          ? RolPerfilPublico.solicitante
                          : RolPerfilPublico.prestador,
                      perfilInicial: perfil,
                      repositorio: _repositorio,
                    ),
                  ),
                );
              },
              tooltip: 'Ver perfil y reseñas',
              icon: const Icon(
                Icons.chevron_right_rounded,
                color: ColoresApp.verdeAzulado,
              ),
            ),
        ],
      ),
    );
  }

  /// Línea de tiempo con cada cambio de la solicitud (quién y cuándo).
  Widget _historialEventos(List historial) {
    final eventos = historial
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList()
        .reversed
        .toList();

    String titulo(Map<String, dynamic> e) {
      switch (e['accion']) {
        case 'publicar':
          return 'Solicitud publicada';
        case 'editar':
          return 'Solicitud editada';
        case 'aceptar':
          return 'Aceptada por el prestador';
        case 'iniciar':
          return 'Servicio iniciado';
        case 'finalizar':
          return 'El prestador indicó que terminó';
        case 'confirmar':
          return 'Finalización confirmada';
        case 'cancelar':
          return 'Servicio cancelado';
        case 'retirar':
          return 'Retirada por un administrador';
        case 'republicar':
          return 'Publicada de nuevo';
        default:
          return '${e['estado'] ?? 'Cambio'}';
      }
    }

    IconData icono(Map<String, dynamic> e) {
      switch (e['accion']) {
        case 'publicar':
        case 'republicar':
          return Icons.campaign_outlined;
        case 'editar':
          return Icons.edit_outlined;
        case 'aceptar':
          return Icons.handshake_outlined;
        case 'iniciar':
          return Icons.play_circle_outline;
        case 'finalizar':
          return Icons.flag_outlined;
        case 'confirmar':
          return Icons.verified_outlined;
        case 'cancelar':
        case 'retirar':
          return Icons.cancel_outlined;
        default:
          return Icons.history;
      }
    }

    String quien(Object? por) {
      switch (por) {
        case 'prestador':
          return 'Prestador';
        case 'solicitante':
          return 'Solicitante';
        case 'administrador':
          return 'Administrador';
        case 'sistema':
          return 'Helpi';
        default:
          return '';
      }
    }

    return TarjetaHelpi(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Historial del servicio',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: ColoresApp.azulMarino,
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < eventos.length; i++)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  children: [
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: ColoresApp.verdeMenta,
                      child: Icon(
                        icono(eventos[i]),
                        size: 16,
                        color: ColoresApp.verdeAzulado,
                      ),
                    ),
                    if (i < eventos.length - 1)
                      Container(
                        width: 2,
                        height: 26,
                        color: const Color(0xFFE2E8F0),
                      ),
                  ],
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          titulo(eventos[i]),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          [
                            _fecha(eventos[i]['fecha']),
                            quien(eventos[i]['por']),
                          ].where((t) => t.isNotEmpty).join(' · '),
                          style: const TextStyle(
                            fontSize: 12,
                            color: ColoresApp.grisOscuro,
                          ),
                        ),
                        if ((eventos[i]['motivo'] ?? '').toString().isNotEmpty)
                          Text(
                            'Motivo: ${eventos[i]['motivo']}',
                            style: const TextStyle(fontSize: 12),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _timeline(String estado) {
    const etapas = [
      {'titulo': 'Publicada', 'subtitulo': 'Solicitud disponible'},
      {'titulo': 'Aceptada', 'subtitulo': 'Prestador asignado'},
      {'titulo': 'En Proceso', 'subtitulo': 'Servicio en curso'},
      {'titulo': 'Completada', 'subtitulo': 'Confirmado por ambas partes'},
    ];

    final orden = ['Publicada', 'Aceptada', 'En Proceso', 'Completada'];
    final indiceActual = orden.indexOf(estado);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Así va tu servicio',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 17),
        ),
        const SizedBox(height: 16),
        ...List.generate(etapas.length, (i) {
          final completada = indiceActual >= 0 && i <= indiceActual;
          final esActual = i == indiceActual;

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: completada
                          ? ColoresApp.verdeAzulado
                          : const Color(0xFFE2E8F0),
                    ),
                    child: Center(
                      child: completada
                          ? const Icon(
                              Icons.check,
                              size: 15,
                              color: Colors.white,
                            )
                          : Text(
                              '${i + 1}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: ColoresApp.grisOscuro,
                              ),
                            ),
                    ),
                  ),
                  if (i < etapas.length - 1)
                    Container(
                      width: 2,
                      height: 28,
                      color: completada && i < indiceActual
                          ? ColoresApp.verdeAzulado
                          : const Color(0xFFE2E8F0),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        etapas[i]['titulo']!,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: esActual
                              ? FontWeight.w700
                              : FontWeight.w600,
                          color: esActual
                              ? ColoresApp.azulMarino
                              : (completada
                                    ? ColoresApp.azulMarino
                                    : ColoresApp.grisOscuro),
                        ),
                      ),
                      Text(
                        etapas[i]['subtitulo']!,
                        style: const TextStyle(
                          fontSize: 11,
                          color: ColoresApp.grisOscuro,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        }),
      ],
    );
  }

  Widget _contenido(Map<String, dynamic> servicio) {
    final uid = _uidActual;
    final esSolicitante = uid != null && servicio['solicitanteUid'] == uid;
    final esPrestador = uid != null && servicio['prestadorUid'] == uid;
    final esParticipante = esSolicitante || esPrestador;

    final estado = '${servicio['estado'] ?? 'Publicada'}';
    final finalizacionSolicitada = servicio['finalizacionSolicitada'] == true;

    final centavos = (servicio['montoCentavos'] as num?) ?? 0;
    final montoFormateado = RepositorioBilletera.dolares(centavos);
    final categoria = servicio['categoria']?.toString() ?? 'Servicio';

    final puedeCancelar =
        esParticipante &&
        ['Publicada', 'Aceptada', 'En Proceso'].contains(estado) &&
        servicio['pagoId'] == null;

    final bloqueado = _cargando || _procesando;

    return TarjetaHelpi(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Cabecera: Icono, Badge y Monto
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: ColoresApp.verdeMenta,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  _iconoCategoria(categoria),
                  size: 26,
                  color: ColoresApp.verdeAzulado,
                ),
              ),
              const SizedBox(width: 12),
              _badgeEstado(estado),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    montoFormateado,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: ColoresApp.azulMarino,
                    ),
                  ),
                  const Text(
                    'Sin cargos adicionales',
                    style: TextStyle(
                      fontSize: 10,
                      color: ColoresApp.grisOscuro,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Título y categoría
          Text(
            '${servicio['titulo'] ?? 'Servicio'}',
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            '$categoria · Solicitud HP-${_codigoCorto(widget.id)}',
            style: const TextStyle(fontSize: 13, color: ColoresApp.grisOscuro),
          ),

          const SizedBox(height: 18),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          const SizedBox(height: 18),

          // Descripción
          Text(
            'Una mano con esto',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontSize: 16),
          ),
          const SizedBox(height: 6),
          Text(
            '${servicio['descripcion'] ?? ''}',
            style: const TextStyle(
              fontSize: 14,
              color: ColoresApp.grisOscuro,
              height: 1.5,
            ),
          ),

          const SizedBox(height: 18),

          // Datos: Ubicación y Horario
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: ColoresApp.grisClaro,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.location_on_rounded,
                      size: 20,
                      color: ColoresApp.verdeAzulado,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${servicio['ciudad'] ?? ''} · ${servicio['sector'] ?? ''}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: ColoresApp.azulMarino,
                            ),
                          ),
                          const Text(
                            'Ubicación acordada del servicio',
                            style: TextStyle(
                              fontSize: 11,
                              color: ColoresApp.grisOscuro,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Ruta dentro de la app para quien atiende el servicio.
                    if (esPrestador || !esParticipante)
                      if (RutasMapa.coordenadas(servicio['ubicacion']) != null)
                        TextButton.icon(
                          onPressed: () =>
                              RutasMapa.abrirComoLlegar(context, servicio),
                          icon: const Icon(Icons.directions_outlined, size: 18),
                          label: const Text('Cómo llegar'),
                        ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Divider(height: 1, color: Color(0xFFE2E8F0)),
                ),
                Row(
                  children: [
                    const Icon(
                      Icons.access_time_rounded,
                      size: 20,
                      color: ColoresApp.verdeAzulado,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_fecha(servicio['fechaServicio'])} · ${servicio['horario'] ?? ''}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: ColoresApp.azulMarino,
                            ),
                          ),
                          const Text(
                            'Horario programado',
                            style: TextStyle(
                              fontSize: 11,
                              color: ColoresApp.grisOscuro,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Participantes
          Text(
            'Participantes',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontSize: 16),
          ),
          const SizedBox(height: 10),
          _tarjetaParticipante(
            rol: 'Solicitante',
            uid: servicio['solicitanteUid']?.toString(),
            perfil: _perfilSolicitante,
            esTuUsuario: esSolicitante,
          ),
          const SizedBox(height: 10),
          _tarjetaParticipante(
            rol: 'Prestador',
            uid: servicio['prestadorUid']?.toString(),
            perfil: _perfilPrestador,
            esTuUsuario: esPrestador,
          ),

          // Chat con la contraparte (cuando ya hay prestador asignado).
          if (esParticipante &&
              (servicio['prestadorUid']?.toString().isNotEmpty ?? false) &&
              estado != 'Publicada') ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const Key('boton_abrir_chat'),
                onPressed: () => _abrirChat(servicio, esSolicitante),
                icon: const Icon(Icons.chat_bubble_outline_rounded),
                label: Text(
                  ['Aceptada', 'En Proceso'].contains(estado)
                      ? (esSolicitante
                            ? 'Escribir al prestador'
                            : 'Escribir al solicitante')
                      : 'Ver mensajes del servicio',
                ),
              ),
            ),
          ],

          const SizedBox(height: 22),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          const SizedBox(height: 22),

          // Seguimiento del servicio
          if (estado == 'Cancelada') ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFFCE8E6),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFF87171)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.cancel_outlined,
                        color: Color(0xFFC5221F),
                        size: 20,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Solicitud cancelada',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFC5221F),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Motivo: ${servicio['motivoCancelacion'] ?? 'No especificado.'}',
                    style: const TextStyle(
                      fontSize: 13,
                      color: ColoresApp.grisOscuro,
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            _timeline(estado),
          ],

          if (servicio['historial'] is List &&
              (servicio['historial'] as List).isNotEmpty) ...[
            const SizedBox(height: 20),
            _historialEventos(servicio['historial'] as List),
          ],

          const SizedBox(height: 24),

          // Indicador de procesamiento
          if (_procesando) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 16),
          ],

          // Acciones y mensajes contextuales según rol y estado
          if (esSolicitante && estado == 'Publicada')
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: ColoresApp.verdeMenta,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: ColoresApp.verdeAzulado,
                    size: 20,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Tu solicitud está publicada y visible para prestadores de tu comunidad.',
                      style: TextStyle(
                        fontSize: 13,
                        color: ColoresApp.grisOscuro,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          if (esSolicitante && estado == 'Aceptada')
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFEDF3F9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.handshake_outlined,
                    color: Color(0xFF315F7C),
                    size: 20,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Un prestador aceptó tu solicitud. El servicio está pendiente de inicio.',
                      style: TextStyle(
                        fontSize: 13,
                        color: ColoresApp.grisOscuro,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          if (esPrestador && estado == 'Aceptada')
            FilledButton.icon(
              onPressed: bloqueado
                  ? null
                  : () => _ejecutar(
                      'iniciar',
                      'Iniciar servicio',
                      '¿Confirmas que vas a comenzar a realizar este trabajo?',
                    ),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Iniciar servicio'),
            ),

          if (esPrestador && estado == 'En Proceso' && !finalizacionSolicitada)
            FilledButton.icon(
              onPressed: bloqueado
                  ? null
                  : () => _ejecutar(
                      'finalizar',
                      'Solicitar finalización',
                      'Confirma que terminaste el trabajo. El solicitante revisará y confirmará la finalización.',
                    ),
              icon: const Icon(Icons.task_alt_rounded),
              label: const Text('Solicitar finalización'),
            ),

          if (esPrestador && estado == 'En Proceso' && finalizacionSolicitada)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.hourglass_top_rounded,
                    color: Color(0xFF92400E),
                    size: 20,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Ya solicitaste la finalización. Esperando confirmación del solicitante.',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF92400E),
                      ),
                    ),
                  ),
                ],
              ),
            ),

          if (esSolicitante &&
              estado == 'En Proceso' &&
              !finalizacionSolicitada)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFEDF3F9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.engineering_outlined,
                    color: Color(0xFF315F7C),
                    size: 20,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'El prestador está realizando el servicio acordado.',
                      style: TextStyle(
                        fontSize: 13,
                        color: ColoresApp.grisOscuro,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          if (esSolicitante &&
              estado == 'En Proceso' &&
              finalizacionSolicitada) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.notification_important_rounded,
                    color: Color(0xFF92400E),
                    size: 22,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'El prestador indicó que terminó el trabajo. Revisa el resultado antes de confirmar.',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF92400E),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: bloqueado
                  ? null
                  : () => _ejecutar(
                      'confirmar',
                      'Confirmar finalización',
                      '¿Confirmas que el servicio fue realizado satisfactoriamente?',
                    ),
              icon: const Icon(Icons.check_circle_outline_rounded),
              label: const Text('Confirmar finalización'),
            ),
          ],

          if (estado == 'Completada') ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFE6F4EA),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.verified_rounded,
                    color: Color(0xFF137333),
                    size: 22,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Este servicio fue completado satisfactoriamente.',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF137333),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (esParticipante)
              Builder(
                builder: (_) {
                  final yaCalifico = esSolicitante
                      ? servicio['calificadaPorSolicitante'] == true
                      : servicio['calificadaPorPrestador'] == true;
                  final calRaw = esSolicitante
                      ? servicio['calificacionSolicitante']
                      : servicio['calificacionPrestador'];
                  final puedeCalificar = _puedeCalificarServicio(servicio);

                  if (yaCalifico && calRaw is Map) {
                    final cal = Map<String, dynamic>.from(calRaw);
                    final estrellas = (cal['estrellas'] as num?)?.toInt() ?? 5;
                    final comentario = (cal['comentario'] ?? '')
                        .toString()
                        .trim();

                    return Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: ColoresApp.grisClaro,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.star_rounded,
                                  color: Color(0xFFF59E0B),
                                  size: 20,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Tu calificación ($estrellas/5 ★)',
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: ColoresApp.azulMarino,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (comentario.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                comentario,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: ColoresApp.grisOscuro,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }

                  if (puedeCalificar) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: FilledButton.icon(
                        key: const Key('boton_calificar_desde_detalle'),
                        onPressed: bloqueado ? null : _abrirDialogoCalificar,
                        icon: const Icon(
                          Icons.star_rounded,
                          color: Color(0xFFFDE68A),
                        ),
                        label: Text(
                          esSolicitante
                              ? 'Calificar al prestador'
                              : 'Calificar al solicitante',
                        ),
                      ),
                    );
                  }

                  return const SizedBox.shrink();
                },
              ),
          ],

          if (puedeCancelar) ...[
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: bloqueado
                  ? null
                  : () => _ejecutar('cancelar', 'Cancelar servicio', ''),
              icon: const Icon(Icons.cancel_outlined, size: 18),
              label: const Text('Cancelar servicio'),
              style: OutlinedButton.styleFrom(
                foregroundColor: ColoresApp.coral,
                side: const BorderSide(color: ColoresApp.coral),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],

          if (esSolicitante && estado == 'Publicada') ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: bloqueado ? null : _editarSolicitud,
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Editar solicitud'),
            ),
          ],

          if (esSolicitante) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: bloqueado ? null : _duplicarSolicitud,
              icon: const Icon(Icons.copy_all_outlined, size: 18),
              label: const Text('Crear solicitud similar'),
              style: OutlinedButton.styleFrom(
                foregroundColor: ColoresApp.verdeAzulado,
                side: const BorderSide(color: ColoresApp.verdeAzulado),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_procesando,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: _procesando
                ? null
                : () => Navigator.of(context).pop(_huboCambios),
          ),
          title: const Text('Detalle del servicio'),
          actions: [
            IconButton(
              onPressed: _cargando || _procesando ? null : () => _cargar(),
              tooltip: 'Actualizar servicio',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: FondoHelpi(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_cargando && _servicio == null)
                      const Padding(
                        padding: EdgeInsets.all(60),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    if (_error != null) ...[
                      TarjetaHelpi(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              _error!,
                              style: const TextStyle(color: ColoresApp.coral),
                            ),
                            const SizedBox(height: 12),
                            TextButton.icon(
                              onPressed: _cargando || _procesando
                                  ? null
                                  : () => _cargar(),
                              icon: const Icon(Icons.refresh),
                              label: const Text('Reintentar'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (_servicio != null) _contenido(_servicio!),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

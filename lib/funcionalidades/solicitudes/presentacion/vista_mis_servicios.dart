import 'dart:async';

import 'package:flutter/material.dart';

import '../../../nucleo/componentes/componentes_helpi.dart';
import '../../../nucleo/servicios/catalogo_categorias.dart';
import '../../../nucleo/servicios/cliente_api.dart';
import '../../../nucleo/tema/colores_app.dart';
import '../../registro/datos/repositorio_perfil.dart';
import '../../terminos/presentacion/pantalla_terminos.dart';
import '../datos/repositorio_solicitudes.dart';
import 'componentes/panel_calificacion_mutua.dart';
import 'componentes/panel_filtros_mis_servicios.dart';
import 'componentes/tarjeta_mi_servicio.dart';
import 'pantalla_detalle_servicio.dart';

enum PestanaMisServicios { todos, activos, finalizados }

class VistaMisServicios extends StatefulWidget {
  const VistaMisServicios({
    super.key,
    required this.esPrestador,
    this.alActualizarPerfil,
    this.repositorio,
  });

  final bool esPrestador;
  final ValueChanged<Map<String, dynamic>>? alActualizarPerfil;
  final RepositorioSolicitudes? repositorio;

  @override
  State<VistaMisServicios> createState() => _EstadoVistaMisServicios();
}

class _EstadoVistaMisServicios extends State<VistaMisServicios> {
  static const Color _azulMarino = Color(0xFF102847);
  static const Color _verdeInstitucional = Color(0xFF008577);
  static const Color _textoSecundario = Color(0xFF586575);
  static const Color _bordeSuave = Color(0xFFE2E8F0);

  static const Set<String> _estadosActivos = <String>{
    'Publicada',
    'Aceptada',
    'En Proceso',
  };

  late final RepositorioSolicitudes _repositorio;
  final _busqueda = TextEditingController();
  final List<Map<String, dynamic>> _servicios = [];
  bool _panelCalificacionAbierto = false;

  Timer? _temporizadorBusqueda;

  static List<String> get _categorias => CatalogoCategorias.conTodas;

  List<String> get _estadosDisponibles => widget.esPrestador
      ? const ['Todas', 'Aceptada', 'En Proceso', 'Completada', 'Cancelada']
      : const [
          'Todas',
          'Publicada',
          'Aceptada',
          'En Proceso',
          'Completada',
          'Cancelada',
        ];

  PestanaMisServicios _pestana = PestanaMisServicios.todos;
  String _filtroEstado = 'Todas';
  String _filtroCategoria = 'Todas';
  String _orden = 'recientes';

  int _versionConsulta = 0;
  bool _cargando = false;
  bool _cargandoMas = false;
  bool _actualizandoEnSegundoPlano = false;
  bool _requiereAceptarTerminos = false;
  String? _error;
  String? _cursor;

  bool get _tieneFiltrosPanelActivos =>
      _filtroEstado != 'Todas' ||
      _filtroCategoria != 'Todas' ||
      _orden != 'recientes';

  bool get _tieneFiltrosOBusqueda =>
      _tieneFiltrosPanelActivos || _busqueda.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _repositorio = widget.repositorio ?? RepositorioSolicitudes();
    _cargar();
  }

  @override
  void didUpdateWidget(covariant VistaMisServicios oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.esPrestador != widget.esPrestador) {
      setState(() {
        if (widget.esPrestador && _filtroEstado == 'Publicada') {
          _filtroEstado = 'Todas';
        }
      });
      _cargar();
    }
  }

  @override
  void dispose() {
    _temporizadorBusqueda?.cancel();
    _versionConsulta++;
    _busqueda.dispose();
    super.dispose();
  }

  static bool _esEstadoActivo(String estado) =>
      _estadosActivos.contains(estado);

  bool _perteneceAPestana(Map<String, dynamic> servicio) {
    final estado = (servicio['estado'] ?? 'Publicada').toString();
    switch (_pestana) {
      case PestanaMisServicios.todos:
        return true;
      case PestanaMisServicios.activos:
        return _esEstadoActivo(estado);
      case PestanaMisServicios.finalizados:
        return !_esEstadoActivo(estado);
    }
  }

  List<Map<String, dynamic>> get _serviciosVisibles =>
      _servicios.where(_perteneceAPestana).toList(growable: false);

  void _alCambiarBusqueda(String _) {
    _temporizadorBusqueda?.cancel();
    setState(() {});
    _temporizadorBusqueda = Timer(const Duration(milliseconds: 350), () {
      if (mounted) {
        _cargar();
      }
    });
  }

  void _seleccionarPestana(PestanaMisServicios nueva) {
    if (_pestana == nueva) return;
    var recargar = false;
    setState(() {
      _pestana = nueva;
      if (_filtroEstado != 'Todas') {
        final estadoEsActivo = _esEstadoActivo(_filtroEstado);
        final incompatible =
            (nueva == PestanaMisServicios.activos && !estadoEsActivo) ||
            (nueva == PestanaMisServicios.finalizados && estadoEsActivo);
        if (incompatible) {
          _filtroEstado = 'Todas';
          recargar = true;
        }
      }
    });
    if (recargar) {
      _cargar();
    }
  }

  void _limpiarFiltros() {
    _temporizadorBusqueda?.cancel();
    setState(() {
      _filtroEstado = 'Todas';
      _filtroCategoria = 'Todas';
      _orden = 'recientes';
      _busqueda.clear();
    });
    _cargar();
  }

  Future<void> _abrirPanelFiltros() async {
    final resultado = await mostrarPanelFiltrosMisServicios(
      context: context,
      categorias: _categorias,
      estados: _estadosDisponibles,
      categoriaInicial: _filtroCategoria,
      estadoInicial: _filtroEstado,
      ordenInicial: _orden,
    );

    if (!mounted || resultado == null) return;

    final cambio =
        resultado.categoria != _filtroCategoria ||
        resultado.estado != _filtroEstado ||
        resultado.orden != _orden;

    setState(() {
      _filtroCategoria = resultado.categoria;
      _filtroEstado = resultado.estado;
      _orden = resultado.orden;

      // Si el usuario eligió un estado específico incompatible con la pestaña
      // actual, ajusta la pestaña para que los resultados sean visibles.
      if (_filtroEstado != 'Todas') {
        final esActivo = _esEstadoActivo(_filtroEstado);
        if (_pestana == PestanaMisServicios.activos && !esActivo) {
          _pestana = PestanaMisServicios.finalizados;
        } else if (_pestana == PestanaMisServicios.finalizados && esActivo) {
          _pestana = PestanaMisServicios.activos;
        }
      }
    });

    if (cambio) {
      await _cargar();
    }
  }

  Future<void> _cargar({
    bool mas = false,
    bool mantenerListaVisible = false,
  }) async {
    if (mas && (_cargando || _cargandoMas || _cursor == null)) return;

    final int version = mas ? _versionConsulta : ++_versionConsulta;
    final String? cursorConsulta = mas ? _cursor : null;
    final textoBusqueda = _busqueda.text.trim();

    setState(() {
      _error = null;
      _requiereAceptarTerminos = false;
      if (mas) {
        _cargandoMas = true;
      } else if (mantenerListaVisible && _servicios.isNotEmpty) {
        _actualizandoEnSegundoPlano = true;
      } else {
        _cargando = true;
        _servicios.clear();
        _cursor = null;
      }
    });

    try {
      final filtros = <String, String>{
        if (widget.esPrestador) 'aceptadas': 'true',
        if (!widget.esPrestador) 'mias': 'true',
        if (_filtroEstado != 'Todas') 'estado': _filtroEstado,
        if (_filtroCategoria != 'Todas') 'categoria': _filtroCategoria,
        if (textoBusqueda.isNotEmpty) 'busqueda': textoBusqueda,
        'orden': _orden,
        if (mas && cursorConsulta != null) 'cursor': cursorConsulta,
      };

      final pagina = await _repositorio.listar(filtros);

      if (!mounted || version != _versionConsulta) return;

      setState(() {
        if (!mas) {
          _servicios.clear();
        }
        final ids = _servicios.map((s) => s['id']).toSet();
        _servicios.addAll(pagina.datos.where((s) => ids.add(s['id'])));

        _cursor = pagina.cursor;
        _cargando = false;
        _cargandoMas = false;
        _actualizandoEnSegundoPlano = false;
      });
    } catch (error) {
      if (!mounted || version != _versionConsulta) return;

      final faltaAceptacion =
          error is ErrorApiHelpi && error.esFaltaAceptacionTerminos;

      setState(() {
        _requiereAceptarTerminos = faltaAceptacion;
        _error = error.toString().replaceFirst('Exception: ', '');
        _cargando = false;
        _cargandoMas = false;
        _actualizandoEnSegundoPlano = false;
      });
    }
  }

  Future<void> _calificarDesdeHistorial(Map<String, dynamic> servicio) async {
    if (_panelCalificacionAbierto || _cargando) return;

    final id = servicio['id']?.toString().trim() ?? '';
    if (id.isEmpty) return;

    final calificandoAPrestador = !widget.esPrestador;
    final destinoUid = calificandoAPrestador
        ? servicio['prestadorUid']?.toString().trim()
        : servicio['solicitanteUid']?.toString().trim();

    if (destinoUid == null || destinoUid.isEmpty) return;

    _panelCalificacionAbierto = true;
    Map<String, dynamic>? resultado;
    try {
      final perfilContraparte = await _repositorio.obtenerPerfilPublico(
        destinoUid,
        rol: calificandoAPrestador ? 'prestador' : 'solicitante',
      );
      if (!mounted) return;

      resultado = await mostrarPanelCalificacionMutua(
        context: context,
        calificandoAPrestador: calificandoAPrestador,
        nombreContraparte:
            (perfilContraparte?['nombre'] ??
                    (calificandoAPrestador ? 'Prestador' : 'Solicitante'))
                .toString(),
        tituloServicio: (servicio['titulo'] ?? '').toString(),
        fotoBase64: perfilContraparte?['fotoBase64'],
        fotoUrl: perfilContraparte?['fotoUrl'],
        alEnviar: (estrellas, comentario) => _repositorio.calificar(
          id,
          estrellas: estrellas,
          comentario: comentario,
        ),
      );
    } finally {
      _panelCalificacionAbierto = false;
    }

    if (!mounted || resultado == null) return;

    aviso(context, '¡Gracias por compartir tu experiencia!');
    await _cargar(mantenerListaVisible: true);
  }

  Future<void> _abrirDetalle(Map<String, dynamic> servicio) async {
    final id = servicio['id']?.toString();

    if (id == null || id.isEmpty) {
      aviso(context, 'No se encontró el identificador del servicio.');
      return;
    }

    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => PantallaDetalleServicio(id: id)),
    );

    if (!mounted) return;

    // Refresca manteniendo la lista visible para conservar la posición de scroll.
    await _cargar(mantenerListaVisible: true);
  }

  Widget _construirEncabezadoSeccion() {
    return Row(
      children: [
        const Expanded(
          child: Text(
            'Mis servicios',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: _azulMarino,
              letterSpacing: -0.4,
            ),
          ),
        ),
        IconButton(
          key: const Key('boton_actualizar_mis_servicios'),
          onPressed: (_cargando || _cargandoMas || _actualizandoEnSegundoPlano)
              ? null
              : () => _cargar(mantenerListaVisible: _servicios.isNotEmpty),
          tooltip: 'Actualizar',
          icon: _actualizandoEnSegundoPlano
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: _verdeInstitucional,
                  ),
                )
              : const Icon(
                  Icons.refresh_rounded,
                  color: _verdeInstitucional,
                  size: 24,
                ),
        ),
      ],
    );
  }

  Widget _construirFilaBusquedaYFiltros() {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 48,
            child: TextField(
              key: const Key('campo_busqueda_mis_servicios'),
              controller: _busqueda,
              onChanged: _alCambiarBusqueda,
              onSubmitted: (_) {
                _temporizadorBusqueda?.cancel();
                _cargar();
              },
              textInputAction: TextInputAction.search,
              style: const TextStyle(fontSize: 14.5, color: _azulMarino),
              decoration: InputDecoration(
                hintText: 'Buscar servicio',
                hintStyle: const TextStyle(
                  fontSize: 14.5,
                  color: _textoSecundario,
                ),
                filled: true,
                fillColor: ColoresApp.blanco,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: _textoSecundario,
                  size: 22,
                ),
                suffixIcon: _busqueda.text.isNotEmpty
                    ? IconButton(
                        key: const Key('boton_limpiar_busqueda_mis_servicios'),
                        tooltip: 'Borrar búsqueda',
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 19,
                          color: _textoSecundario,
                        ),
                        onPressed: () {
                          _temporizadorBusqueda?.cancel();
                          setState(() => _busqueda.clear());
                          _cargar();
                        },
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _bordeSuave),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _bordeSuave),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(
                    color: _verdeInstitucional,
                    width: 1.4,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Tooltip(
          message: 'Filtros',
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Material(
                color: _azulMarino,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const Key('boton_filtros_mis_servicios'),
                  onTap: _abrirPanelFiltros,
                  child: const SizedBox(
                    width: 48,
                    height: 48,
                    child: Icon(
                      Icons.tune_rounded,
                      color: ColoresApp.blanco,
                      size: 22,
                    ),
                  ),
                ),
              ),
              if (_tieneFiltrosPanelActivos)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    key: const Key('indicador_filtros_activos_mis_servicios'),
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: _verdeInstitucional,
                      shape: BoxShape.circle,
                      border: Border.all(color: ColoresApp.blanco, width: 2),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _construirPestanas() {
    const opciones = <(PestanaMisServicios, String)>[
      (PestanaMisServicios.todos, 'Todos'),
      (PestanaMisServicios.activos, 'Activos'),
      (PestanaMisServicios.finalizados, 'Finalizados'),
    ];

    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _bordeSuave)),
      ),
      child: Row(
        children: opciones.map((item) {
          final pestana = item.$1;
          final etiqueta = item.$2;
          final activa = _pestana == pestana;

          return Expanded(
            child: InkWell(
              key: Key('pestana_mis_servicios_${pestana.name}'),
              onTap: () => _seleccionarPestana(pestana),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    child: Text(
                      etiqueta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: activa ? FontWeight.w700 : FontWeight.w500,
                        color: activa ? _verdeInstitucional : _textoSecundario,
                      ),
                    ),
                  ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: 2.5,
                    decoration: BoxDecoration(
                      color: activa ? _verdeInstitucional : Colors.transparent,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _construirEstadoVacio() {
    final String mensaje;
    final IconData icono;

    if (_tieneFiltrosOBusqueda) {
      mensaje = 'No encontramos servicios con estos filtros.';
      icono = Icons.search_off_rounded;
    } else {
      icono = Icons.work_outline_rounded;
      mensaje = switch (_pestana) {
        PestanaMisServicios.todos => 'Aún no tienes servicios.',
        PestanaMisServicios.activos => 'No tienes servicios activos.',
        PestanaMisServicios.finalizados =>
          'Aún no tienes servicios finalizados.',
      };
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(
              color: Color(0xFFE6F4F1),
              shape: BoxShape.circle,
            ),
            child: Icon(icono, size: 26, color: _verdeInstitucional),
          ),
          const SizedBox(height: 12),
          Text(
            mensaje,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: _textoSecundario,
            ),
          ),
          if (_tieneFiltrosOBusqueda) ...[
            const SizedBox(height: 10),
            TextButton(
              key: const Key('boton_restablecer_vacio_mis_servicios'),
              onPressed: _limpiarFiltros,
              style: TextButton.styleFrom(foregroundColor: _verdeInstitucional),
              child: const Text(
                'Restablecer',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _construirError() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: ColoresApp.blanco,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _bordeSuave),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _error!,
              style: const TextStyle(color: Color(0xFFB42318), fontSize: 13.5),
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                if (_requiereAceptarTerminos)
                  FilledButton.icon(
                    onPressed: (_cargando || _cargandoMas)
                        ? null
                        : () async {
                            final perfil = await RepositorioPerfil().leer();
                            if (!mounted) return;
                            final perfilActualizado = await Navigator.of(
                              context,
                            ).push<Map<String, dynamic>>(
                              MaterialPageRoute<Map<String, dynamic>>(
                                builder: (_) => PantallaTerminos(
                                  modo: ModoTerminos.obligatorio,
                                  perfil: perfil,
                                  retornarAlAceptar: true,
                                ),
                              ),
                            );

                            if (!mounted) return;
                            if (perfilActualizado != null) {
                              widget.alActualizarPerfil?.call(
                                perfilActualizado,
                              );
                              await _cargar();
                            }
                          },
                    icon: const Icon(Icons.gavel_rounded, size: 18),
                    label: const Text('Revisar y aceptar términos'),
                  ),
                TextButton.icon(
                  onPressed: (_cargando || _cargandoMas)
                      ? null
                      : () => _cargar(),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Reintentar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _construirTarjeta(Map<String, dynamic> servicio) {
    return TarjetaMiServicio(
      servicio: servicio,
      esPrestador: widget.esPrestador,
      deshabilitarAcciones: _cargando,
      alAbrirDetalle: () => _abrirDetalle(servicio),
      alCalificar: () => _calificarDesdeHistorial(servicio),
    );
  }

  Widget _construirListadoResponsive(
    List<Map<String, dynamic>> visibles,
    double anchoDisponible,
  ) {
    final dosColumnas = anchoDisponible >= 720;

    if (!dosColumnas) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < visibles.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            _construirTarjeta(visibles[i]),
          ],
        ],
      );
    }

    final filas = <Widget>[];
    for (var i = 0; i < visibles.length; i += 2) {
      final primero = visibles[i];
      final segundo = i + 1 < visibles.length ? visibles[i + 1] : null;
      if (i > 0) filas.add(const SizedBox(height: 12));
      filas.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _construirTarjeta(primero)),
            const SizedBox(width: 14),
            Expanded(
              child: segundo != null
                  ? _construirTarjeta(segundo)
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: filas,
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibles = _serviciosVisibles;

    return LayoutBuilder(
      builder: (context, espacio) {
        final anchoContenido = espacio.maxWidth > 1040
            ? 1040.0
            : espacio.maxWidth;

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _construirEncabezadoSeccion(),
                const SizedBox(height: 10),
                _construirFilaBusquedaYFiltros(),
                const SizedBox(height: 10),
                _construirPestanas(),
                const SizedBox(height: 14),
                if (_error != null) _construirError(),
                if (!_cargando && _error == null && visibles.isEmpty)
                  _construirEstadoVacio(),
                if (visibles.isNotEmpty)
                  _construirListadoResponsive(visibles, anchoContenido),
                if (_cargando || _cargandoMas)
                  const Padding(
                    padding: EdgeInsets.all(28),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: _verdeInstitucional,
                      ),
                    ),
                  ),
                if (!_cargando &&
                    !_cargandoMas &&
                    _cursor != null &&
                    _error == null) ...[
                  const SizedBox(height: 14),
                  Center(
                    child: OutlinedButton.icon(
                      key: const Key('boton_cargar_mas_mis_servicios'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _verdeInstitucional,
                        side: const BorderSide(color: _bordeSuave),
                        backgroundColor: ColoresApp.blanco,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => _cargar(mas: true),
                      icon: const Icon(Icons.expand_more_rounded),
                      label: const Text(
                        'Cargar más',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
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

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../nucleo/componentes/componentes_helpi.dart';
import '../../../nucleo/tema/colores_app.dart';
import '../../solicitudes/datos/repositorio_solicitudes.dart';

/// Rol público consultado en la pantalla de perfil.
enum RolPerfilPublico {
  prestador,
  solicitante;

  String get clave => this == RolPerfilPublico.solicitante
      ? 'solicitante'
      : 'prestador';

  String get tituloPantalla => this == RolPerfilPublico.solicitante
      ? 'Perfil del solicitante'
      : 'Perfil del prestador';

  String get etiquetaRol => this == RolPerfilPublico.solicitante
      ? 'Solicitante'
      : 'Prestador';
}

/// Pantalla unificada para consultar el perfil público de un solicitante o de
/// un prestador, diferenciando estadísticas, reseñas e información por rol.
class PantallaPerfilPrestador extends StatefulWidget {
  const PantallaPerfilPrestador({
    super.key,
    required this.uidPrestador,
    this.rol = RolPerfilPublico.prestador,
    this.perfilInicial,
    this.repositorio,
  });

  final String uidPrestador;
  final RolPerfilPublico rol;
  final Map<String, dynamic>? perfilInicial;
  final RepositorioSolicitudes? repositorio;

  @override
  State<PantallaPerfilPrestador> createState() =>
      _EstadoPantallaPerfilPrestador();
}

class _EstadoPantallaPerfilPrestador extends State<PantallaPerfilPrestador> {
  static const List<String> _mesesCortos = <String>[
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sep',
    'oct',
    'nov',
    'dic',
  ];

  late final RepositorioSolicitudes _repositorio;
  final List<Map<String, dynamic>> _resenas = [];

  Map<String, dynamic>? _perfil;
  double? _promedio;
  int _totalCalificaciones = 0;
  int _serviciosCompletados = 0;
  bool _bloqueadoPorMi = false;
  bool _esPropio = false;
  String? _cursor;

  bool _cargando = true;
  bool _cargandoMas = false;
  bool _procesandoAccion = false;
  String? _error;

  bool get _esVistaPrestador => widget.rol == RolPerfilPublico.prestador;

  @override
  void initState() {
    super.initState();
    _repositorio = widget.repositorio ?? RepositorioSolicitudes();
    if (widget.perfilInicial != null) {
      _aplicarDatosPerfil(Map<String, dynamic>.from(widget.perfilInicial!));
    }
    _cargar();
  }

  void _aplicarDatosPerfil(Map<String, dynamic> datos) {
    _perfil = datos;
    final prom = datos['promedio'];
    _promedio = prom is num ? prom.toDouble() : null;
    final tot = datos['totalCalificaciones'];
    _totalCalificaciones = tot is num ? tot.toInt() : 0;
    final comp = datos['serviciosCompletados'];
    _serviciosCompletados = comp is num ? comp.toInt() : 0;
    _bloqueadoPorMi = datos['bloqueadoPorMi'] == true;
    _esPropio = datos['esPropio'] == true;
  }

  Uint8List? _decodificarBase64(dynamic valor) {
    if (valor is Uint8List && valor.isNotEmpty) return valor;
    if (valor is String && valor.trim().isNotEmpty) {
      try {
        return base64Decode(valor.trim());
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  ImageProvider? _imagenPerfil(dynamic fotoBase64, dynamic fotoUrl) {
    final bytes = _decodificarBase64(fotoBase64);
    if (bytes != null) return MemoryImage(bytes);
    final url = (fotoUrl ?? '').toString().trim();
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return NetworkImage(url);
    }
    return null;
  }

  String _fecha(dynamic valor) {
    final fecha = DateTime.tryParse(valor?.toString() ?? '')?.toLocal();
    if (fecha == null) return '';
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dos(fecha.day)}/${dos(fecha.month)}/${fecha.year}';
  }

  String _fechaIncorporacion(dynamic valor) {
    final fecha = DateTime.tryParse(valor?.toString() ?? '')?.toLocal();
    if (fecha == null) return '';
    return 'En Helpi desde ${_mesesCortos[fecha.month - 1]} ${fecha.year}';
  }

  Future<void> _cargar({bool mas = false}) async {
    if (mas && (_cargando || _cargandoMas || _cursor == null)) return;

    setState(() {
      _error = null;
      if (mas) {
        _cargandoMas = true;
      } else {
        _cargando = true;
        _resenas.clear();
        _cursor = null;
      }
    });

    try {
      if (!mas) {
        final perfilPublico = await _repositorio.consultarPerfilPublico(
          widget.uidPrestador,
          rol: widget.rol.clave,
        );
        if (!mounted) return;
        _aplicarDatosPerfil(perfilPublico);
      }

      final pagina = await _repositorio.listarCalificacionesPerfil(
        widget.uidPrestador,
        rol: widget.rol.clave,
        cursor: mas ? _cursor : null,
      );

      if (!mounted) return;

      setState(() {
        final ids = _resenas.map((r) => r['id']).toSet();
        _resenas.addAll(pagina.datos.where((r) => ids.add(r['id'])));
        _promedio = pagina.promedio ?? _promedio;
        _totalCalificaciones = pagina.totalCalificaciones;
        _cursor = pagina.cursor;
        _cargando = false;
        _cargandoMas = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _cargando = false;
        _cargandoMas = false;
      });
    }
  }

  Future<void> _confirmarBloqueo({required bool bloquear}) async {
    if (_procesandoAccion) return;

    final nombre = (_perfil?['nombre'] ?? 'este usuario').toString();
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogo) => AlertDialog(
        title: Text(bloquear ? 'Bloquear usuario' : 'Desbloquear usuario'),
        content: Text(
          bloquear
              ? '¿Deseas bloquear a $nombre? No podrán aceptar ni coordinar nuevos servicios entre sí.'
              : '¿Deseas desbloquear a $nombre para volver a interactuar en Helpi?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogo, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: bloquear
                ? FilledButton.styleFrom(backgroundColor: ColoresApp.coral)
                : null,
            onPressed: () => Navigator.pop(dialogo, true),
            child: Text(bloquear ? 'Bloquear' : 'Desbloquear'),
          ),
        ],
      ),
    );

    if (confirmado != true || !mounted) return;

    setState(() => _procesandoAccion = true);

    try {
      if (bloquear) {
        await _repositorio.bloquearUsuario(widget.uidPrestador);
      } else {
        await _repositorio.desbloquearUsuario(widget.uidPrestador);
      }
      if (!mounted) return;
      setState(() => _bloqueadoPorMi = bloquear);
      aviso(
        context,
        bloquear
            ? 'Usuario bloqueado correctamente.'
            : 'Usuario desbloqueado correctamente.',
      );
    } catch (error) {
      if (!mounted) return;
      aviso(context, error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _procesandoAccion = false);
    }
  }

  Future<void> _abrirDialogoReporte() async {
    if (_procesandoAccion) return;

    var motivoTexto = '';
    final formulario = GlobalKey<FormState>();

    final motivo = await showDialog<String>(
      context: context,
      builder: (dialogo) => AlertDialog(
        title: const Text('Reportar usuario'),
        content: Form(
          key: formulario,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Cuéntanos brevemente el motivo del reporte. El equipo de Helpi revisará el caso.',
                  style: TextStyle(fontSize: 13, color: ColoresApp.grisOscuro),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  maxLines: 4,
                  maxLength: 500,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Motivo del reporte',
                    hintText: 'Describe lo ocurrido (mínimo 10 caracteres)…',
                  ),
                  onChanged: (valor) => motivoTexto = valor,
                  validator: (valor) {
                    final limpio = valor?.trim() ?? '';
                    if (limpio.length < 10) {
                      return 'Escribe al menos 10 caracteres.';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogo),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ColoresApp.coral),
            onPressed: () {
              if (formulario.currentState!.validate()) {
                Navigator.pop(dialogo, motivoTexto.trim());
              }
            },
            child: const Text('Enviar reporte'),
          ),
        ],
      ),
    );

    if (motivo == null || !mounted) return;

    setState(() => _procesandoAccion = true);

    try {
      await _repositorio.reportarUsuario(
        destinoUid: widget.uidPrestador,
        motivo: motivo,
      );
      if (!mounted) return;
      aviso(context, 'Tu reporte fue enviado al equipo de Helpi.');
    } catch (error) {
      if (!mounted) return;
      aviso(context, error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _procesandoAccion = false);
    }
  }

  Widget _estrellas(int cantidad) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (indice) {
        final activa = indice < cantidad;
        return Icon(
          activa ? Icons.star_rounded : Icons.star_border_rounded,
          size: 17,
          color: activa ? const Color(0xFFF59E0B) : const Color(0xFFCBD5E1),
        );
      }),
    );
  }

  Widget _tarjetaBase({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(16),
  }) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: ColoresApp.blanco,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: ColoresApp.bordeSuave),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A15324F),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _etiquetaBadge({
    required IconData icono,
    required String texto,
    required Color fondo,
    required Color colorTexto,
    required Color colorIcono,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono, size: 14, color: colorIcono),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              texto,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: colorTexto,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tarjetaIdentidad() {
    final nombre =
        (_perfil?['nombre'] ??
                (_esVistaPrestador
                    ? 'Prestador de la comunidad'
                    : 'Solicitante de la comunidad'))
            .toString()
            .trim();
    final ciudad = (_perfil?['ciudad'] ?? '').toString().trim();
    final fechaIngreso = _fechaIncorporacion(_perfil?['fechaRegistro']);
    final telefonoVerificado = _perfil?['telefonoVerificado'] == true;
    final proveedorVerificado = _perfil?['proveedorVerificado'] == true;
    final imagen = _imagenPerfil(
      _perfil?['fotoBase64'] ?? _perfil?['foto'],
      _perfil?['fotoUrl'],
    );

    final badges = <Widget>[
      _etiquetaBadge(
        icono: _esVistaPrestador
            ? Icons.volunteer_activism_outlined
            : Icons.person_search_outlined,
        texto: widget.rol.etiquetaRol,
        fondo: ColoresApp.verdeMenta,
        colorTexto: ColoresApp.azulTitulo,
        colorIcono: ColoresApp.verdeAzulado,
      ),
      if (_esVistaPrestador && proveedorVerificado)
        _etiquetaBadge(
          icono: Icons.verified_rounded,
          texto: 'Prestador verificado',
          fondo: const Color(0xFFE8F7EE),
          colorTexto: const Color(0xFF166534),
          colorIcono: const Color(0xFF15803D),
        ),
      if (telefonoVerificado)
        _etiquetaBadge(
          icono: Icons.verified_user_outlined,
          texto: 'Teléfono verificado',
          fondo: const Color(0xFFEDF6F9),
          colorTexto: ColoresApp.turquesaOscuro,
          colorIcono: ColoresApp.verdeAzulado,
        ),
    ];

    return _tarjetaBase(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 92,
            height: 92,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: ColoresApp.verdeMenta, width: 3),
            ),
            child: CircleAvatar(
              radius: 44,
              backgroundColor: ColoresApp.verdeMenta,
              backgroundImage: imagen,
              child: imagen == null
                  ? Text(
                      nombre.isNotEmpty ? nombre[0].toUpperCase() : 'H',
                      style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        color: ColoresApp.verdeAzulado,
                      ),
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            nombre.isEmpty ? 'Usuario de Helpi' : nombre,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: ColoresApp.azulTitulo,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: badges,
          ),
          if (ciudad.isNotEmpty || fechaIngreso.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 6,
              children: [
                if (ciudad.isNotEmpty)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        size: 16,
                        color: ColoresApp.verdeAzulado,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          ciudad,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: ColoresApp.grisDescripcion,
                          ),
                        ),
                      ),
                    ],
                  ),
                if (fechaIngreso.isNotEmpty)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.calendar_today_outlined,
                        size: 15,
                        color: ColoresApp.verdeAzulado,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          fechaIngreso,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: ColoresApp.grisDescripcion,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ],
          if (_bloqueadoPorMi) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF5F5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.block_rounded,
                    size: 18,
                    color: ColoresApp.coral,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Has bloqueado a este usuario.',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: ColoresApp.azulTitulo,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _procesandoAccion
                        ? null
                        : () => _confirmarBloqueo(bloquear: false),
                    child: const Text('Desbloquear'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tarjetaEstadisticas() {
    final tieneCalificaciones = _promedio != null && _totalCalificaciones > 0;

    return _tarjetaBase(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: _IndicadorEstadistica(
              icono: Icons.star_rounded,
              colorIcono: const Color(0xFFF59E0B),
              valor: tieneCalificaciones
                  ? _promedio!.toStringAsFixed(1)
                  : '—',
              etiqueta: 'Calificación',
            ),
          ),
          Container(width: 1, height: 38, color: ColoresApp.bordeSuave),
          Expanded(
            child: _IndicadorEstadistica(
              icono: Icons.task_alt_rounded,
              colorIcono: ColoresApp.verdeAzulado,
              valor: '$_serviciosCompletados',
              etiqueta: 'Completados',
            ),
          ),
          Container(width: 1, height: 38, color: ColoresApp.bordeSuave),
          Expanded(
            child: _IndicadorEstadistica(
              icono: Icons.reviews_outlined,
              colorIcono: ColoresApp.azulTitulo,
              valor: '$_totalCalificaciones',
              etiqueta: _totalCalificaciones == 1 ? 'Reseña' : 'Reseñas',
            ),
          ),
        ],
      ),
    );
  }

  Widget _tarjetaResena(Map<String, dynamic> resena) {
    final autor = (resena['autorNombre'] ?? 'Usuario de Helpi').toString();
    final esEliminado = autor == 'Usuario eliminado';
    final estrellas = (resena['estrellas'] as num?)?.toInt() ?? 5;
    final comentario = (resena['comentario'] ?? '').toString().trim();
    final tituloServicio = (resena['tituloSolicitud'] ?? '').toString().trim();
    final fecha = _fecha(resena['creada']);
    final fotoAutor = esEliminado
        ? null
        : _imagenPerfil(resena['autorFotoBase64'], resena['autorFotoUrl']);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ColoresApp.grisClaro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ColoresApp.bordeSuave),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: ColoresApp.verdeMenta,
                backgroundImage: fotoAutor,
                child: fotoAutor == null
                    ? (esEliminado
                          ? const Icon(
                              Icons.person_off_outlined,
                              size: 16,
                              color: ColoresApp.grisOscuro,
                            )
                          : Text(
                              autor.isNotEmpty ? autor[0].toUpperCase() : 'U',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: ColoresApp.verdeAzulado,
                              ),
                            ))
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      autor,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: ColoresApp.azulTitulo,
                      ),
                    ),
                    if (fecha.isNotEmpty)
                      Text(
                        fecha,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: ColoresApp.grisDescripcion,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _estrellas(estrellas),
            ],
          ),
          if (tituloServicio.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Servicio: $tituloServicio',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: ColoresApp.turquesaOscuro,
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            comentario.isEmpty
                ? 'Calificación sin comentario escrito.'
                : comentario,
            style: TextStyle(
              fontSize: 13.5,
              fontStyle: comentario.isEmpty
                  ? FontStyle.italic
                  : FontStyle.normal,
              color: ColoresApp.grisDescripcion,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final presentacion = (_perfil?['presentacion'] ?? '').toString().trim();
    final habilidades = (_perfil?['habilidades'] ?? '').toString().trim();
    final disponibilidad = (_perfil?['disponibilidad'] ?? '').toString().trim();
    final categorias = _perfil?['categorias'];
    final listaCategorias = _esVistaPrestador && categorias is List
        ? categorias
              .map((c) => c.toString().trim())
              .where((c) => c.isNotEmpty)
              .toList()
        : <String>[];

    final mostrarMenuAcciones = _perfil != null && !_esPropio;

    return Scaffold(
      backgroundColor: ColoresApp.fondoInicio,
      appBar: AppBar(
        backgroundColor: ColoresApp.blanco,
        surfaceTintColor: Colors.transparent,
        title: Text(
          widget.rol.tituloPantalla,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: ColoresApp.azulTitulo,
          ),
        ),
        actions: [
          IconButton(
            onPressed: (_cargando || _cargandoMas || _procesandoAccion)
                ? null
                : () => _cargar(),
            tooltip: 'Actualizar',
            icon: const Icon(
              Icons.refresh_rounded,
              color: ColoresApp.verdeAzulado,
            ),
          ),
          if (mostrarMenuAcciones)
            PopupMenuButton<String>(
              key: const Key('menu_acciones_perfil_publico'),
              tooltip: 'Opciones del perfil',
              enabled: !_procesandoAccion,
              onSelected: (accion) {
                if (accion == 'reportar') {
                  _abrirDialogoReporte();
                } else if (accion == 'bloquear') {
                  _confirmarBloqueo(bloquear: true);
                } else if (accion == 'desbloquear') {
                  _confirmarBloqueo(bloquear: false);
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem<String>(
                  value: 'reportar',
                  child: Row(
                    children: [
                      Icon(Icons.flag_outlined, size: 18),
                      SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'Reportar usuario',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuItem<String>(
                  value: _bloqueadoPorMi ? 'desbloquear' : 'bloquear',
                  child: Row(
                    children: [
                      Icon(
                        _bloqueadoPorMi
                            ? Icons.lock_open_rounded
                            : Icons.block_outlined,
                        size: 18,
                        color: _bloqueadoPorMi
                            ? ColoresApp.verdeAzulado
                            : ColoresApp.coral,
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          _bloqueadoPorMi
                              ? 'Desbloquear usuario'
                              : 'Bloquear usuario',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_procesandoAccion) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: const LinearProgressIndicator(minHeight: 3),
                    ),
                    const SizedBox(height: 12),
                  ],

                  if (_cargando && _perfil == null) ...[
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 64),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ] else if (_error != null && _perfil == null) ...[
                    _tarjetaBase(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.person_off_outlined,
                            size: 42,
                            color: ColoresApp.coral,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: ColoresApp.azulTitulo,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: [
                              FilledButton.icon(
                                onPressed: () => _cargar(),
                                icon: const Icon(
                                  Icons.refresh_rounded,
                                  size: 18,
                                ),
                                label: const Text('Reintentar'),
                              ),
                              OutlinedButton(
                                onPressed: () => Navigator.of(context).pop(),
                                child: const Text('Volver'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    // B. Tarjeta de identidad
                    _tarjetaIdentidad(),
                    const SizedBox(height: 14),

                    // C. Estadísticas horizontales (3 indicadores)
                    _tarjetaEstadisticas(),

                    // D. Sobre mí
                    if (presentacion.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      _tarjetaBase(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Sobre mí',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: ColoresApp.azulTitulo,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              presentacion,
                              style: const TextStyle(
                                fontSize: 14,
                                color: ColoresApp.grisDescripcion,
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // E. Categorías y habilidades (solo prestador)
                    if (_esVistaPrestador &&
                        (listaCategorias.isNotEmpty ||
                            habilidades.isNotEmpty)) ...[
                      const SizedBox(height: 14),
                      _tarjetaBase(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (listaCategorias.isNotEmpty) ...[
                              const Text(
                                'Categorías',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: ColoresApp.azulTitulo,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: listaCategorias
                                    .map(
                                      (cat) => Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color:
                                              ColoresApp.azulEtiquetaCategoria,
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: Text(
                                          cat,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: ColoresApp.negroDestacado,
                                          ),
                                        ),
                                      ),
                                    )
                                    .toList(),
                              ),
                            ],
                            if (listaCategorias.isNotEmpty &&
                                habilidades.isNotEmpty)
                              const SizedBox(height: 14),
                            if (habilidades.isNotEmpty) ...[
                              const Text(
                                'Habilidades',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: ColoresApp.azulTitulo,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                habilidades,
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: ColoresApp.grisDescripcion,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],

                    // F. Disponibilidad (solo prestador)
                    if (_esVistaPrestador && disponibilidad.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      _tarjetaBase(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: ColoresApp.verdeMenta,
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: const Icon(
                                Icons.schedule_outlined,
                                size: 20,
                                color: ColoresApp.verdeAzulado,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Disponibilidad',
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w700,
                                      color: ColoresApp.azulTitulo,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    disponibilidad,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: ColoresApp.grisDescripcion,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // G. Calificaciones y reseñas
                    const SizedBox(height: 14),
                    _tarjetaBase(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Calificaciones y reseñas',
                                  style: TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w700,
                                    color: ColoresApp.azulTitulo,
                                  ),
                                ),
                              ),
                              if (_promedio != null && _totalCalificaciones > 0)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.star_rounded,
                                      color: Color(0xFFF59E0B),
                                      size: 20,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${_promedio!.toStringAsFixed(1)} ($_totalCalificaciones)',
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        color: ColoresApp.azulTitulo,
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (_error != null) ...[
                            Text(
                              _error!,
                              style: const TextStyle(
                                fontSize: 13,
                                color: ColoresApp.coral,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: () => _cargar(),
                                icon: const Icon(Icons.refresh_rounded),
                                label: const Text('Reintentar'),
                              ),
                            ),
                          ],
                          if (!_cargando && _error == null && _resenas.isEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 20,
                              ),
                              decoration: BoxDecoration(
                                color: ColoresApp.grisClaro,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Column(
                                children: [
                                  Icon(
                                    Icons.star_outline_rounded,
                                    size: 32,
                                    color: ColoresApp.verdeAzulado,
                                  ),
                                  SizedBox(height: 8),
                                  Text(
                                    'Este usuario todavía no tiene calificaciones.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: ColoresApp.grisDescripcion,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ..._resenas.map(_tarjetaResena),
                          if (_cargando || _cargandoMas)
                            const Padding(
                              padding: EdgeInsets.all(20),
                              child: Center(child: CircularProgressIndicator()),
                            ),
                          if (!_cargando &&
                              !_cargandoMas &&
                              _cursor != null &&
                              _error == null)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: OutlinedButton.icon(
                                key: const Key('boton_ver_mas_resenas'),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(double.infinity, 46),
                                  foregroundColor: ColoresApp.turquesaOscuro,
                                  side: const BorderSide(
                                    color: ColoresApp.verdeAzulado,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: () => _cargar(mas: true),
                                icon: const Icon(Icons.expand_more_rounded),
                                label: const Text('Ver más reseñas'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _IndicadorEstadistica extends StatelessWidget {
  const _IndicadorEstadistica({
    required this.icono,
    required this.colorIcono,
    required this.valor,
    required this.etiqueta,
  });

  final IconData icono;
  final Color colorIcono;
  final String valor;
  final String etiqueta;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icono, size: 19, color: colorIcono),
              const SizedBox(width: 4),
              Text(
                valor,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: ColoresApp.azulTitulo,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            etiqueta,
            maxLines: 1,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: ColoresApp.grisDescripcion,
            ),
          ),
        ),
      ],
    );
  }
}

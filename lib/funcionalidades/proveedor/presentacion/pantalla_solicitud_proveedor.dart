import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../nucleo/componentes/componentes_helpi.dart';
import '../../../nucleo/tema/colores_app.dart';
import '../datos/repositorio_proveedor.dart';

/// Pantalla para pedir ser proveedor: datos de trabajo + fotos de la cédula.
/// Si ya hay una solicitud, muestra su estado (en revisión, aprobada o rechazada).
class PantallaSolicitudProveedor extends StatefulWidget {
  const PantallaSolicitudProveedor({super.key});

  @override
  State<PantallaSolicitudProveedor> createState() =>
      _EstadoPantallaSolicitudProveedor();
}

class _EstadoPantallaSolicitudProveedor
    extends State<PantallaSolicitudProveedor> {
  static const _bytesMaximos = 450 * 1024;

  final _repositorio = RepositorioProveedor();
  final _formulario = GlobalKey<FormState>();

  final _cedula = TextEditingController();
  final _experiencia = TextEditingController();
  final _descripcion = TextEditingController();
  final _disponibilidad = TextEditingController();
  final Set<String> _categorias = {};
  final Map<String, Uint8List> _fotos = {};

  Map<String, dynamic>? _estado;
  Object? _errorCarga;
  bool _cargando = true;
  bool _enviando = false;
  bool _autorizo = false;
  String _progreso = '';

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _cedula.dispose();
    _experiencia.dispose();
    _descripcion.dispose();
    _disponibilidad.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _errorCarga = null;
    });

    try {
      final estado = await _repositorio.miSolicitud();
      if (!mounted) return;
      setState(() => _estado = estado);
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorCarga = error);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  String get _estadoProveedor =>
      (_estado?['estadoProveedor'] ?? '').toString();

  Future<void> _elegirFoto(String tipo) async {
    ImageSource origen = ImageSource.gallery;

    // En el celular se puede tomar la foto con la cámara.
    if (!kIsWeb) {
      final elegido = await showModalBottomSheet<ImageSource>(
        context: context,
        showDragHandle: true,
        builder: (hoja) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Tomar foto'),
                onTap: () => Navigator.pop(hoja, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Elegir de la galería'),
                onTap: () => Navigator.pop(hoja, ImageSource.gallery),
              ),
            ],
          ),
        ),
      );
      if (elegido == null) return;
      origen = elegido;
    }

    try {
      final archivo = await ImagePicker().pickImage(
        source: origen,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 70,
        requestFullMetadata: false,
      );
      if (archivo == null) return;

      final bytes = await archivo.readAsBytes();

      if (bytes.length > _bytesMaximos) {
        if (mounted) {
          aviso(
            context,
            'La foto pesa ${(bytes.length / 1024).round()} KB. '
            'Usa una imagen de menos de 450 KB.',
          );
        }
        return;
      }

      // Comprueba que se pueda abrir como imagen.
      final imagen = await decodeImageFromList(bytes);
      imagen.dispose();

      if (!mounted) return;
      setState(() => _fotos[tipo] = bytes);
    } catch (_) {
      if (mounted) {
        aviso(context, 'No pudimos abrir la foto. Prueba con una imagen JPG o PNG.');
      }
    }
  }

  Future<void> _enviar() async {
    if (_enviando) return;
    FocusScope.of(context).unfocus();

    if (!_formulario.currentState!.validate()) return;

    if (_categorias.isEmpty) {
      aviso(context, 'Selecciona al menos una categoría.');
      return;
    }
    if (!_fotos.containsKey(RepositorioProveedor.cedulaFrente) ||
        !_fotos.containsKey(RepositorioProveedor.cedulaReverso)) {
      aviso(context, 'Sube la foto del frente y del reverso de tu cédula.');
      return;
    }
    if (!_autorizo) {
      aviso(context, 'Debes autorizar la revisión de tus datos.');
      return;
    }

    setState(() => _enviando = true);

    try {
      for (final entrada in _fotos.entries) {
        if (!mounted) return;
        setState(() => _progreso = 'Subiendo ${_nombreFoto(entrada.key)}…');
        await _repositorio.subirDocumento(entrada.key, entrada.value);
      }

      if (!mounted) return;
      setState(() => _progreso = 'Enviando solicitud…');

      await _repositorio.enviarSolicitud(
        cedula: _cedula.text.trim(),
        categorias: _categorias.toList(),
        experienciaAnios: int.parse(_experiencia.text.trim()),
        descripcion: _descripcion.text.trim(),
        disponibilidad: _disponibilidad.text.trim(),
      );

      if (!mounted) return;

      await showDialog<void>(
        context: context,
        builder: (dialogo) => AlertDialog(
          icon: const Icon(
            Icons.hourglass_top_rounded,
            color: ColoresApp.verdeAzulado,
            size: 40,
          ),
          title: const Text('Solicitud enviada'),
          content: const Text(
            'Un administrador revisará tus datos y las fotos de tu cédula. '
            'Te avisaremos cuando tengamos una respuesta.',
            textAlign: TextAlign.center,
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogo),
              child: const Text('Entendido'),
            ),
          ],
        ),
      );

      if (!mounted) return;
      _fotos.clear();
      await _cargar();
    } catch (error) {
      if (!mounted) return;
      final mensaje = error.toString().replaceFirst('Exception: ', '').trim();
      aviso(
        context,
        mensaje.isEmpty ? 'No pudimos enviar tu solicitud.' : mensaje,
      );
    } finally {
      if (mounted) {
        setState(() {
          _enviando = false;
          _progreso = '';
        });
      }
    }
  }

  static String _nombreFoto(String tipo) {
    switch (tipo) {
      case RepositorioProveedor.cedulaFrente:
        return 'frente de la cédula';
      case RepositorioProveedor.cedulaReverso:
        return 'reverso de la cédula';
      default:
        return 'selfie con la cédula';
    }
  }

  // ---------------------------------------------------------------------------
  // Vistas
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    Widget contenido;

    if (_cargando) {
      contenido = const Center(child: CircularProgressIndicator());
    } else if (_errorCarga != null) {
      final detalle = _errorCarga
          .toString()
          .replaceFirst('Exception: ', '')
          .trim();
      contenido = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                detalle.isNotEmpty
                    ? detalle
                    : 'No pudimos consultar tu solicitud.\n'
                          'Revisa tu conexión con el servidor.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              FilledButton(onPressed: _cargar, child: const Text('Reintentar')),
            ],
          ),
        ),
      );
    } else if (_estadoProveedor == 'aprobado') {
      contenido = _vistaEstado(
        icono: Icons.verified,
        color: Colors.green.shade700,
        titulo: 'Ya eres proveedor verificado',
        texto:
            'En Mi perfil puedes cambiar tu rol a Prestador para '
            'ver y aceptar solicitudes.',
      );
    } else if (_estadoProveedor == 'pendiente') {
      contenido = _vistaEstado(
        icono: Icons.hourglass_top_rounded,
        color: ColoresApp.verdeAzulado,
        titulo: 'Tu solicitud está en revisión',
        texto:
            'Un administrador está revisando tus datos y las fotos de tu '
            'cédula. Te llegará un aviso con la respuesta.',
        solicitud: _estado?['solicitud'] is Map
            ? Map<String, dynamic>.from(_estado!['solicitud'] as Map)
            : null,
      );
    } else {
      contenido = _formularioSolicitud();
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Ser proveedor')),
      body: FondoHelpi(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: contenido,
            ),
          ),
        ),
      ),
    );
  }

  Widget _vistaEstado({
    required IconData icono,
    required Color color,
    required String titulo,
    required String texto,
    Map<String, dynamic>? solicitud,
  }) {
    final categorias = solicitud?['categorias'];

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        TarjetaHelpi(
          child: Column(
            children: [
              Icon(icono, color: color, size: 56),
              const SizedBox(height: 12),
              Text(
                titulo,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: ColoresApp.azulMarino,
                ),
              ),
              const SizedBox(height: 8),
              Text(texto, textAlign: TextAlign.center),
              if (solicitud != null) ...[
                const SizedBox(height: 16),
                const Divider(),
                const SizedBox(height: 8),
                if (categorias is List)
                  Text('Categorías: ${categorias.join(', ')}'),
                Text('Experiencia: ${solicitud['experienciaAnios'] ?? 0} año(s)'),
                Text('Disponibilidad: ${solicitud['disponibilidad'] ?? ''}'),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Volver'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _formularioSolicitud() {
    final rechazado =
        _estadoProveedor == 'rechazado' || _estadoProveedor == 'revocado';
    final motivo = (_estado?['motivoRechazo'] ?? '').toString();

    // SingleChildScrollView (no ListView) para que el Form valide todos los
    // campos aunque no estén visibles en pantalla.
    return Form(
      key: _formulario,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          Text(
            'Ofrece tus servicios',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          const Text(
            'Para cuidar a la comunidad, verificamos la identidad de cada '
            'proveedor. Un administrador revisará estos datos antes de '
            'activar tu cuenta de prestador.',
          ),
          if (rechazado) ...[
            const SizedBox(height: 16),
            TarjetaHelpi(
              color: const Color(0xFFFFF1EC),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline, color: ColoresApp.coral),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _estadoProveedor == 'revocado'
                          ? 'Se quitó tu verificación de proveedor.'
                                '${motivo.isNotEmpty ? ' Motivo: $motivo' : ''}\n'
                                'Puedes enviar una nueva solicitud.'
                          : 'Tu solicitud anterior fue rechazada.'
                                '${motivo.isNotEmpty ? ' Motivo: $motivo' : ''}\n'
                                'Corrige los datos y vuelve a enviarla.',
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 24),
          TextFormField(
            controller: _cedula,
            keyboardType: TextInputType.number,
            maxLength: 10,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Número de cédula',
              prefixIcon: Icon(Icons.badge_outlined),
            ),
            validator: (valor) => RepositorioProveedor.cedulaValida(
              (valor ?? '').trim(),
            )
                ? null
                : 'Ingresa una cédula ecuatoriana válida de 10 dígitos.',
          ),
          const SizedBox(height: 12),
          const Text(
            '¿En qué te especializas?',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: ColoresApp.verdeAzulado,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final categoria in RepositorioProveedor.categorias)
                FilterChip(
                  label: Text(categoria),
                  selected: _categorias.contains(categoria),
                  selectedColor: ColoresApp.verdeMenta,
                  onSelected: (elegida) => setState(() {
                    if (elegida) {
                      _categorias.add(categoria);
                    } else {
                      _categorias.remove(categoria);
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: 20),
          TextFormField(
            controller: _experiencia,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Años de experiencia',
              prefixIcon: Icon(Icons.workspace_premium_outlined),
            ),
            validator: (valor) {
              final anios = int.tryParse((valor ?? '').trim());
              if (anios == null || anios < 0 || anios > 60) {
                return 'Escribe un número entre 0 y 60.';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _descripcion,
            minLines: 3,
            maxLines: 6,
            maxLength: 600,
            decoration: const InputDecoration(
              labelText: 'Describe los servicios que ofreces',
              hintText: 'Ej. Reparo tuberías, instalo grifería y arreglo puertas.',
              prefixIcon: Icon(Icons.handyman_outlined),
            ),
            validator: (valor) => (valor ?? '').trim().length < 20
                ? 'Escribe al menos 20 caracteres.'
                : null,
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _disponibilidad,
            maxLength: 150,
            decoration: const InputDecoration(
              labelText: 'Disponibilidad',
              hintText: 'Ej. Lunes a viernes de 14:00 a 18:00',
              prefixIcon: Icon(Icons.schedule_outlined),
            ),
            validator: (valor) => (valor ?? '').trim().length < 3
                ? 'Indica cuándo puedes trabajar.'
                : null,
          ),
          const SizedBox(height: 16),
          const Text(
            'Fotos de tu cédula',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: ColoresApp.verdeAzulado,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Que se lean bien todos los datos, sin reflejos ni partes cortadas.',
            style: TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 12),
          _selectorFoto(
            RepositorioProveedor.cedulaFrente,
            'Frente de la cédula',
            Icons.credit_card,
            obligatoria: true,
          ),
          const SizedBox(height: 10),
          _selectorFoto(
            RepositorioProveedor.cedulaReverso,
            'Reverso de la cédula',
            Icons.credit_card_outlined,
            obligatoria: true,
          ),
          const SizedBox(height: 10),
          _selectorFoto(
            RepositorioProveedor.selfie,
            'Selfie sosteniendo tu cédula',
            Icons.face_retouching_natural_outlined,
            obligatoria: false,
          ),
          const SizedBox(height: 16),
          CheckboxListTile(
            value: _autorizo,
            onChanged: (valor) => setState(() => _autorizo = valor == true),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Autorizo a Helpi a revisar mis datos y las fotos de mi cédula '
              'solo para verificar mi identidad como proveedor.',
              style: TextStyle(fontSize: 13),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _enviando ? null : _enviar,
            icon: _enviando
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.send),
            label: Text(_enviando ? _progreso : 'Enviar solicitud'),
          ),
          const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _selectorFoto(
    String tipo,
    String titulo,
    IconData icono, {
    required bool obligatoria,
  }) {
    final foto = _fotos[tipo];

    return TarjetaHelpi(
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: 84,
              height: 56,
              color: ColoresApp.verdeMenta,
              child: foto != null
                  ? Image.memory(foto, fit: BoxFit.cover)
                  : Icon(icono, color: ColoresApp.verdeAzulado),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  foto != null
                      ? 'Lista (${(foto.length / 1024).round()} KB)'
                      : obligatoria
                      ? 'Obligatoria'
                      : 'Opcional, ayuda a verificarte más rápido',
                  style: TextStyle(
                    fontSize: 12,
                    color: foto != null
                        ? Colors.green.shade700
                        : ColoresApp.grisOscuro,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: _enviando ? null : () => _elegirFoto(tipo),
            child: Text(foto != null ? 'Cambiar' : 'Subir'),
          ),
        ],
      ),
    );
  }
}

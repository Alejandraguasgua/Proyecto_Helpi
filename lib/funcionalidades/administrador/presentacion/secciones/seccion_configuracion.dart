import 'package:flutter/material.dart';

import '../../../../nucleo/componentes/componentes_helpi.dart';
import '../../datos/repositorio_admin.dart';
import '../componentes/dialogos_admin.dart';
import '../componentes/estilos_admin.dart';

/// Sección Configuración:
/// A. Comisión de la plataforma (0 % a 50 %)
/// B. Categorías de servicios (agregar, eliminar, sin duplicados, mínimo 1)
class SeccionConfiguracion extends StatefulWidget {
  const SeccionConfiguracion({super.key, required this.repo});

  final RepositorioAdmin repo;

  @override
  State<SeccionConfiguracion> createState() => EstadoSeccionConfiguracion();
}

class EstadoSeccionConfiguracion extends State<SeccionConfiguracion> {
  final _nuevaCategoria = TextEditingController();
  final _comision = TextEditingController();

  List<String> _categorias = [];
  bool _cargando = true;
  bool _guardando = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    recargar();
  }

  @override
  void dispose() {
    _nuevaCategoria.dispose();
    _comision.dispose();
    super.dispose();
  }

  Future<void> recargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });

    try {
      final datos = await widget.repo.configuracion();
      if (!mounted) return;
      setState(() {
        _categorias =
            (datos['categorias'] is List ? datos['categorias'] as List : [])
                .map((e) => '$e')
                .toList();
        _comision.text = '${datos['comisionPorcentaje'] ?? 13}';
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _agregar() {
    final nombre = _nuevaCategoria.text.trim();
    if (nombre.length < 2) return;

    if (_categorias.any((c) => c.toLowerCase() == nombre.toLowerCase())) {
      aviso(context, 'Esa categoría ya existe.');
      return;
    }

    setState(() {
      _categorias = [..._categorias, nombre];
      _nuevaCategoria.clear();
    });
  }

  Future<void> _guardar() async {
    final porcentaje = num.tryParse(_comision.text.trim().replaceAll(',', '.'));

    if (porcentaje == null || porcentaje < 0 || porcentaje > 50) {
      aviso(context, 'La comisión debe ser un número entre 0 y 50.');
      return;
    }
    if (_categorias.isEmpty) {
      aviso(context, 'Debe haber al menos una categoría.');
      return;
    }

    final ok = await confirmarAccionAdmin(
      context,
      titulo: 'Guardar configuración',
      mensaje:
          'La comisión de $porcentaje% se aplicará a las solicitudes que se '
          'acepten desde ahora (las ya aceptadas mantienen lo retenido). '
          'Las categorías nuevas aparecerán en la app al volver a abrirla.',
      accion: 'Guardar',
    );
    if (!ok || !mounted) return;

    setState(() => _guardando = true);

    try {
      await widget.repo.guardarConfiguracion(
        categorias: _categorias,
        comisionPorcentaje: porcentaje,
      );
      if (mounted) aviso(context, 'Configuración guardada.');
    } catch (error) {
      if (mounted) aviso(context, mensajeErrorAdmin(error));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Widget _tarjetaComision() {
    return TarjetaAdmin(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const TituloBloqueAdmin(
            titulo: 'Comisión de la plataforma',
            subtitulo:
                'Porcentaje retenido al prestador al aceptar y cobrado al completarse.',
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: 190,
            child: TextField(
              key: const Key('admin_campo_comision'),
              controller: _comision,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Comisión',
                suffixText: '%',
                helperText: 'Rango permitido: 0 % a 50 %',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tarjetaCategorias() {
    return TarjetaAdmin(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const TituloBloqueAdmin(
            titulo: 'Categorías de servicios',
            subtitulo:
                'Disponibles al publicar solicitudes, filtrar y postular como proveedor.',
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final categoria in _categorias)
                InputChip(
                  label: Text(categoria),
                  backgroundColor: EstilosAdmin.fondoGeneral,
                  onDeleted: _categorias.length <= 1
                      ? null
                      : () => setState(
                          () => _categorias = _categorias
                              .where((c) => c != categoria)
                              .toList(),
                        ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.start,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 280),
                child: TextField(
                  controller: _nuevaCategoria,
                  maxLength: 40,
                  decoration: const InputDecoration(
                    labelText: 'Nueva categoría',
                    hintText: 'Ej. Jardinería',
                    isDense: true,
                  ),
                  onSubmitted: (_) => _agregar(),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _agregar,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Agregar'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());

    if (_error != null) {
      return MensajeConReintentoAdmin(
        mensaje: mensajeErrorAdmin(_error!),
        alReintentar: recargar,
      );
    }

    return LayoutBuilder(
      builder: (context, restricciones) {
        final ancho = restricciones.maxWidth;
        final dosColumnas = ancho >= 920;

        return SingleChildScrollView(
          padding: EstilosAdmin.paddingPagina(ancho),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (dosColumnas)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 2, child: _tarjetaComision()),
                    const SizedBox(width: 18),
                    Expanded(flex: 3, child: _tarjetaCategorias()),
                  ],
                )
              else ...[
                _tarjetaComision(),
                const SizedBox(height: 16),
                _tarjetaCategorias(),
              ],
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  key: const Key('admin_boton_guardar_config'),
                  onPressed: _guardando ? null : _guardar,
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: const Text('Guardar cambios'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

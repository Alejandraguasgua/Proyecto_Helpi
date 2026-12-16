import 'package:flutter/material.dart';

import '../../../../nucleo/tema/colores_app.dart';
import '../../modelos/borrador_solicitud.dart';

enum AccionRecuperarBorrador { continuar, descartar }

/// Formatea la fecha de última modificación del borrador de forma legible.
String formatearFechaBorrador(DateTime fecha, {DateTime? ahora}) {
  final ref = (ahora ?? DateTime.now()).toLocal();
  final local = fecha.toLocal();
  String dos(int n) => n.toString().padLeft(2, '0');
  final hora = '${dos(local.hour)}:${dos(local.minute)}';

  final mismoDia =
      local.year == ref.year &&
      local.month == ref.month &&
      local.day == ref.day;
  if (mismoDia) {
    return 'Guardado hoy a las $hora';
  }

  final ayer = ref.subtract(const Duration(days: 1));
  final esAyer =
      local.year == ayer.year &&
      local.month == ayer.month &&
      local.day == ayer.day;
  if (esAyer) {
    return 'Guardado ayer a las $hora';
  }

  return 'Guardado el ${dos(local.day)}/${dos(local.month)}/${local.year} a las $hora';
}

/// Panel inferior moderno para ofrecer la recuperación de un borrador local.
///
/// Devuelve `null` si el usuario cierra el panel sin elegir (conservando el borrador).
Future<AccionRecuperarBorrador?> mostrarPanelRecuperarBorrador({
  required BuildContext context,
  required BorradorSolicitud borrador,
  DateTime? ahora,
}) {
  final tituloResumen = borrador.titulo.trim().isNotEmpty
      ? borrador.titulo.trim()
      : 'Solicitud sin título todavía';
  final categoriaResumen = borrador.categoria.trim();
  final fechaResumen = formatearFechaBorrador(
    borrador.ultimaModificacion,
    ahora: ahora,
  );

  return showModalBottomSheet<AccionRecuperarBorrador>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (contexto) {
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            20 + MediaQuery.of(contexto).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: ColoresApp.bordeSuave,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: ColoresApp.verdeMenta,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.description_outlined,
                      color: ColoresApp.turquesaOscuro,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Tienes una solicitud sin terminar',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: ColoresApp.azulMarino,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Encontramos un borrador guardado anteriormente. ¿Deseas continuar con tu solicitud?',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: ColoresApp.grisOscuro,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(contexto).pop(null),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: ColoresApp.grisClaro,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: ColoresApp.bordeSuave),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tituloResumen,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: ColoresApp.azulMarino,
                      ),
                    ),
                    if (categoriaResumen.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: ColoresApp.verdeMenta,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          categoriaResumen,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: ColoresApp.azulMarino,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          Icons.schedule_outlined,
                          size: 15,
                          color: ColoresApp.grisOscuro,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            fechaResumen,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: ColoresApp.grisOscuro,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                key: const Key('boton_continuar_borrador'),
                style: FilledButton.styleFrom(
                  backgroundColor: ColoresApp.verdeAzulado,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () =>
                    Navigator.of(contexto).pop(AccionRecuperarBorrador.continuar),
                child: const Text(
                  'Continuar solicitud',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                key: const Key('boton_descartar_borrador_panel'),
                style: TextButton.styleFrom(
                  foregroundColor: ColoresApp.grisOscuro,
                  minimumSize: const Size.fromHeight(44),
                ),
                onPressed: () =>
                    Navigator.of(contexto).pop(AccionRecuperarBorrador.descartar),
                child: const Text('Descartar borrador'),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Confirmación explícita antes de eliminar un borrador guardado.
Future<bool> mostrarDialogoConfirmarDescarteBorrador(
  BuildContext context,
) async {
  final resultado = await showDialog<bool>(
    context: context,
    builder: (dialogo) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text(
        '¿Descartar borrador?',
        style: TextStyle(
          color: ColoresApp.azulMarino,
          fontWeight: FontWeight.w700,
        ),
      ),
      content: const Text(
        'Se eliminará la información guardada de esta solicitud.',
      ),
      actions: [
        TextButton(
          key: const Key('boton_cancelar_descarte_borrador'),
          onPressed: () => Navigator.of(dialogo).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('boton_confirmar_descarte_borrador'),
          style: FilledButton.styleFrom(
            backgroundColor: ColoresApp.coral,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.of(dialogo).pop(true),
          child: const Text('Descartar'),
        ),
      ],
    ),
  );
  return resultado == true;
}

/// Manejo controlado cuando los datos locales del borrador están dañados.
Future<bool> mostrarDialogoBorradorDanado(BuildContext context) async {
  final resultado = await showDialog<bool>(
    context: context,
    builder: (dialogo) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text(
        'No se pudo leer el borrador guardado',
        style: TextStyle(
          color: ColoresApp.azulMarino,
          fontWeight: FontWeight.w700,
        ),
      ),
      content: const Text(
        'El borrador almacenado en este dispositivo está dañado o es incompatible. '
        '¿Deseas eliminarlo para empezar una solicitud limpia?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogo).pop(false),
          child: const Text('Ahora no'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: ColoresApp.verdeAzulado,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.of(dialogo).pop(true),
          child: const Text('Eliminar borrador dañado'),
        ),
      ],
    ),
  );
  return resultado == true;
}

/// Confirmación al duplicar una solicitud cuando ya existe un borrador de creación.
Future<bool> mostrarDialogoConflictoDuplicacionBorrador(
  BuildContext context,
  BorradorSolicitud borrador,
) async {
  final titulo = borrador.titulo.trim().isNotEmpty
      ? ' "${borrador.titulo.trim()}"'
      : '';
  final resultado = await showDialog<bool>(
    context: context,
    builder: (dialogo) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text(
        'Ya tienes un borrador guardado',
        style: TextStyle(
          color: ColoresApp.azulMarino,
          fontWeight: FontWeight.w700,
        ),
      ),
      content: Text(
        'Tienes una solicitud pendiente en borrador$titulo. '
        'Si continúas duplicando esta solicitud, tu borrador anterior se conservará intacto de forma independiente.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogo).pop(false),
          child: const Text('Volver'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: ColoresApp.verdeAzulado,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.of(dialogo).pop(true),
          child: const Text('Continuar duplicación'),
        ),
      ],
    ),
  );
  return resultado == true;
}

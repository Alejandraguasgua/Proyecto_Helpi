import 'package:flutter/material.dart';

import '../../../../nucleo/componentes/componentes_helpi.dart';
import '../../datos/repositorio_admin.dart';
import 'estilos_admin.dart';

Future<bool> confirmarAccionAdmin(
  BuildContext context, {
  required String titulo,
  required String mensaje,
  String accion = 'Confirmar',
  bool peligrosa = false,
}) async {
  final respuesta = await showDialog<bool>(
    context: context,
    builder: (dialogo) => AlertDialog(
      title: Text(titulo),
      content: SingleChildScrollView(child: Text(mensaje)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogo, false),
          child: const Text('Volver'),
        ),
        FilledButton(
          style: peligrosa
              ? FilledButton.styleFrom(backgroundColor: EstilosAdmin.rojo)
              : null,
          onPressed: () => Navigator.pop(dialogo, true),
          child: Text(accion),
        ),
      ],
    ),
  );

  return respuesta == true;
}

/// Pide un texto (motivo, nota o mensaje). Devuelve null si se cancela.
Future<String?> pedirTextoAdmin(
  BuildContext context, {
  required String titulo,
  required String etiqueta,
  String? descripcion,
  String accion = 'Aceptar',
  bool obligatorio = false,
  int minimo = 0,
  bool peligrosa = false,
}) {
  final controlador = TextEditingController();

  return showDialog<String>(
    context: context,
    builder: (dialogo) => StatefulBuilder(
      builder: (dialogo, actualizar) {
        final largo = controlador.text.trim().length;
        final valido = obligatorio ? largo >= minimo : (largo == 0 || largo >= 3);

        return AlertDialog(
          title: Text(titulo),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (descripcion != null) ...[
                    Text(descripcion),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: controlador,
                    autofocus: true,
                    maxLength: obligatorio ? 500 : 300,
                    minLines: 2,
                    maxLines: 5,
                    decoration: InputDecoration(
                      labelText: etiqueta,
                      helperText: obligatorio
                          ? 'Mínimo $minimo caracteres.'
                          : 'Opcional (mínimo 3 caracteres si lo escribes).',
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
              style: peligrosa
                  ? FilledButton.styleFrom(backgroundColor: EstilosAdmin.rojo)
                  : null,
              onPressed: valido
                  ? () => Navigator.pop(dialogo, controlador.text.trim())
                  : null,
              child: Text(accion),
            ),
          ],
        );
      },
    ),
  );
}

class _PlantillaAlerta {
  const _PlantillaAlerta(this.titulo, this.mensaje, this.icono);

  final String titulo;
  final String mensaje;
  final IconData icono;
}

const _plantillasAlerta = [
  _PlantillaAlerta(
    'Lenguaje inapropiado',
    'Recibimos reportes de mensajes ofensivos o irrespetuosos de tu parte. '
        'Mantén un trato respetuoso con todos los usuarios; si se repite, '
        'tu cuenta podría ser suspendida.',
    Icons.record_voice_over_outlined,
  ),
  _PlantillaAlerta(
    'Servicio no cumplido',
    'Se reportó que no cumpliste con un servicio que habías aceptado. '
        'Recuerda cumplir lo acordado o cancelar con anticipación.',
    Icons.event_busy_outlined,
  ),
  _PlantillaAlerta(
    'Impuntualidad',
    'Recibimos quejas por llegar tarde a los servicios. Avisa a la otra '
        'persona si vas a retrasarte y respeta los horarios acordados.',
    Icons.schedule_outlined,
  ),
  _PlantillaAlerta(
    'Cancelaciones frecuentes',
    'Has cancelado varios servicios en poco tiempo. Las cancelaciones '
        'constantes afectan a la comunidad; acepta solo lo que puedas cumplir.',
    Icons.cancel_outlined,
  ),
  _PlantillaAlerta(
    'Cobro distinto al acordado',
    'Se reportó que cobraste un precio diferente al acordado en Helpi. '
        'Respeta el monto pactado en la solicitud.',
    Icons.payments_outlined,
  ),
  _PlantillaAlerta(
    'Publicación inapropiada',
    'Una de tus solicitudes o publicaciones no cumple las normas de Helpi. '
        'Revisa los Términos y Condiciones antes de publicar de nuevo.',
    Icons.report_outlined,
  ),
  _PlantillaAlerta(
    'Información falsa en el perfil',
    'Detectamos datos que no parecen reales en tu perfil. Actualiza tu '
        'información con datos verdaderos para seguir usando Helpi.',
    Icons.badge_outlined,
  ),
  _PlantillaAlerta(
    'Completa tu perfil',
    'Tu perfil está incompleto. Agrega tu foto, teléfono y una breve '
        'presentación para generar más confianza en la comunidad.',
    Icons.person_outline,
  ),
  _PlantillaAlerta(
    'Último aviso',
    'Este es el último aviso. Si vuelves a incumplir las normas de Helpi, '
        'tu cuenta será suspendida.',
    Icons.warning_amber_rounded,
  ),
];

class ResultadoAlertaAdmin {
  const ResultadoAlertaAdmin(this.titulo, this.mensaje);

  final String titulo;
  final String mensaje;
}

Future<ResultadoAlertaAdmin?> pedirAlertaAdmin(
  BuildContext context,
  String nombre,
) {
  final controlador = TextEditingController();
  int? seleccion;

  return showDialog<ResultadoAlertaAdmin>(
    context: context,
    builder: (dialogo) => StatefulBuilder(
      builder: (dialogo, actualizar) {
        void elegir(int indice) {
          actualizar(() {
            seleccion = indice;
            controlador.text =
                indice >= 0 ? _plantillasAlerta[indice].mensaje : '';
          });
        }

        final personalizada = seleccion == -1;
        final titulo = seleccion == null
            ? ''
            : personalizada
            ? 'Aviso del equipo de Helpi'
            : _plantillasAlerta[seleccion!].titulo;
        final valido = seleccion != null && controlador.text.trim().length >= 5;

        Widget opcion(int indice, String texto, IconData icono) {
          final elegida = seleccion == indice;

          return ListTile(
            dense: true,
            selected: elegida,
            selectedColor: EstilosAdmin.turquesa,
            selectedTileColor: EstilosAdmin.turquesaPastel,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            leading: Icon(icono),
            title: Text(
              texto,
              style: TextStyle(
                fontWeight: elegida ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            trailing: elegida ? const Icon(Icons.check_circle) : null,
            onTap: () => elegir(indice),
          );
        }

        return AlertDialog(
          title: Text('Enviar alerta a $nombre'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Elige la alerta. Al usuario le aparecerá en una ventana '
                    'al abrir la app y quedará en sus Notificaciones.',
                    style: TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  for (var i = 0; i < _plantillasAlerta.length; i++)
                    opcion(
                      i,
                      _plantillasAlerta[i].titulo,
                      _plantillasAlerta[i].icono,
                    ),
                  opcion(
                    -1,
                    'Escribir alerta personalizada',
                    Icons.edit_outlined,
                  ),
                  if (seleccion != null) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: controlador,
                      autofocus: personalizada,
                      maxLength: 500,
                      minLines: 3,
                      maxLines: 6,
                      decoration: InputDecoration(
                        labelText: personalizada
                            ? 'Escribe la alerta'
                            : 'Mensaje (puedes ajustarlo)',
                        helperText: 'Título: $titulo',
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
            FilledButton.icon(
              onPressed: valido
                  ? () => Navigator.pop(
                      dialogo,
                      ResultadoAlertaAdmin(titulo, controlador.text.trim()),
                    )
                  : null,
              icon: const Icon(Icons.send, size: 18),
              label: const Text('Enviar alerta'),
            ),
          ],
        );
      },
    ),
  );
}

class _OpcionSuspension {
  const _OpcionSuspension(this.etiqueta, this.dias);

  final String etiqueta;
  final int? dias;
}

class ResultadoSuspensionAdmin {
  const ResultadoSuspensionAdmin(this.dias, this.motivo);

  final int? dias;
  final String motivo;
}

const _opcionesSuspension = [
  _OpcionSuspension('1 día', 1),
  _OpcionSuspension('3 días', 3),
  _OpcionSuspension('7 días', 7),
  _OpcionSuspension('15 días', 15),
  _OpcionSuspension('30 días', 30),
  _OpcionSuspension('Indefinida', null),
];

Future<ResultadoSuspensionAdmin?> pedirSuspensionAdmin(
  BuildContext context,
  String nombre,
) {
  final controlador = TextEditingController();
  var seleccion = 2;

  return showDialog<ResultadoSuspensionAdmin>(
    context: context,
    builder: (dialogo) => StatefulBuilder(
      builder: (dialogo, actualizar) {
        final opcion = _opcionesSuspension[seleccion];
        final largoMotivo = controlador.text.trim().length;
        final motivoValido = largoMotivo == 0 || largoMotivo >= 3;

        return AlertDialog(
          title: Text('Suspender a $nombre'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '¿Por cuánto tiempo?',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < _opcionesSuspension.length; i++)
                        ChoiceChip(
                          label: Text(_opcionesSuspension[i].etiqueta),
                          selected: seleccion == i,
                          selectedColor: EstilosAdmin.turquesaPastel,
                          onSelected: (_) => actualizar(() => seleccion = i),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    opcion.dias == null
                        ? 'No podrá usar la app hasta que un administrador la reactive.'
                        : 'Podrá volver a usar la app el '
                              '${formatoFechaAdmin(DateTime.now().add(Duration(days: opcion.dias!)))}.',
                    style: const TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controlador,
                    maxLength: 300,
                    minLines: 1,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Motivo (opcional)',
                      helperText: 'El usuario lo verá al intentar entrar.',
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
              style: FilledButton.styleFrom(backgroundColor: EstilosAdmin.rojo),
              onPressed: motivoValido
                  ? () => Navigator.pop(
                      dialogo,
                      ResultadoSuspensionAdmin(
                        opcion.dias,
                        controlador.text.trim(),
                      ),
                    )
                  : null,
              child: const Text('Suspender'),
            ),
          ],
        );
      },
    ),
  );
}

/// Acciones administrativas reutilizables sobre un usuario.
class AccionesUsuarioAdmin {
  const AccionesUsuarioAdmin(this.repo);

  final RepositorioAdmin repo;

  Future<bool> suspender(
    BuildContext context,
    String uid,
    String nombre,
  ) async {
    final resultado = await pedirSuspensionAdmin(context, nombre);
    if (resultado == null || !context.mounted) return false;

    return _ejecutar(
      context,
      () => repo.suspenderUsuario(
        uid,
        dias: resultado.dias,
        motivo: resultado.motivo,
      ),
      resultado.dias == null
          ? '$nombre quedó suspendido indefinidamente.'
          : '$nombre quedó suspendido por ${resultado.dias} día(s).',
    );
  }

  Future<bool> reactivar(
    BuildContext context,
    String uid,
    String nombre,
  ) async {
    final ok = await confirmarAccionAdmin(
      context,
      titulo: 'Reactivar usuario',
      mensaje: '¿Quitar la suspensión de $nombre? Podrá volver a usar la app.',
      accion: 'Reactivar',
    );
    if (!ok || !context.mounted) return false;

    return _ejecutar(
      context,
      () => repo.reactivarUsuario(uid),
      '$nombre fue reactivado.',
    );
  }

  Future<bool> advertir(
    BuildContext context,
    String uid,
    String nombre,
  ) async {
    final alerta = await pedirAlertaAdmin(context, nombre);
    if (alerta == null || !context.mounted) return false;

    return _ejecutar(
      context,
      () => repo.enviarAviso(uid, alerta.mensaje, titulo: alerta.titulo),
      'Alerta "${alerta.titulo}" enviada a $nombre.',
    );
  }

  Future<bool> cambiarAdmin(
    BuildContext context,
    String uid,
    String nombre, {
    required bool darPermiso,
  }) async {
    final ok = await confirmarAccionAdmin(
      context,
      titulo: darPermiso
          ? 'Dar permiso de administrador'
          : 'Quitar permiso de administrador',
      mensaje: darPermiso
          ? '$nombre podrá entrar a este panel y suspender usuarios o eliminar solicitudes. '
                'Debe cerrar sesión y volver a entrar para verlo.'
          : '$nombre ya no podrá entrar al panel de administración.',
      accion: darPermiso ? 'Dar permiso' : 'Quitar permiso',
      peligrosa: !darPermiso,
    );
    if (!ok || !context.mounted) return false;

    return _ejecutar(
      context,
      () => repo.cambiarAdministrador(uid, darPermiso),
      darPermiso
          ? '$nombre ahora es administrador.'
          : '$nombre ya no es administrador.',
    );
  }

  Future<bool> eliminarUsuario(
    BuildContext context,
    String uid,
    String nombre,
  ) async {
    final motivo = await pedirTextoAdmin(
      context,
      titulo: 'Eliminar a $nombre definitivamente',
      descripcion:
          'Se borrará su perfil, sus solicitudes publicadas, notificaciones, '
          'reportes, fotos de cédula, permisos de administrador y su cuenta '
          'de inicio de sesión.\n\n'
          'Sus servicios en curso se cancelarán o volverán a publicarse, y se '
          'avisará a las otras personas. Las reseñas que escribió quedarán '
          'como "Usuario eliminado".\n\n'
          'Esta acción NO se puede deshacer.',
      etiqueta: 'Motivo (opcional)',
      accion: 'Eliminar definitivamente',
      peligrosa: true,
    );
    if (motivo == null || !context.mounted) return false;

    return _ejecutar(
      context,
      () => repo.eliminarUsuario(uid, motivo: motivo),
      '$nombre y todos sus datos fueron eliminados.',
    );
  }

  Future<bool> revocarProveedor(
    BuildContext context,
    String uid,
    String nombre,
  ) async {
    final motivo = await pedirTextoAdmin(
      context,
      titulo: 'Quitar verificación a $nombre',
      descripcion:
          'Volverá a ser solo solicitante y no podrá aceptar servicios. '
          'Podrá enviar una nueva solicitud más adelante.',
      etiqueta: 'Motivo',
      accion: 'Quitar verificación',
      obligatorio: true,
      minimo: 5,
      peligrosa: true,
    );
    if (motivo == null || !context.mounted) return false;

    return _ejecutar(
      context,
      () => repo.revocarProveedor(uid, motivo),
      '$nombre ya no es proveedor verificado.',
    );
  }

  Future<bool> _ejecutar(
    BuildContext context,
    Future<void> Function() accion,
    String mensajeExito,
  ) async {
    try {
      await accion();
      if (context.mounted) aviso(context, mensajeExito);
      return true;
    } catch (error) {
      if (context.mounted) aviso(context, mensajeErrorAdmin(error));
      return false;
    }
  }
}

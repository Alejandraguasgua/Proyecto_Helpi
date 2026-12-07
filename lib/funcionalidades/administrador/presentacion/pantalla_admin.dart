import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../nucleo/componentes/componentes_helpi.dart';
import '../../bienvenida/presentacion/pantalla_bienvenida.dart';
import '../../../nucleo/tema/colores_app.dart';
import '../datos/repositorio_admin.dart';

class PantallaAdmin extends StatefulWidget {
  const PantallaAdmin({super.key});

  @override
  State<PantallaAdmin> createState() => _EstadoPantallaAdmin();
}

class _EstadoPantallaAdmin extends State<PantallaAdmin> {
  final _repo = RepositorioAdmin();

  late final Future<bool> _permiso = _repo.esAdministrador();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _permiso,
      builder: (context, instantanea) {
        if (instantanea.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (instantanea.data != true) {
          return Scaffold(
            appBar: AppBar(title: const Text('Administración')),
            body: const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No tienes permiso para ver este panel.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }

        return DefaultTabController(
          length: 9,
          child: Scaffold(
            appBar: AppBar(
              title: const Text('Panel de administración'),
              actions: [
                IconButton(
                  tooltip: 'Cerrar sesión',
                  icon: const Icon(Icons.logout),
                  onPressed: () async {
                    final navegador = Navigator.of(context);
                    await FirebaseAuth.instance.signOut();
                    navegador.pushAndRemoveUntil(
                      MaterialPageRoute<void>(
                        builder: (_) => const PantallaBienvenida(),
                      ),
                      (_) => false,
                    );
                  },
                ),
              ],
              bottom: const TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.center,
                labelColor: ColoresApp.verdeAzulado,
                indicatorColor: ColoresApp.verdeAzulado,
                tabs: [
                  Tab(icon: Icon(Icons.dashboard_outlined), text: 'Resumen'),
                  Tab(icon: Icon(Icons.person_outline), text: 'Solicitantes'),
                  Tab(
                    icon: Icon(Icons.volunteer_activism_outlined),
                    text: 'Proveedores',
                  ),
                  Tab(icon: Icon(Icons.verified_user_outlined), text: 'Verificación'),
                  Tab(icon: Icon(Icons.work_outline), text: 'Solicitudes'),
                  Tab(icon: Icon(Icons.flag_outlined), text: 'Reportes'),
                  Tab(icon: Icon(Icons.support_agent_outlined), text: 'Soporte'),
                  Tab(icon: Icon(Icons.history), text: 'Historial'),
                  Tab(icon: Icon(Icons.settings_outlined), text: 'Configuración'),
                ],
              ),
            ),
            body: FondoHelpi(
              child: SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 900),
                    child: TabBarView(
                      children: [
                        _Resumen(repo: _repo),
                        _ListaUsuarios(repo: _repo, proveedores: false),
                        _ListaUsuarios(repo: _repo, proveedores: true),
                        _ListaVerificacion(repo: _repo),
                        _ListaSolicitudes(repo: _repo),
                        _ListaReportes(repo: _repo),
                        _ListaSoporte(repo: _repo),
                        _Historial(repo: _repo),
                        _Configuracion(repo: _repo),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// -----------------------------------------------------------------------------
// Utilidades
// -----------------------------------------------------------------------------

DateTime? _leerFecha(Object? valor) {
  if (valor == null) return null;
  if (valor is Timestamp) return valor.toDate();
  return DateTime.tryParse(valor.toString());
}

String _formatoFecha(Object? valor) {
  final fecha = _leerFecha(valor)?.toLocal();
  if (fecha == null) return '';

  String dos(int n) => n.toString().padLeft(2, '0');
  return '${dos(fecha.day)}/${dos(fecha.month)}/${fecha.year} '
      '${dos(fecha.hour)}:${dos(fecha.minute)}';
}

String _mensajeError(Object error) {
  final texto = error.toString().replaceFirst('Exception: ', '').trim();
  return texto.isEmpty ? 'No se pudo completar la acción.' : texto;
}

String _nombre(Map<String, dynamic> usuario) {
  final nombre = '${usuario['nombre'] ?? ''}'.trim();
  return nombre.isEmpty ? 'Sin nombre' : nombre;
}

/// Texto del estado de suspensión, o null si la cuenta está activa.
String? _textoSuspension(Map<String, dynamic> usuario) {
  if (!RepositorioAdmin.estaSuspendido(usuario)) return null;

  final hasta = RepositorioAdmin.suspendidoHasta(usuario);
  return hasta == null
      ? 'SUSPENDIDO · indefinido'
      : 'SUSPENDIDO hasta ${_formatoFecha(hasta)}';
}

class _Insignia extends StatelessWidget {
  const _Insignia(this.texto, {this.color = ColoresApp.verdeAzulado});

  final String texto;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        texto,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: 11,
        ),
      ),
    );
  }
}

class _MensajeConReintento extends StatelessWidget {
  const _MensajeConReintento({required this.mensaje, required this.alReintentar});

  final String mensaje;
  final VoidCallback alReintentar;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(mensaje, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: alReintentar,
              child: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<bool> _confirmar(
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
      content: Text(mensaje),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogo, false),
          child: const Text('Volver'),
        ),
        FilledButton(
          style: peligrosa
              ? FilledButton.styleFrom(backgroundColor: ColoresApp.coral)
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
Future<String?> _pedirTexto(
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
          content: SizedBox(
            width: 420,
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
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogo),
              child: const Text('Volver'),
            ),
            FilledButton(
              style: peligrosa
                  ? FilledButton.styleFrom(backgroundColor: ColoresApp.coral)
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

/// Alertas predefinidas que el administrador puede enviar.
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

class _ResultadoAlerta {
  const _ResultadoAlerta(this.titulo, this.mensaje);

  final String titulo;
  final String mensaje;
}

/// Lista desplegable de alertas para elegir; el texto se puede ajustar
/// antes de enviar, o escribir una alerta personalizada.
Future<_ResultadoAlerta?> _pedirAlerta(BuildContext context, String nombre) {
  final controlador = TextEditingController();
  int? seleccion; // índice en _plantillasAlerta; -1 = personalizada

  return showDialog<_ResultadoAlerta>(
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
        final valido =
            seleccion != null && controlador.text.trim().length >= 5;

        Widget opcion(int indice, String texto, IconData icono) {
          final elegida = seleccion == indice;

          return ListTile(
            dense: true,
            selected: elegida,
            selectedColor: ColoresApp.verdeAzulado,
            selectedTileColor: ColoresApp.verdeMenta,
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
          content: SizedBox(
            width: 460,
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
                  opcion(-1, 'Escribir alerta personalizada', Icons.edit_outlined),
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
                      _ResultadoAlerta(titulo, controlador.text.trim()),
                    )
                  : null,
              icon: const Icon(Icons.send),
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

class _ResultadoSuspension {
  const _ResultadoSuspension(this.dias, this.motivo);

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

Future<_ResultadoSuspension?> _pedirSuspension(
  BuildContext context,
  String nombre,
) {
  final controlador = TextEditingController();
  var seleccion = 2; // 7 días por defecto

  return showDialog<_ResultadoSuspension>(
    context: context,
    builder: (dialogo) => StatefulBuilder(
      builder: (dialogo, actualizar) {
        final opcion = _opcionesSuspension[seleccion];
        final largoMotivo = controlador.text.trim().length;
        final motivoValido = largoMotivo == 0 || largoMotivo >= 3;

        return AlertDialog(
          title: Text('Suspender a $nombre'),
          content: SizedBox(
            width: 420,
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
                        selectedColor: ColoresApp.verdeMenta,
                        onSelected: (_) => actualizar(() => seleccion = i),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  opcion.dias == null
                      ? 'No podrá usar la app hasta que un administrador la reactive.'
                      : 'Podrá volver a usar la app el '
                            '${_formatoFecha(DateTime.now().add(Duration(days: opcion.dias!)))}.',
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
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogo),
              child: const Text('Volver'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: ColoresApp.coral),
              onPressed: motivoValido
                  ? () => Navigator.pop(
                      dialogo,
                      _ResultadoSuspension(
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

/// Acciones sobre un usuario. Devuelven true si se hizo el cambio.
class _AccionesUsuario {
  const _AccionesUsuario(this.repo);

  final RepositorioAdmin repo;

  Future<bool> suspender(BuildContext context, String uid, String nombre) async {
    final resultado = await _pedirSuspension(context, nombre);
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

  Future<bool> reactivar(BuildContext context, String uid, String nombre) async {
    final ok = await _confirmar(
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

  Future<bool> advertir(BuildContext context, String uid, String nombre) async {
    final alerta = await _pedirAlerta(context, nombre);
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
    final ok = await _confirmar(
      context,
      titulo: darPermiso ? 'Dar permiso de administrador' : 'Quitar permiso de administrador',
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
    final motivo = await _pedirTexto(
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
    final motivo = await _pedirTexto(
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
      if (context.mounted) aviso(context, _mensajeError(error));
      return false;
    }
  }
}

// -----------------------------------------------------------------------------
// Resumen
// -----------------------------------------------------------------------------

class _Resumen extends StatelessWidget {
  const _Resumen({required this.repo});

  final RepositorioAdmin repo;

  Widget _dato(String titulo, Future<int> futuro, IconData icono) {
    return SizedBox(
      width: 200,
      child: TarjetaHelpi(
        child: FutureBuilder<int>(
          future: futuro,
          builder: (context, instantanea) {
            final texto = instantanea.hasError
                ? '—'
                : instantanea.hasData
                ? '${instantanea.data}'
                : '…';

            return Column(
              children: [
                Icon(icono, color: ColoresApp.verdeAzulado, size: 30),
                const SizedBox(height: 8),
                Text(
                  texto,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: ColoresApp.azulMarino,
                  ),
                ),
                Text(titulo, textAlign: TextAlign.center),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Wrap(
        spacing: 14,
        runSpacing: 14,
        children: [
          _dato('Usuarios', repo.contar('usuarios'), Icons.people_outline),
          _dato(
            'Proveedores verificados',
            repo.contar('usuarios', campo: 'estadoProveedor', valor: 'aprobado'),
            Icons.volunteer_activism_outlined,
          ),
          _dato(
            'Por verificar',
            repo.solicitudesProveedor().then((lista) => lista.length),
            Icons.verified_user_outlined,
          ),
          _dato(
            'Suspendidos',
            repo.contar('usuarios', campo: 'suspendido', valor: true),
            Icons.block,
          ),
          _dato(
            'Administradores',
            repo.contar('usuarios', campo: 'esAdmin', valor: true),
            Icons.admin_panel_settings_outlined,
          ),
          _dato('Solicitudes', repo.contar('solicitudes'), Icons.list_alt),
          _dato(
            'Publicadas',
            repo.contar('solicitudes', campo: 'estado', valor: 'Publicada'),
            Icons.campaign_outlined,
          ),
          _dato(
            'En proceso',
            repo.contar('solicitudes', campo: 'estado', valor: 'En Proceso'),
            Icons.engineering_outlined,
          ),
          _dato(
            'Completadas',
            repo.contar('solicitudes', campo: 'estado', valor: 'Completada'),
            Icons.verified_outlined,
          ),
          _dato(
            'Canceladas',
            repo.contar('solicitudes', campo: 'estado', valor: 'Cancelada'),
            Icons.cancel_outlined,
          ),
          _Finanzas(repo: repo),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Estadísticas de dinero (comisiones, recargas, saldos) y servicios por mes
// -----------------------------------------------------------------------------

class _Finanzas extends StatefulWidget {
  const _Finanzas({required this.repo});

  final RepositorioAdmin repo;

  @override
  State<_Finanzas> createState() => _EstadoFinanzas();
}

class _EstadoFinanzas extends State<_Finanzas> {
  late Future<Map<String, dynamic>> _futuro = widget.repo.estadisticas();

  static String _usd(Object? centavos) {
    final valor = centavos is num ? centavos : 0;
    return 'USD ${(valor / 100).toStringAsFixed(2)}';
  }

  static const _nombresMes = [
    'Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun',
    'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic',
  ];

  String _mes(String clave) {
    final partes = clave.split('-');
    final numero = partes.length == 2 ? int.tryParse(partes[1]) : null;
    return numero == null ? clave : '${_nombresMes[numero - 1]} ${partes[0].substring(2)}';
  }

  Widget _cifra(String titulo, String valor, IconData icono) {
    return SizedBox(
      width: 200,
      child: TarjetaHelpi(
        color: ColoresApp.verdeMenta,
        child: Column(
          children: [
            Icon(icono, color: ColoresApp.verdeAzulado, size: 28),
            const SizedBox(height: 6),
            Text(
              valor,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: ColoresApp.azulMarino,
              ),
            ),
            Text(titulo, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FutureBuilder<Map<String, dynamic>>(
        future: _futuro,
        builder: (context, instantanea) {
          if (instantanea.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            );
          }

          if (instantanea.hasError || instantanea.data == null) {
            return _MensajeConReintento(
              mensaje: 'No se pudieron cargar las estadísticas de dinero.',
              alReintentar: () => setState(
                () => _futuro = widget.repo.estadisticas(),
              ),
            );
          }

          final datos = instantanea.data!;
          final totales = datos['totales'] is Map
              ? Map<String, dynamic>.from(datos['totales'] as Map)
              : <String, dynamic>{};
          final porMes = (datos['porMes'] is List ? datos['porMes'] as List : [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          final maximo = porMes.fold<num>(
            1,
            (acumulado, m) {
              final valor = (m['comisionesCentavos'] as num?) ?? 0;
              return valor > acumulado ? valor : acumulado;
            },
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 10),
              Row(
                children: [
                  const Text(
                    'Finanzas',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: ColoresApp.azulMarino,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('· comisión actual ${datos['comisionPorcentaje'] ?? 13}%'),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Actualizar',
                    onPressed: () => setState(
                      () => _futuro = widget.repo.estadisticas(),
                    ),
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  _cifra(
                    'Comisiones cobradas',
                    _usd(totales['comisionesCobradasCentavos']),
                    Icons.savings_outlined,
                  ),
                  _cifra(
                    'Recargas (${totales['cantidadRecargas'] ?? 0})',
                    _usd(totales['recargasCentavos']),
                    Icons.add_card,
                  ),
                  _cifra(
                    'Saldo de prestadores',
                    _usd(totales['saldoDisponibleCentavos']),
                    Icons.account_balance_wallet_outlined,
                  ),
                  _cifra(
                    'Retenido en servicios',
                    _usd(totales['saldoRetenidoCentavos']),
                    Icons.lock_clock_outlined,
                  ),
                  _cifra(
                    'Valor de servicios completados',
                    _usd(totales['valorServiciosCompletadosCentavos']),
                    Icons.handshake_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TarjetaHelpi(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Comisiones cobradas por mes',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    for (final m in porMes)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            SizedBox(width: 60, child: Text(_mes('${m['mes']}'))),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: (((m['comisionesCentavos'] as num?) ?? 0) /
                                          maximo)
                                      .toDouble(),
                                  minHeight: 14,
                                  backgroundColor: const Color(0xFFE2E8F0),
                                  color: ColoresApp.verdeAzulado,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            SizedBox(
                              width: 190,
                              child: Text(
                                '${_usd(m['comisionesCentavos'])} · '
                                '${m['serviciosCompletados'] ?? 0} servicio(s)',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Usuarios
// -----------------------------------------------------------------------------

class _ListaUsuarios extends StatefulWidget {
  const _ListaUsuarios({required this.repo, required this.proveedores});

  final RepositorioAdmin repo;

  /// true = pestaña Proveedores (verificados); false = pestaña Solicitantes.
  final bool proveedores;

  @override
  State<_ListaUsuarios> createState() => _EstadoListaUsuarios();
}

class _EstadoListaUsuarios extends State<_ListaUsuarios> {
  List<String> get _filtros => widget.proveedores
      ? const ['Todos', 'Suspendidos', 'Con reportes', 'Administradores']
      : const [
          'Todos',
          'Quieren ser proveedor',
          'Rechazados',
          'Suspendidos',
          'Con reportes',
          'Administradores',
        ];

  late final Stream<List<Map<String, dynamic>>> _flujo = widget.repo.usuarios();

  String _texto = '';
  String _filtro = 'Todos';

  bool _pasaFiltro(Map<String, dynamic> u) {
    // Cada pestaña muestra solo su tipo de usuario.
    if (RepositorioAdmin.esProveedor(u) != widget.proveedores) return false;

    switch (_filtro) {
      case 'Quieren ser proveedor':
        return u['estadoProveedor'] == 'pendiente';
      case 'Rechazados':
        return u['estadoProveedor'] == 'rechazado' ||
            u['estadoProveedor'] == 'revocado';
      case 'Suspendidos':
        return RepositorioAdmin.estaSuspendido(u);
      case 'Con reportes':
        return ((u['reportesActivos'] as num?) ?? 0) > 0;
      case 'Administradores':
        return u['esAdmin'] == true;
      default:
        return true;
    }
  }

  void _abrirDetalle(Map<String, dynamic> usuario) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _DetalleUsuario(repo: widget.repo, usuario: usuario),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Buscar por nombre, correo, teléfono o ciudad',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (valor) =>
                setState(() => _texto = valor.trim().toLowerCase()),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              for (final filtro in _filtros)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(filtro),
                    selected: _filtro == filtro,
                    selectedColor: ColoresApp.verdeMenta,
                    onSelected: (_) => setState(() => _filtro = filtro),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: _flujo,
            builder: (context, instantanea) {
              if (instantanea.hasError) {
                return const Center(
                  child: Text('No se pudieron cargar los usuarios.'),
                );
              }
              if (!instantanea.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final lista = instantanea.data!.where((u) {
                final contenido =
                    '${u['nombre']} ${u['correo']} ${u['telefono']} ${u['ciudad']}'
                        .toLowerCase();
                return contenido.contains(_texto) && _pasaFiltro(u);
              }).toList()
                ..sort(
                  (a, b) => _nombre(a).toLowerCase().compareTo(
                    _nombre(b).toLowerCase(),
                  ),
                );

              if (lista.isEmpty) {
                return Center(
                  child: Text(
                    widget.proveedores
                        ? 'No hay proveedores con este filtro.'
                        : 'No hay solicitantes con este filtro.',
                  ),
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                itemCount: lista.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, i) {
                  final u = lista[i];
                  final suspension = _textoSuspension(u);
                  final reportes = (u['reportesActivos'] as num?)?.toInt() ?? 0;

                  return InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () => _abrirDetalle(u),
                    child: TarjetaHelpi(
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: suspension != null
                                ? ColoresApp.coral.withValues(alpha: 0.15)
                                : ColoresApp.verdeMenta,
                            child: Icon(
                              suspension != null
                                  ? Icons.block
                                  : u['rol'] == 'prestador'
                                  ? Icons.volunteer_activism_outlined
                                  : Icons.person_outline,
                              color: suspension != null
                                  ? ColoresApp.coral
                                  : ColoresApp.verdeAzulado,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _nombre(u),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: ColoresApp.azulMarino,
                                  ),
                                ),
                                Text('${u['correo'] ?? ''}'),
                                Text(
                                  widget.proveedores && u['categorias'] is List
                                      ? '${(u['categorias'] as List).join(', ')} · ${u['ciudad'] ?? ''}'
                                      : '${u['ciudad'] ?? ''}'
                                            '${u['estadoProveedor'] == 'pendiente' ? ' · Solicitud de proveedor pendiente' : ''}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                if (suspension != null ||
                                    reportes > 0 ||
                                    u['esAdmin'] == true) ...[
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      if (suspension != null)
                                        _Insignia(
                                          suspension,
                                          color: ColoresApp.coral,
                                        ),
                                      if (reportes > 0)
                                        _Insignia(
                                          '$reportes reporte(s)',
                                          color: Colors.orange.shade800,
                                        ),
                                      if (u['esAdmin'] == true)
                                        const _Insignia('ADMIN'),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _DetalleUsuario extends StatelessWidget {
  const _DetalleUsuario({required this.repo, required this.usuario});

  final RepositorioAdmin repo;
  final Map<String, dynamic> usuario;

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
                color: ColoresApp.grisOscuro,
              ),
            ),
          ),
          Expanded(child: SelectableText(valor)),
        ],
      ),
    );
  }

  Future<void> _hacer(
    BuildContext context,
    Future<bool> Function(BuildContext) accion,
  ) async {
    final navegador = Navigator.of(context);
    final hecho = await accion(context);
    if (hecho) navegador.pop();
  }

  @override
  Widget build(BuildContext context) {
    final uid = '${usuario['uid'] ?? ''}';
    final nombre = _nombre(usuario);
    final suspendido = RepositorioAdmin.estaSuspendido(usuario);
    final hasta = RepositorioAdmin.suspendidoHasta(usuario);
    final esAdmin = usuario['esAdmin'] == true;
    final esYo = uid == repo.uidActual;
    final acciones = _AccionesUsuario(repo);

    final categorias = usuario['categorias'];
    final promedio = usuario['promedio'];
    final total = (usuario['totalCalificaciones'] as num?)?.toInt() ?? 0;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          0,
          24,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              nombre,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: ColoresApp.azulMarino,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              children: [
                if (suspendido)
                  _Insignia(_textoSuspension(usuario)!, color: ColoresApp.coral)
                else
                  const _Insignia('ACTIVO'),
                if (esAdmin) const _Insignia('ADMIN'),
                if (esYo) const _Insignia('TÚ', color: ColoresApp.azulMarino),
              ],
            ),
            const SizedBox(height: 16),
            _fila('Correo', '${usuario['correo'] ?? ''}'),
            _fila('Teléfono', '${usuario['telefono'] ?? ''}'),
            _fila('Rol', '${usuario['rol'] ?? ''}'),
            _fila(
              'Ubicación',
              [usuario['ciudad'], usuario['sector']]
                  .where((v) => v != null && '$v'.trim().isNotEmpty)
                  .join(' · '),
            ),
            _fila(
              'Categorías',
              categorias is List ? categorias.join(', ') : '${categorias ?? ''}',
            ),
            _fila(
              'Calificación',
              promedio is num
                  ? '${promedio.toStringAsFixed(1)} ★ ($total reseña(s))'
                  : 'Sin calificaciones',
            ),
            _fila('Reportes activos', '${usuario['reportesActivos'] ?? 0}'),
            _fila('Proveedor', switch (usuario['estadoProveedor']) {
              'aprobado' => 'Verificado ✓',
              'pendiente' => 'Solicitud en revisión',
              'rechazado' => 'Solicitud rechazada',
              'revocado' => 'Verificación retirada',
              _ => 'No lo ha solicitado',
            }),
            _fila('Términos aceptados', _formatoFecha(
              (usuario['terminosAceptados'] is Map)
                  ? (usuario['terminosAceptados'] as Map)['fechaAceptacion']
                  : null,
            )),
            if (suspendido) ...[
              _fila(
                'Suspendido hasta',
                hasta == null ? 'Indefinido' : _formatoFecha(hasta),
              ),
              _fila('Motivo', '${usuario['motivoSuspension'] ?? ''}'),
              _fila('Suspendido el', _formatoFecha(usuario['suspendidoEn'])),
            ],
            _fila('UID', uid),
            const SizedBox(height: 12),
            _SaldoUsuario(repo: repo, uid: uid, nombre: nombre),
            const SizedBox(height: 20),
            const Divider(),
            const SizedBox(height: 12),
            if (esYo)
              const Text(
                'Esta es tu cuenta: no puedes suspenderte ni quitarte el permiso.',
                style: TextStyle(fontSize: 13),
              )
            else ...[
              if (suspendido)
                FilledButton.icon(
                  onPressed: () => _hacer(
                    context,
                    (c) => acciones.reactivar(c, uid, nombre),
                  ),
                  icon: const Icon(Icons.lock_open),
                  label: const Text('Reactivar cuenta'),
                )
              else
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: ColoresApp.coral,
                  ),
                  onPressed: () => _hacer(
                    context,
                    (c) => acciones.suspender(c, uid, nombre),
                  ),
                  icon: const Icon(Icons.block),
                  label: const Text('Suspender (temporal o indefinida)'),
                ),
              const SizedBox(height: 10),
              if (suspendido)
                OutlinedButton.icon(
                  onPressed: () => _hacer(
                    context,
                    (c) => acciones.suspender(c, uid, nombre),
                  ),
                  icon: const Icon(Icons.schedule),
                  label: const Text('Cambiar duración de la suspensión'),
                ),
              if (suspendido) const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => _hacer(
                  context,
                  (c) => acciones.advertir(c, uid, nombre),
                ),
                icon: const Icon(Icons.campaign_outlined),
                label: const Text('Enviar alerta'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => _hacer(
                  context,
                  (c) => acciones.cambiarAdmin(
                    c,
                    uid,
                    nombre,
                    darPermiso: !esAdmin,
                  ),
                ),
                icon: Icon(
                  esAdmin
                      ? Icons.remove_moderator_outlined
                      : Icons.admin_panel_settings_outlined,
                ),
                label: Text(
                  esAdmin
                      ? 'Quitar permiso de administrador'
                      : 'Dar permiso de administrador',
                ),
              ),
              if (RepositorioAdmin.esProveedor(usuario)) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ColoresApp.coral,
                  ),
                  onPressed: () => _hacer(
                    context,
                    (c) => acciones.revocarProveedor(c, uid, nombre),
                  ),
                  icon: const Icon(Icons.gpp_bad_outlined),
                  label: const Text('Quitar verificación de proveedor'),
                ),
              ],
              const SizedBox(height: 10),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFB3261E),
                ),
                onPressed: () => _hacer(
                  context,
                  (c) => acciones.eliminarUsuario(c, uid, nombre),
                ),
                icon: const Icon(Icons.delete_forever),
                label: const Text('Eliminar usuario y todos sus datos'),
              ),
            ],
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: uid));
                aviso(context, 'UID copiado.');
              },
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('Copiar UID'),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Solicitudes
// -----------------------------------------------------------------------------

class _ListaSolicitudes extends StatefulWidget {
  const _ListaSolicitudes({required this.repo});

  final RepositorioAdmin repo;

  @override
  State<_ListaSolicitudes> createState() => _EstadoListaSolicitudes();
}

class _EstadoListaSolicitudes extends State<_ListaSolicitudes> {
  static const _estados = [
    'Todas',
    'Publicada',
    'Aceptada',
    'En Proceso',
    'Completada',
    'Cancelada',
  ];

  late final Stream<List<Map<String, dynamic>>> _flujo =
      widget.repo.solicitudes();

  String _estado = 'Todas';
  String _texto = '';

  Future<void> _retirar(Map<String, dynamic> solicitud) async {
    final ok = await _confirmar(
      context,
      titulo: 'Retirar solicitud',
      mensaje:
          '¿Retirar "${solicitud['titulo'] ?? 'esta solicitud'}"? '
          'Quedará como Cancelada y seguirá guardada.',
      accion: 'Retirar',
    );
    if (!ok) return;

    try {
      await widget.repo.retirarSolicitud(solicitud['id'] as String);
      if (mounted) aviso(context, 'Solicitud retirada (Cancelada).');
    } catch (error) {
      if (mounted) aviso(context, _mensajeError(error));
    }
  }

  Future<void> _eliminar(Map<String, dynamic> solicitud) async {
    final titulo = '${solicitud['titulo'] ?? 'esta solicitud'}';

    final motivo = await _pedirTexto(
      context,
      titulo: 'Eliminar definitivamente',
      descripcion:
          'Se borrará "$titulo" de la base de datos junto con sus '
          'calificaciones y notificaciones. Esta acción NO se puede deshacer.\n\n'
          'Los participantes recibirán un aviso.',
      etiqueta: 'Motivo (opcional)',
      accion: 'Eliminar',
      peligrosa: true,
    );
    if (motivo == null) return;

    try {
      await widget.repo.eliminarSolicitud(
        solicitud['id'] as String,
        motivo: motivo,
      );
      if (mounted) aviso(context, 'Solicitud eliminada de la base de datos.');
    } catch (error) {
      if (mounted) aviso(context, _mensajeError(error));
    }
  }

  Color _colorEstado(String estado) {
    switch (estado) {
      case 'Completada':
        return Colors.green.shade700;
      case 'Cancelada':
        return ColoresApp.coral;
      case 'En Proceso':
      case 'Aceptada':
        return Colors.orange.shade800;
      default:
        return ColoresApp.verdeAzulado;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Buscar por título, categoría o ciudad',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (valor) =>
                setState(() => _texto = valor.trim().toLowerCase()),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              for (final estado in _estados)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(estado),
                    selected: _estado == estado,
                    selectedColor: ColoresApp.verdeMenta,
                    onSelected: (_) => setState(() => _estado = estado),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: _flujo,
            builder: (context, instantanea) {
              if (instantanea.hasError) {
                return const Center(
                  child: Text(
                    'No se pudieron cargar las solicitudes.\n'
                    'Revisa que existan en Firestore y las reglas.',
                    textAlign: TextAlign.center,
                  ),
                );
              }
              if (!instantanea.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final lista = instantanea.data!.where((s) {
                final estado = s['estado'] ?? 'Publicada';
                final contenido =
                    '${s['titulo']} ${s['categoria']} ${s['ciudad']} ${s['sector']}'
                        .toLowerCase();
                return (_estado == 'Todas' || estado == _estado) &&
                    contenido.contains(_texto);
              }).toList()
                ..sort(
                  (a, b) => '${b['creada'] ?? ''}'.compareTo('${a['creada'] ?? ''}'),
                );

              if (lista.isEmpty) {
                return const Center(child: Text('Sin solicitudes.'));
              }

              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                itemCount: lista.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, i) {
                  final s = lista[i];
                  final estado = '${s['estado'] ?? 'Publicada'}';
                  final centavos = (s['montoCentavos'] as num?) ?? 0;
                  final sePuedeRetirar =
                      estado != 'Cancelada' && estado != 'Completada';

                  return TarjetaHelpi(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${s['titulo'] ?? 'Solicitud'}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: ColoresApp.azulMarino,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${s['categoria'] ?? ''} · '
                                '${s['ciudad'] ?? ''} · ${s['sector'] ?? ''}',
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  _Insignia(
                                    estado.toUpperCase(),
                                    color: _colorEstado(estado),
                                  ),
                                  Text(
                                    'USD ${(centavos / 100).toStringAsFixed(2)}',
                                    style: const TextStyle(
                                      color: ColoresApp.verdeAzulado,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (s['retiradaPorAdmin'] == true)
                                    const _Insignia(
                                      'RETIRADA POR ADMIN',
                                      color: ColoresApp.grisOscuro,
                                    ),
                                ],
                              ),
                              if (_formatoFecha(s['creada']).isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    'Creada: ${_formatoFecha(s['creada'])}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'Acciones',
                          onSelected: (opcion) {
                            if (opcion == 'retirar') _retirar(s);
                            if (opcion == 'eliminar') _eliminar(s);
                          },
                          itemBuilder: (_) => [
                            if (sePuedeRetirar)
                              const PopupMenuItem(
                                value: 'retirar',
                                child: ListTile(
                                  leading: Icon(Icons.block),
                                  title: Text('Retirar'),
                                  subtitle: Text('Queda como Cancelada'),
                                ),
                              ),
                            const PopupMenuItem(
                              value: 'eliminar',
                              child: ListTile(
                                leading: Icon(
                                  Icons.delete_forever,
                                  color: ColoresApp.coral,
                                ),
                                title: Text(
                                  'Eliminar definitivamente',
                                  style: TextStyle(color: ColoresApp.coral),
                                ),
                                subtitle: Text('Se borra de la base de datos'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Reportes
// -----------------------------------------------------------------------------

// -----------------------------------------------------------------------------
// Soporte
// -----------------------------------------------------------------------------

class _ListaSoporte extends StatefulWidget {
  const _ListaSoporte({required this.repo});

  final RepositorioAdmin repo;

  @override
  State<_ListaSoporte> createState() => _EstadoListaSoporte();
}

class _EstadoListaSoporte extends State<_ListaSoporte> {
  static const _estados = {'abierto': 'Pendientes', 'atendido': 'Respondidos'};
  static const _temas = {
    'cuenta': 'Cuenta',
    'pagos': 'Pagos y saldo',
    'servicio': 'Servicio',
    'seguridad': 'Seguridad',
    'otro': 'Otro',
  };

  String _estado = 'abierto';
  late Future<List<Map<String, dynamic>>> _futuro = widget.repo.mensajesSoporte(
    estado: _estado,
  );

  void _recargar() {
    setState(() => _futuro = widget.repo.mensajesSoporte(estado: _estado));
  }

  Future<void> _responder(Map<String, dynamic> ticket) async {
    final respuesta = await _pedirTexto(
      context,
      titulo: 'Responder a ${ticket['nombre'] ?? 'el usuario'}',
      descripcion: 'Le llegará como alerta en Helpi (y por correo si está configurado).',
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
      _recargar();
    } catch (error) {
      if (mounted) aviso(context, _mensajeError(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final entrada in _estados.entries)
                      ChoiceChip(
                        label: Text(entrada.value),
                        selected: _estado == entrada.key,
                        selectedColor: ColoresApp.verdeMenta,
                        onSelected: (_) {
                          _estado = entrada.key;
                          _recargar();
                        },
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Actualizar',
                onPressed: _recargar,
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
                return _MensajeConReintento(
                  mensaje: _mensajeError(instantanea.error!),
                  alReintentar: _recargar,
                );
              }

              final lista = instantanea.data ?? [];

              if (lista.isEmpty) {
                return Center(
                  child: Text(
                    'No hay mensajes ${_estados[_estado]!.toLowerCase()}.',
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                itemCount: lista.length,
                itemBuilder: (context, indice) {
                  final t = lista[indice];
                  final atendido = t['estado'] == 'atendido';

                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${t['asunto'] ?? ''}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${t['nombre'] ?? 'Usuario'} · ${t['correo'] ?? ''} · '
                            '${_temas[t['tema']] ?? 'Otro'} · ${_formatoFecha(t['creada'])}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: ColoresApp.grisOscuro,
                            ),
                          ),
                          const SizedBox(height: 8),
                          SelectableText('${t['mensaje'] ?? ''}'),
                          if (atendido) ...[
                            const SizedBox(height: 10),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: ColoresApp.verdeMenta,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                'Respuesta (${_formatoFecha(t['atendidoEn'])}): '
                                '${t['respuesta'] ?? ''}',
                              ),
                            ),
                          ] else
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
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ListaReportes extends StatefulWidget {
  const _ListaReportes({required this.repo});

  final RepositorioAdmin repo;

  @override
  State<_ListaReportes> createState() => _EstadoListaReportes();
}

class _EstadoListaReportes extends State<_ListaReportes> {
  static const _estados = {
    'abierto': 'Abiertos',
    'resuelto': 'Resueltos',
    'descartado': 'Descartados',
  };

  String _estado = 'abierto';
  late Future<List<Map<String, dynamic>>> _futuro = widget.repo.reportes(
    estado: _estado,
  );

  void _recargar() {
    setState(() => _futuro = widget.repo.reportes(estado: _estado));
  }

  Future<void> _atender(Map<String, dynamic> reporte, String estado) async {
    final nota = await _pedirTexto(
      context,
      titulo: estado == 'resuelto' ? 'Marcar como resuelto' : 'Descartar reporte',
      descripcion: estado == 'resuelto'
          ? 'El reporte se cierra y se descuenta de los reportes activos del usuario.'
          : 'El reporte se considera sin fundamento y se descuenta de los reportes activos.',
      etiqueta: 'Nota interna (opcional)',
      accion: estado == 'resuelto' ? 'Resolver' : 'Descartar',
    );
    if (nota == null) return;

    try {
      await widget.repo.atenderReporte(
        '${reporte['id']}',
        estado,
        nota: nota,
      );
      if (!mounted) return;
      aviso(
        context,
        estado == 'resuelto' ? 'Reporte resuelto.' : 'Reporte descartado.',
      );
      _recargar();
    } catch (error) {
      if (mounted) aviso(context, _mensajeError(error));
    }
  }

  Future<void> _suspenderReportado(Map<String, dynamic> reporte) async {
    final uid = '${reporte['destinoUid'] ?? ''}';
    if (uid.isEmpty) return;

    await _AccionesUsuario(widget.repo).suspender(
      context,
      uid,
      '${reporte['destinoNombre'] ?? 'el usuario reportado'}',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final entrada in _estados.entries)
                      ChoiceChip(
                        label: Text(entrada.value),
                        selected: _estado == entrada.key,
                        selectedColor: ColoresApp.verdeMenta,
                        onSelected: (_) {
                          _estado = entrada.key;
                          _recargar();
                        },
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Actualizar',
                onPressed: _recargar,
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
                return _MensajeConReintento(
                  mensaje: _mensajeError(instantanea.error!),
                  alReintentar: _recargar,
                );
              }

              final lista = instantanea.data ?? [];

              if (lista.isEmpty) {
                return Center(
                  child: Text(
                    'No hay reportes ${_estados[_estado]!.toLowerCase()}.',
                  ),
                );
              }

              return RefreshIndicator(
                onRefresh: () async => _recargar(),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: lista.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final r = lista[i];
                    final abierto = r['estado'] == 'abierto';

                    return TarjetaHelpi(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${r['motivo'] ?? ''}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: ColoresApp.azulMarino,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Reportado: ${r['destinoNombre'] ?? r['destinoUid'] ?? ''}',
                          ),
                          Text('Por: ${r['autorNombre'] ?? r['autorUid'] ?? ''}'),
                          Text(
                            _formatoFecha(r['creada']),
                            style: const TextStyle(fontSize: 12),
                          ),
                          if (!abierto) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Atendido el ${_formatoFecha(r['atendidoEn'])}'
                              '${(r['nota'] ?? '').toString().isNotEmpty ? ' · ${r['nota']}' : ''}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ],
                          if (abierto) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.end,
                              children: [
                                TextButton.icon(
                                  onPressed: () => _suspenderReportado(r),
                                  icon: const Icon(Icons.block, size: 18),
                                  label: const Text('Suspender reportado'),
                                ),
                                OutlinedButton(
                                  onPressed: () => _atender(r, 'descartado'),
                                  child: const Text('Descartar'),
                                ),
                                FilledButton(
                                  onPressed: () => _atender(r, 'resuelto'),
                                  child: const Text('Resolver'),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Historial de acciones de administradores
// -----------------------------------------------------------------------------

class _Historial extends StatefulWidget {
  const _Historial({required this.repo});

  final RepositorioAdmin repo;

  @override
  State<_Historial> createState() => _EstadoHistorial();
}

class _EstadoHistorial extends State<_Historial> {
  late Future<List<Map<String, dynamic>>> _futuro = widget.repo.historial();

  void _recargar() {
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
        {
          final centavos = (detalle['montoCentavos'] as num?) ?? 0;
          return '${centavos >= 0 ? 'Sumó' : 'Restó'} '
              'USD ${(centavos.abs() / 100).toStringAsFixed(2)} al saldo de '
              '$nombre$conMotivo';
        }
      default:
        return '${a['accion'] ?? 'Acción'}';
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _futuro,
      builder: (context, instantanea) {
        if (instantanea.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }

        if (instantanea.hasError) {
          return _MensajeConReintento(
            mensaje: _mensajeError(instantanea.error!),
            alReintentar: _recargar,
          );
        }

        final lista = instantanea.data ?? [];

        return RefreshIndicator(
          onRefresh: () async => _recargar(),
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: lista.isEmpty ? 1 : lista.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              if (lista.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.only(top: 40),
                  child: Text(
                    'Todavía no hay acciones registradas.\n'
                    'Aquí aparecerá cada suspensión, aviso o eliminación.',
                    textAlign: TextAlign.center,
                  ),
                );
              }

              final a = lista[i];

              return TarjetaHelpi(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(_icono(a['accion']?.toString()),
                        color: ColoresApp.verdeAzulado),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _describir(a),
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: ColoresApp.azulMarino,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${a['adminCorreo'] ?? a['adminUid'] ?? ''} · '
                            '${_formatoFecha(a['creada'])}',
                            style: const TextStyle(fontSize: 12),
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
  }
}

// -----------------------------------------------------------------------------
// Verificación de proveedores (solicitudes para ser proveedor)
// -----------------------------------------------------------------------------

class _ListaVerificacion extends StatefulWidget {
  const _ListaVerificacion({required this.repo});

  final RepositorioAdmin repo;

  @override
  State<_ListaVerificacion> createState() => _EstadoListaVerificacion();
}

class _EstadoListaVerificacion extends State<_ListaVerificacion> {
  static const _estados = {
    'pendiente': 'Pendientes',
    'aprobada': 'Aprobadas',
    'rechazada': 'Rechazadas',
    'revocada': 'Revocadas',
  };

  String _estado = 'pendiente';
  late Future<List<Map<String, dynamic>>> _futuro = widget.repo
      .solicitudesProveedor(estado: _estado);

  void _recargar() {
    setState(() {
      _futuro = widget.repo.solicitudesProveedor(estado: _estado);
    });
  }

  Future<void> _abrir(Map<String, dynamic> solicitud) async {
    final cambio = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => _PantallaRevisionProveedor(
          repo: widget.repo,
          uid: '${solicitud['uid']}',
        ),
      ),
    );

    if (cambio == true && mounted) _recargar();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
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
                        selectedColor: ColoresApp.verdeMenta,
                        onSelected: (_) {
                          _estado = entrada.key;
                          _recargar();
                        },
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Actualizar',
                onPressed: _recargar,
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
                return _MensajeConReintento(
                  mensaje: _mensajeError(instantanea.error!),
                  alReintentar: _recargar,
                );
              }

              final lista = instantanea.data ?? [];

              if (lista.isEmpty) {
                return Center(
                  child: Text(
                    _estado == 'pendiente'
                        ? 'No hay solicitudes de proveedor por revisar.'
                        : 'No hay solicitudes ${_estados[_estado]!.toLowerCase()}.',
                    textAlign: TextAlign.center,
                  ),
                );
              }

              return RefreshIndicator(
                onRefresh: () async => _recargar(),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: lista.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final s = lista[i];
                    final categorias = s['categorias'] is List
                        ? (s['categorias'] as List).join(', ')
                        : '';

                    return InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: () => _abrir(s),
                      child: TarjetaHelpi(
                        child: Row(
                          children: [
                            const CircleAvatar(
                              backgroundColor: ColoresApp.verdeMenta,
                              child: Icon(
                                Icons.badge_outlined,
                                color: ColoresApp.verdeAzulado,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${s['nombre'] ?? 'Sin nombre'}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: ColoresApp.azulMarino,
                                    ),
                                  ),
                                  Text('${s['correo'] ?? ''}'),
                                  Text(
                                    '$categorias · ${s['ciudad'] ?? ''}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  Text(
                                    'Enviada: ${_formatoFecha(s['enviada'])}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  if ((s['motivoRechazo'] ?? '')
                                      .toString()
                                      .isNotEmpty)
                                    Text(
                                      'Motivo: ${s['motivoRechazo']}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Motivos frecuentes para rechazar una solicitud de proveedor.
const _motivosRechazoProveedor = [
  'La foto de la cédula está borrosa o no se lee.',
  'Los datos no coinciden con la cédula.',
  'La cédula no es válida o está vencida.',
  'Falta información sobre los servicios que ofrece.',
  'La selfie no coincide con la foto de la cédula.',
];

class _PantallaRevisionProveedor extends StatefulWidget {
  const _PantallaRevisionProveedor({required this.repo, required this.uid});

  final RepositorioAdmin repo;
  final String uid;

  @override
  State<_PantallaRevisionProveedor> createState() =>
      _EstadoPantallaRevisionProveedor();
}

class _EstadoPantallaRevisionProveedor
    extends State<_PantallaRevisionProveedor> {
  late Future<Map<String, dynamic>> _futuro = widget.repo
      .detalleSolicitudProveedor(widget.uid);

  bool _procesando = false;

  void _recargar() {
    setState(() {
      _futuro = widget.repo.detalleSolicitudProveedor(widget.uid);
    });
  }

  Future<void> _aprobar(String nombre) async {
    final ok = await _confirmar(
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
      Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) aviso(context, _mensajeError(error));
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  /// Lista de motivos para elegir, o uno escrito a mano.
  Future<String?> _pedirMotivoRechazo(String nombre) {
    final controlador = TextEditingController();
    int? seleccion; // índice en la lista; -1 = otro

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
            content: SizedBox(
              width: 460,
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
                        selectedColor: ColoresApp.coral,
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
                      selectedColor: ColoresApp.coral,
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
                  backgroundColor: ColoresApp.coral,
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
              child: InteractiveViewer(
                maxScale: 5,
                child: Image.memory(bytes),
              ),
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
      width: 260,
      child: TarjetaHelpi(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            if (bytes == null)
              const SizedBox(
                height: 140,
                child: Center(child: Text('No la subió')),
              )
            else
              InkWell(
                onTap: () => _verFoto(titulo, bytes),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(
                    bytes,
                    height: 160,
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
                  style: TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _fila(String etiqueta, String valor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(
              etiqueta,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: ColoresApp.grisOscuro,
              ),
            ),
          ),
          Expanded(child: SelectableText(valor)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Revisar solicitud de proveedor')),
      body: FondoHelpi(
        child: SafeArea(
          child: FutureBuilder<Map<String, dynamic>>(
            future: _futuro,
            builder: (context, instantanea) {
              if (instantanea.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }

              if (instantanea.hasError) {
                return _MensajeConReintento(
                  mensaje: _mensajeError(instantanea.error!),
                  alReintentar: _recargar,
                );
              }

              final s = instantanea.data!;
              final nombre = '${s['nombre'] ?? 'Sin nombre'}';
              final pendiente = s['estado'] == 'pendiente';
              final documentos = s['documentos'] is Map
                  ? Map<String, dynamic>.from(s['documentos'] as Map)
                  : <String, dynamic>{};
              final categorias = s['categorias'] is List
                  ? (s['categorias'] as List).join(', ')
                  : '';

              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      TarjetaHelpi(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              nombre,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: ColoresApp.azulMarino,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: _Insignia(
                                '${s['estado'] ?? ''}'.toUpperCase(),
                                color: pendiente
                                    ? Colors.orange.shade800
                                    : s['estado'] == 'aprobada'
                                    ? Colors.green.shade700
                                    : ColoresApp.coral,
                              ),
                            ),
                            const SizedBox(height: 12),
                            _fila('Cédula', '${s['cedula'] ?? ''}'),
                            _fila('Correo', '${s['correo'] ?? ''}'),
                            _fila('Teléfono', '${s['telefono'] ?? ''}'),
                            _fila(
                              'Ubicación',
                              '${s['ciudad'] ?? ''} · ${s['sector'] ?? ''}',
                            ),
                            _fila('Categorías', categorias),
                            _fila(
                              'Experiencia',
                              '${s['experienciaAnios'] ?? 0} año(s)',
                            ),
                            _fila('Servicios', '${s['descripcion'] ?? ''}'),
                            _fila(
                              'Disponibilidad',
                              '${s['disponibilidad'] ?? ''}',
                            ),
                            _fila('Enviada', _formatoFecha(s['enviada'])),
                            if (!pendiente) ...[
                              _fila(
                                'Revisada',
                                _formatoFecha(s['revisadaEn']),
                              ),
                              if ((s['motivoRechazo'] ?? '')
                                  .toString()
                                  .isNotEmpty)
                                _fila('Motivo', '${s['motivoRechazo']}'),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Fotos de identificación',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: ColoresApp.verdeAzulado,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          _foto(
                            'Cédula (frente)',
                            documentos['cedula_frente'],
                          ),
                          _foto(
                            'Cédula (reverso)',
                            documentos['cedula_reverso'],
                          ),
                          _foto(
                            'Selfie con la cédula',
                            documentos['selfie'],
                          ),
                        ],
                      ),
                      if (pendiente) ...[
                        const SizedBox(height: 24),
                        const Text(
                          'Revisa que el nombre y la foto de la cédula coincidan '
                          'con los datos del usuario antes de aprobar.',
                          style: TextStyle(fontSize: 13),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          alignment: WrapAlignment.end,
                          children: [
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: ColoresApp.coral,
                              ),
                              onPressed: _procesando
                                  ? null
                                  : () => _rechazar(nombre),
                              icon: const Icon(Icons.close),
                              label: const Text('Rechazar'),
                            ),
                            FilledButton.icon(
                              onPressed: _procesando
                                  ? null
                                  : () => _aprobar(nombre),
                              icon: const Icon(Icons.verified),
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
          ),
        ),
      ),
    );
  }
}


// -----------------------------------------------------------------------------
// Saldo del usuario (billetera) en su ficha
// -----------------------------------------------------------------------------

class _SaldoUsuario extends StatefulWidget {
  const _SaldoUsuario({
    required this.repo,
    required this.uid,
    required this.nombre,
  });

  final RepositorioAdmin repo;
  final String uid;
  final String nombre;

  @override
  State<_SaldoUsuario> createState() => _EstadoSaldoUsuario();
}

class _EstadoSaldoUsuario extends State<_SaldoUsuario> {
  late Future<Map<String, dynamic>> _futuro = widget.repo.billeteraDe(widget.uid);

  static String _dolares(Object? centavos) {
    final valor = centavos is num ? centavos : 0;
    return 'USD ${(valor / 100).toStringAsFixed(2)}';
  }

  Future<void> _ajustar() async {
    final controladorMonto = TextEditingController();
    final controladorMotivo = TextEditingController();
    var sumar = true;

    final resultado = await showDialog<(int, String)>(
      context: context,
      builder: (dialogo) => StatefulBuilder(
        builder: (dialogo, actualizar) {
          final dolares = double.tryParse(
            controladorMonto.text.trim().replaceAll(',', '.'),
          );
          final centavos = dolares == null ? 0 : (dolares * 100).round();
          final valido = centavos > 0 &&
              centavos <= 100000 &&
              controladorMotivo.text.trim().length >= 3;

          return AlertDialog(
            title: Text('Ajustar saldo de ${widget.nombre}'),
            content: SizedBox(
              width: 400,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                        value: true,
                        label: Text('Sumar'),
                        icon: Icon(Icons.add),
                      ),
                      ButtonSegment(
                        value: false,
                        label: Text('Restar'),
                        icon: Icon(Icons.remove),
                      ),
                    ],
                    selected: {sumar},
                    onSelectionChanged: (valor) =>
                        actualizar(() => sumar = valor.first),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controladorMonto,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Monto',
                      prefixText: 'USD ',
                    ),
                    onChanged: (_) => actualizar(() {}),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: controladorMotivo,
                    maxLength: 200,
                    decoration: const InputDecoration(
                      labelText: 'Motivo',
                      hintText: 'Ej. Saldo de cortesía para pruebas',
                    ),
                    onChanged: (_) => actualizar(() {}),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogo),
                child: const Text('Volver'),
              ),
              FilledButton(
                onPressed: valido
                    ? () => Navigator.pop(dialogo, (
                        sumar ? centavos : -centavos,
                        controladorMotivo.text.trim(),
                      ))
                    : null,
                child: const Text('Guardar'),
              ),
            ],
          );
        },
      ),
    );

    if (resultado == null || !mounted) return;

    try {
      await widget.repo.ajustarSaldo(widget.uid, resultado.$1, resultado.$2);
      if (!mounted) return;
      aviso(context, 'Saldo actualizado.');
      setState(() => _futuro = widget.repo.billeteraDe(widget.uid));
    } catch (error) {
      if (mounted) aviso(context, _mensajeError(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    return TarjetaHelpi(
      color: ColoresApp.verdeMenta,
      child: FutureBuilder<Map<String, dynamic>>(
        future: _futuro,
        builder: (context, instantanea) {
          final datos = instantanea.data;

          return Row(
            children: [
              const Icon(
                Icons.account_balance_wallet_outlined,
                color: ColoresApp.verdeAzulado,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: instantanea.connectionState != ConnectionState.done
                    ? const Text('Cargando saldo…')
                    : instantanea.hasError || datos == null
                    ? const Text('No se pudo cargar el saldo.')
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Saldo: ${_dolares(datos['disponibleCentavos'])}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            'Retenido: ${_dolares(datos['retenidoCentavos'])} · '
                            'Comisiones pagadas: ${_dolares(datos['totalComisionesCentavos'])}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
              ),
              TextButton(
                onPressed: _ajustar,
                child: const Text('Ajustar'),
              ),
            ],
          );
        },
      ),
    );
  }
}


// -----------------------------------------------------------------------------
// Configuración: categorías de servicios y % de comisión
// -----------------------------------------------------------------------------

class _Configuracion extends StatefulWidget {
  const _Configuracion({required this.repo});

  final RepositorioAdmin repo;

  @override
  State<_Configuracion> createState() => _EstadoConfiguracion();
}

class _EstadoConfiguracion extends State<_Configuracion> {
  final _nuevaCategoria = TextEditingController();
  final _comision = TextEditingController();

  List<String> _categorias = [];
  bool _cargando = true;
  bool _guardando = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _nuevaCategoria.dispose();
    _comision.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });

    try {
      final datos = await widget.repo.configuracion();
      if (!mounted) return;
      setState(() {
        _categorias = (datos['categorias'] is List ? datos['categorias'] as List : [])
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

    final ok = await _confirmar(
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
      if (mounted) aviso(context, _mensajeError(error));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());

    if (_error != null) {
      return _MensajeConReintento(
        mensaje: _mensajeError(_error!),
        alReintentar: _cargar,
      );
    }

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        TarjetaHelpi(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Comisión por servicio',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              const Text(
                'Porcentaje del valor del servicio que se retiene al prestador '
                'al aceptar y se cobra al completarse.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: 180,
                child: TextField(
                  controller: _comision,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Comisión',
                    suffixText: '%',
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        TarjetaHelpi(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Categorías de servicios',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              const Text(
                'Son las que aparecen al publicar una solicitud, en los filtros y '
                'al pedir ser proveedor. Las solicitudes antiguas conservan su categoría.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final categoria in _categorias)
                    InputChip(
                      label: Text(categoria),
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
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _nuevaCategoria,
                      maxLength: 40,
                      decoration: const InputDecoration(
                        labelText: 'Nueva categoría',
                        hintText: 'Ej. Jardinería',
                      ),
                      onSubmitted: (_) => _agregar(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: _agregar,
                    icon: const Icon(Icons.add),
                    label: const Text('Agregar'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: _guardando ? null : _guardar,
            icon: const Icon(Icons.save_outlined),
            label: const Text('Guardar cambios'),
          ),
        ),
      ],
    );
  }
}

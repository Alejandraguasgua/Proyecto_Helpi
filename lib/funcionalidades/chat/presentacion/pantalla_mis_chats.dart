import 'package:flutter/material.dart';

import '../../../nucleo/tema/colores_app.dart';
import '../datos/repositorio_chat.dart';
import 'pantalla_chat.dart';

/// Lista de conversaciones del usuario (como solicitante y como prestador).
class PantallaMisChats extends StatefulWidget {
  const PantallaMisChats({super.key, this.repositorio});

  final RepositorioChat? repositorio;

  @override
  State<PantallaMisChats> createState() => _EstadoPantallaMisChats();
}

class _EstadoPantallaMisChats extends State<PantallaMisChats> {
  late final RepositorioChat _repositorio;
  late Future<({List<Map<String, dynamic>> chats, int totalNoLeidos})> _futuro;

  @override
  void initState() {
    super.initState();
    _repositorio = widget.repositorio ?? RepositorioChat();
    _futuro = _repositorio.misChats();
  }

  Future<void> _recargar() async {
    setState(() => _futuro = _repositorio.misChats());
    await _futuro.catchError((_) => (chats: <Map<String, dynamic>>[], totalNoLeidos: 0));
  }

  Future<void> _abrir(Map<String, dynamic> chat) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PantallaChat(
          solicitudId: '${chat['solicitudId']}',
          tituloServicio: chat['titulo']?.toString(),
          nombreContraparte: chat['otroNombre']?.toString(),
        ),
      ),
    );
    if (mounted) _recargar();
  }

  String _fecha(Object? iso) {
    final fecha = DateTime.tryParse('${iso ?? ''}')?.toLocal();
    if (fecha == null) return '';
    final hoy = DateTime.now();
    String dos(int n) => n.toString().padLeft(2, '0');
    if (fecha.year == hoy.year && fecha.month == hoy.month && fecha.day == hoy.day) {
      return '${dos(fecha.hour)}:${dos(fecha.minute)}';
    }
    return '${dos(fecha.day)}/${dos(fecha.month)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ColoresApp.fondoGeneral,
      appBar: AppBar(title: const Text('Mensajes')),
      body: RefreshIndicator(
        onRefresh: _recargar,
        child: FutureBuilder<({List<Map<String, dynamic>> chats, int totalNoLeidos})>(
          future: _futuro,
          builder: (context, instantanea) {
            if (instantanea.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }

            if (instantanea.hasError) {
              return ListView(
                padding: const EdgeInsets.all(32),
                children: [
                  Text(
                    instantanea.error.toString().replaceFirst('Exception: ', ''),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: FilledButton(onPressed: _recargar, child: const Text('Reintentar')),
                  ),
                ],
              );
            }

            final chats = instantanea.data?.chats ?? const [];

            if (chats.isEmpty) {
              return ListView(
                padding: const EdgeInsets.all(32),
                children: const [
                  Icon(Icons.forum_outlined, size: 48, color: ColoresApp.grisOscuro),
                  SizedBox(height: 12),
                  Text(
                    'Aún no tienes conversaciones.\nCuando un prestador acepte tu solicitud '
                    '(o tú aceptes una), podrás escribirle desde el detalle del servicio.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: ColoresApp.grisOscuro),
                  ),
                ],
              );
            }

            return ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: chats.length,
              separatorBuilder: (context, indice) => const Divider(height: 1, indent: 72),
              itemBuilder: (context, indice) {
                final chat = chats[indice];
                final noLeidos = (chat['noLeidos'] as num?)?.toInt() ?? 0;
                final ultimo = chat['ultimoMensaje'];
                final nombre = '${chat['otroNombre'] ?? 'Usuario'}';
                final rol = chat['miRol'] == 'prestador' ? 'Solicitante' : 'Prestador';

                return ListTile(
                  tileColor: ColoresApp.blanco,
                  onTap: () => _abrir(chat),
                  leading: CircleAvatar(
                    backgroundColor: ColoresApp.verdeMenta,
                    foregroundColor: ColoresApp.turquesaPrincipal,
                    child: Text(nombre.isEmpty ? '?' : nombre[0].toUpperCase()),
                  ),
                  title: Text(
                    '$nombre · $rol',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: noLeidos > 0 ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    ultimo is Map
                        ? '${chat['titulo'] ?? ''} — ${ultimo['texto'] ?? ''}'
                        : '${chat['titulo'] ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        _fecha(chat['actualizadoEn']),
                        style: const TextStyle(fontSize: 12, color: ColoresApp.grisOscuro),
                      ),
                      if (noLeidos > 0) ...[
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: ColoresApp.coral,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            noLeidos > 99 ? '99+' : '$noLeidos',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

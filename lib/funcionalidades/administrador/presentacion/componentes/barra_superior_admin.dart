import 'package:flutter/material.dart';

import 'estilos_admin.dart';

/// Barra superior administrativa para escritorio y tablet.
class BarraSuperiorAdmin extends StatelessWidget {
  const BarraSuperiorAdmin({
    super.key,
    required this.titulo,
    this.nombreAdmin,
    this.fotoAdminUrl,
    this.alActualizar,
  });

  final String titulo;
  final String? nombreAdmin;
  final String? fotoAdminUrl;
  final VoidCallback? alActualizar;

  Widget _avatar() {
    final url = (fotoAdminUrl ?? '').trim();
    if (url.isNotEmpty) {
      return CircleAvatar(
        radius: 16,
        backgroundColor: EstilosAdmin.turquesaPastel,
        backgroundImage: NetworkImage(url),
      );
    }
    final inicial = (nombreAdmin ?? '').trim().isNotEmpty
        ? nombreAdmin!.trim()[0].toUpperCase()
        : 'A';
    return CircleAvatar(
      radius: 16,
      backgroundColor: EstilosAdmin.turquesaPastel,
      child: Text(
        inicial,
        style: const TextStyle(
          color: EstilosAdmin.turquesa,
          fontWeight: FontWeight.w800,
          fontSize: 13,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nombre = (nombreAdmin ?? '').trim();

    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: const BoxDecoration(
        color: EstilosAdmin.tarjeta,
        border: Border(bottom: BorderSide(color: EstilosAdmin.bordeSuave)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              titulo,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: EstilosAdmin.azulMarino,
              ),
            ),
          ),
          if (alActualizar != null) ...[
            IconButton(
              tooltip: 'Actualizar sección',
              icon: const Icon(
                Icons.refresh_rounded,
                color: EstilosAdmin.turquesa,
              ),
              onPressed: alActualizar,
            ),
            const SizedBox(width: 8),
          ],
          _avatar(),
          if (nombre.isNotEmpty) ...[
            const SizedBox(width: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Text(
                nombre,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: EstilosAdmin.textoPrincipal,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

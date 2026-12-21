import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../billetera/datos/repositorio_billetera.dart';
import '../../datos/repositorio_admin.dart';

/// Puntos de ruptura responsivos del panel administrativo.
enum TipoPantallaAdmin { movil, tablet, escritorio }

/// Paleta de colores y tokens visuales del panel administrativo de Helpi.
class EstilosAdmin {
  static const Color turquesa = Color(0xFF087F8C);
  static const Color turquesaOscuro = Color(0xFF008577);
  static const Color azulMarino = Color(0xFF101D3A);
  static const Color azulPastel = Color(0xFFDCEAF9);
  static const Color turquesaPastel = Color(0xFFE6F4F1);
  static const Color naranja = Color(0xFFD95B16);
  static const Color naranjaPastel = Color(0xFFFFE5C5);
  static const Color fondoGeneral = Color(0xFFF5F7FA);
  static const Color tarjeta = Color(0xFFFFFFFF);
  static const Color bordeSuave = Color(0xFFE2E8F0);
  static const Color textoPrincipal = Color(0xFF172033);
  static const Color textoSecundario = Color(0xFF64748B);

  // Colores semánticos de estado
  static const Color verde = Color(0xFF15803D);
  static const Color verdePastel = Color(0xFFDCFCE7);
  static const Color azulEstado = Color(0xFF1D4ED8);
  static const Color rojo = Color(0xFFDC2626);
  static const Color rojoOscuro = Color(0xFFB3261E);
  static const Color rojoPastel = Color(0xFFFEE2E2);
  static const Color gris = Color(0xFF475569);
  static const Color grisPastel = Color(0xFFF1F5F9);

  static const double radioTarjeta = 16;
  static const double anchoMaximoContenido = 1440;

  static TipoPantallaAdmin tipoPorAncho(double ancho) {
    if (ancho >= 1024) return TipoPantallaAdmin.escritorio;
    if (ancho >= 600) return TipoPantallaAdmin.tablet;
    return TipoPantallaAdmin.movil;
  }

  static EdgeInsets paddingPagina(double ancho) {
    if (ancho >= 1024) return const EdgeInsets.all(24);
    if (ancho >= 600) return const EdgeInsets.all(20);
    return const EdgeInsets.all(14);
  }
}

/// Tarjeta blanca moderna con bordes redondeados y sombra discreta.
class TarjetaAdmin extends StatelessWidget {
  const TarjetaAdmin({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.color = EstilosAdmin.tarjeta,
    this.colorBorde = EstilosAdmin.bordeSuave,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color colorBorde;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(EstilosAdmin.radioTarjeta),
        border: Border.all(color: colorBorde),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A101D3A),
            blurRadius: 12,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Encabezado de bloque interno del panel administrativo.
class TituloBloqueAdmin extends StatelessWidget {
  const TituloBloqueAdmin({
    super.key,
    required this.titulo,
    this.subtitulo,
    this.accion,
  });

  final String titulo;
  final String? subtitulo;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                titulo,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: EstilosAdmin.azulMarino,
                ),
              ),
              if (subtitulo != null && subtitulo!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitulo!,
                  style: const TextStyle(
                    fontSize: 13,
                    color: EstilosAdmin.textoSecundario,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (accion != null) ...[const SizedBox(width: 8), accion!],
      ],
    );
  }
}

/// Estado de error recuperable con botón Reintentar.
class MensajeConReintentoAdmin extends StatelessWidget {
  const MensajeConReintentoAdmin({
    super.key,
    required this.mensaje,
    required this.alReintentar,
  });

  final String mensaje;
  final VoidCallback alReintentar;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: TarjetaAdmin(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: const BoxDecoration(
                    color: EstilosAdmin.rojoPastel,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.cloud_off_outlined,
                    color: EstilosAdmin.rojo,
                    size: 28,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  mensaje,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: EstilosAdmin.textoPrincipal),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: alReintentar,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Reintentar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Estado vacío claro y uniforme.
class EstadoVacioAdmin extends StatelessWidget {
  const EstadoVacioAdmin({
    super.key,
    required this.icono,
    required this.titulo,
    this.descripcion,
  });

  final IconData icono;
  final String titulo;
  final String? descripcion;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: const BoxDecoration(
                color: EstilosAdmin.turquesaPastel,
                shape: BoxShape.circle,
              ),
              child: Icon(icono, size: 30, color: EstilosAdmin.turquesa),
            ),
            const SizedBox(height: 12),
            Text(
              titulo,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: EstilosAdmin.azulMarino,
              ),
            ),
            if (descripcion != null && descripcion!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                descripcion!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: EstilosAdmin.textoSecundario,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Utilidades compartidas de formato
// -----------------------------------------------------------------------------

DateTime? leerFechaAdmin(Object? valor) {
  if (valor == null) return null;
  if (valor is Timestamp) return valor.toDate();
  return DateTime.tryParse(valor.toString());
}

String formatoFechaAdmin(Object? valor) {
  final fecha = leerFechaAdmin(valor)?.toLocal();
  if (fecha == null) return '';

  String dos(int n) => n.toString().padLeft(2, '0');
  return '${dos(fecha.day)}/${dos(fecha.month)}/${fecha.year} '
      '${dos(fecha.hour)}:${dos(fecha.minute)}';
}

String mensajeErrorAdmin(Object error) {
  final texto = error.toString().replaceFirst('Exception: ', '').trim();
  return texto.isEmpty ? 'No se pudo completar la acción.' : texto;
}

String nombreUsuarioAdmin(Map<String, dynamic> usuario) {
  final nombre = '${usuario['nombre'] ?? ''}'.trim();
  return nombre.isEmpty ? 'Sin nombre' : nombre;
}

String? textoSuspensionAdmin(Map<String, dynamic> usuario) {
  if (!RepositorioAdmin.estaSuspendido(usuario)) return null;

  final hasta = RepositorioAdmin.suspendidoHasta(usuario);
  return hasta == null
      ? 'Suspendido · indefinido'
      : 'Suspendido hasta ${formatoFechaAdmin(hasta)}';
}

String formatoDolaresAdmin(Object? centavos) {
  return RepositorioBilletera.dolares(centavos);
}

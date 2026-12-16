import 'package:flutter/material.dart';

import '../../datos/repositorio_admin.dart';
import '../componentes/estilos_admin.dart';
import '../componentes/etiqueta_estado.dart';
import '../componentes/tarjeta_estadistica.dart';

/// Sección Dashboard del panel administrativo:
/// A. Indicadores principales
/// B. Estado de usuarios
/// C. Estado de solicitudes
/// D. Resumen financiero
/// E. Gráfico de comisiones mensuales (6 meses)
class SeccionResumen extends StatefulWidget {
  const SeccionResumen({super.key, required this.repo});

  final RepositorioAdmin repo;

  @override
  State<SeccionResumen> createState() => EstadoSeccionResumen();
}

class EstadoSeccionResumen extends State<SeccionResumen> {
  late Future<int> _usuarios;
  late Future<int> _proveedoresVerificados;
  late Future<int> _porVerificar;
  late Future<int> _suspendidos;
  late Future<int> _administradores;
  late Future<int> _solicitudes;
  late Future<int> _publicadas;
  late Future<int> _enProceso;
  late Future<int> _completadas;
  late Future<int> _canceladas;
  late Future<Map<String, dynamic>> _estadisticas;
  String? _errorServidor;

  static const _nombresMes = [
    'Ene',
    'Feb',
    'Mar',
    'Abr',
    'May',
    'Jun',
    'Jul',
    'Ago',
    'Sep',
    'Oct',
    'Nov',
    'Dic',
  ];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  void _cargar() {
    _errorServidor = null;
    _usuarios = widget.repo.contar('usuarios');
    _proveedoresVerificados = widget.repo.contar(
      'usuarios',
      campo: 'estadoProveedor',
      valor: 'aprobado',
    );
    _porVerificar = widget.repo
        .solicitudesProveedor()
        .then((lista) => lista.length)
        .catchError((Object error) {
          if (mounted) {
            setState(() => _errorServidor = mensajeErrorAdmin(error));
          }
          throw error;
        });
    _suspendidos = widget.repo.contar(
      'usuarios',
      campo: 'suspendido',
      valor: true,
    );
    _administradores = widget.repo.contar(
      'usuarios',
      campo: 'esAdmin',
      valor: true,
    );
    _solicitudes = widget.repo.contar('solicitudes');
    _publicadas = widget.repo.contar(
      'solicitudes',
      campo: 'estado',
      valor: 'Publicada',
    );
    _enProceso = widget.repo.contar(
      'solicitudes',
      campo: 'estado',
      valor: 'En Proceso',
    );
    _completadas = widget.repo.contar(
      'solicitudes',
      campo: 'estado',
      valor: 'Completada',
    );
    _canceladas = widget.repo.contar(
      'solicitudes',
      campo: 'estado',
      valor: 'Cancelada',
    );
    _estadisticas = widget.repo.estadisticas();
  }

  void recargar() {
    setState(() {
      _cargar();
    });
  }

  String _mes(String clave) {
    final partes = clave.split('-');
    final numero = partes.length == 2 ? int.tryParse(partes[1]) : null;
    if (numero == null || numero < 1 || numero > 12) return clave;
    return '${_nombresMes[numero - 1]} ${partes[0].substring(2)}';
  }

  Widget _bloqueEstado({
    required String titulo,
    required String subtitulo,
    required List<Widget> filas,
  }) {
    return TarjetaAdmin(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TituloBloqueAdmin(titulo: titulo, subtitulo: subtitulo),
          const SizedBox(height: 14),
          for (var i = 0; i < filas.length; i++) ...[
            if (i > 0)
              const Divider(height: 18, color: EstilosAdmin.bordeSuave),
            filas[i],
          ],
        ],
      ),
    );
  }

  Widget _filaContador({
    required String etiqueta,
    required Future<int> futuro,
    required IconData icono,
    required Color colorIcono,
    required Color colorFondo,
  }) {
    return FutureBuilder<int>(
      future: futuro,
      builder: (context, instantanea) {
        final valor = instantanea.hasError
            ? '—'
            : instantanea.hasData
            ? '${instantanea.data}'
            : '…';

        return Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: colorFondo,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icono, size: 18, color: colorIcono),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                etiqueta,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: EstilosAdmin.textoPrincipal,
                ),
              ),
            ),
            Text(
              valor,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: EstilosAdmin.azulMarino,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _seccionFinanzas(double ancho) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _estadisticas,
      builder: (context, instantanea) {
        if (instantanea.connectionState != ConnectionState.done) {
          return const TarjetaAdmin(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        if (instantanea.hasError || instantanea.data == null) {
          return MensajeConReintentoAdmin(
            mensaje: 'No se pudieron cargar las estadísticas financieras.',
            alReintentar: () => setState(
              () => _estadisticas = widget.repo.estadisticas(),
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
        final maximo = porMes.fold<num>(1, (acumulado, m) {
          final valor = (m['comisionesCentavos'] as num?) ?? 0;
          return valor > acumulado ? valor : acumulado;
        });

        final esMovil = ancho < 640;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TituloBloqueAdmin(
              titulo: 'Resumen financiero',
              subtitulo:
                  'Comisión vigente: ${datos['comisionPorcentaje'] ?? 13}%',
              accion: EtiquetaEstado.pendiente(
                'Comisión ${datos['comisionPorcentaje'] ?? 13}%',
                icono: Icons.percent_rounded,
              ),
            ),
            const SizedBox(height: 12),
            CuadriculaResponsiveAdmin(
              columnasEscritorio: 5,
              columnasTablet: 3,
              columnasMovil: 2,
              hijos: [
                TarjetaEstadistica(
                  titulo: 'Comisiones cobradas',
                  valor: formatoDolaresAdmin(
                    totales['comisionesCobradasCentavos'],
                  ),
                  icono: Icons.savings_outlined,
                  colorIcono: EstilosAdmin.naranja,
                  colorFondoIcono: EstilosAdmin.naranjaPastel,
                  colorBorde: EstilosAdmin.naranja.withValues(alpha: 0.35),
                  descripcion: 'Ingresos por servicios completados',
                ),
                TarjetaEstadistica(
                  titulo: 'Recargas (${totales['cantidadRecargas'] ?? 0})',
                  valor: formatoDolaresAdmin(totales['recargasCentavos']),
                  icono: Icons.add_card_rounded,
                  colorIcono: EstilosAdmin.turquesa,
                  colorFondoIcono: EstilosAdmin.turquesaPastel,
                  descripcion: 'Total recargado por prestadores',
                ),
                TarjetaEstadistica(
                  titulo: 'Saldo de prestadores',
                  valor: formatoDolaresAdmin(totales['saldoDisponibleCentavos']),
                  icono: Icons.account_balance_wallet_outlined,
                  colorIcono: EstilosAdmin.verde,
                  colorFondoIcono: EstilosAdmin.verdePastel,
                  descripcion: 'Disponible en billeteras',
                ),
                TarjetaEstadistica(
                  titulo: 'Retenido en servicios',
                  valor: formatoDolaresAdmin(totales['saldoRetenidoCentavos']),
                  icono: Icons.lock_clock_outlined,
                  colorIcono: EstilosAdmin.azulEstado,
                  colorFondoIcono: EstilosAdmin.azulPastel,
                  descripcion: 'En servicios activos',
                ),
                TarjetaEstadistica(
                  titulo: 'Valor de servicios completados',
                  valor: formatoDolaresAdmin(
                    totales['valorServiciosCompletadosCentavos'],
                  ),
                  icono: Icons.handshake_outlined,
                  colorIcono: EstilosAdmin.turquesaOscuro,
                  colorFondoIcono: EstilosAdmin.turquesaPastel,
                  descripcion: 'Volumen bruto completado',
                ),
              ],
            ),
            const SizedBox(height: 18),
            TarjetaAdmin(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const TituloBloqueAdmin(
                    titulo: 'Comisiones cobradas por mes',
                    subtitulo: 'Últimos 6 meses registrados',
                  ),
                  const SizedBox(height: 14),
                  if (porMes.isEmpty)
                    const Text(
                      'Sin datos mensuales registrados todavía.',
                      style: TextStyle(color: EstilosAdmin.textoSecundario),
                    )
                  else
                    for (final m in porMes) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: esMovil
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        _mes('${m['mes']}'),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: EstilosAdmin.azulMarino,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '${formatoDolaresAdmin(m['comisionesCentavos'])} · '
                                          '${m['serviciosCompletados'] ?? 0} serv.',
                                          textAlign: TextAlign.end,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: EstilosAdmin.textoSecundario,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: LinearProgressIndicator(
                                      value: (((m['comisionesCentavos']
                                                      as num?) ??
                                                  0) /
                                              maximo)
                                          .toDouble()
                                          .clamp(0.0, 1.0),
                                      minHeight: 12,
                                      backgroundColor: EstilosAdmin.grisPastel,
                                      color: EstilosAdmin.turquesa,
                                    ),
                                  ),
                                ],
                              )
                            : Row(
                                children: [
                                  SizedBox(
                                    width: 68,
                                    child: Text(
                                      _mes('${m['mes']}'),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: EstilosAdmin.azulMarino,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: LinearProgressIndicator(
                                        value: (((m['comisionesCentavos']
                                                        as num?) ??
                                                    0) /
                                                maximo)
                                            .toDouble()
                                            .clamp(0.0, 1.0),
                                        minHeight: 14,
                                        backgroundColor:
                                            EstilosAdmin.grisPastel,
                                        color: EstilosAdmin.turquesa,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  SizedBox(
                                    width: 200,
                                    child: Text(
                                      '${formatoDolaresAdmin(m['comisionesCentavos'])} · '
                                      '${m['serviciosCompletados'] ?? 0} servicio(s)',
                                      textAlign: TextAlign.end,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: EstilosAdmin.textoPrincipal,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, restricciones) {
        final ancho = restricciones.maxWidth;
        final esEscritorio = ancho >= 920;

        final bloqueUsuarios = _bloqueEstado(
          titulo: 'Estado de usuarios',
          subtitulo: 'Verificación, moderación y permisos',
          filas: [
            _filaContador(
              etiqueta: 'Pendientes de verificación',
              futuro: _porVerificar,
              icono: Icons.verified_user_outlined,
              colorIcono: EstilosAdmin.naranja,
              colorFondo: EstilosAdmin.naranjaPastel,
            ),
            _filaContador(
              etiqueta: 'Suspendidos',
              futuro: _suspendidos,
              icono: Icons.block_rounded,
              colorIcono: EstilosAdmin.rojo,
              colorFondo: EstilosAdmin.rojoPastel,
            ),
            _filaContador(
              etiqueta: 'Administradores',
              futuro: _administradores,
              icono: Icons.admin_panel_settings_outlined,
              colorIcono: EstilosAdmin.azulEstado,
              colorFondo: EstilosAdmin.azulPastel,
            ),
          ],
        );

        final bloqueSolicitudes = _bloqueEstado(
          titulo: 'Estado de solicitudes',
          subtitulo: 'Distribución operativa actual',
          filas: [
            _filaContador(
              etiqueta: 'Publicadas',
              futuro: _publicadas,
              icono: Icons.campaign_outlined,
              colorIcono: EstilosAdmin.turquesa,
              colorFondo: EstilosAdmin.turquesaPastel,
            ),
            _filaContador(
              etiqueta: 'En proceso',
              futuro: _enProceso,
              icono: Icons.engineering_outlined,
              colorIcono: EstilosAdmin.azulEstado,
              colorFondo: EstilosAdmin.azulPastel,
            ),
            _filaContador(
              etiqueta: 'Canceladas',
              futuro: _canceladas,
              icono: Icons.cancel_outlined,
              colorIcono: EstilosAdmin.rojo,
              colorFondo: EstilosAdmin.rojoPastel,
            ),
          ],
        );

        return RefreshIndicator(
          onRefresh: () async => recargar(),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EstilosAdmin.paddingPagina(ancho),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_errorServidor != null) ...[
                  TarjetaAdmin(
                    color: EstilosAdmin.rojoPastel,
                    colorBorde: EstilosAdmin.rojo.withValues(alpha: 0.3),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Icon(
                          Icons.cloud_off_outlined,
                          color: EstilosAdmin.rojo,
                        ),
                        Text(
                          _errorServidor!,
                          style: const TextStyle(
                            color: EstilosAdmin.rojo,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: recargar,
                          icon: const Icon(Icons.refresh, size: 18),
                          label: const Text('Reintentar'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                // A. Indicadores principales
                const TituloBloqueAdmin(
                  titulo: 'Indicadores principales',
                  subtitulo: 'Panorama general de la comunidad Helpi',
                ),
                const SizedBox(height: 12),
                CuadriculaResponsiveAdmin(
                  columnasEscritorio: 4,
                  columnasTablet: 2,
                  columnasMovil: 2,
                  hijos: [
                    TarjetaEstadisticaFutura(
                      titulo: 'Total de usuarios',
                      futuro: _usuarios,
                      icono: Icons.people_outline_rounded,
                      colorIcono: EstilosAdmin.turquesa,
                      colorFondoIcono: EstilosAdmin.turquesaPastel,
                      descripcion: 'Cuentas registradas',
                      destacada: true,
                    ),
                    TarjetaEstadisticaFutura(
                      titulo: 'Prestadores verificados',
                      futuro: _proveedoresVerificados,
                      icono: Icons.volunteer_activism_outlined,
                      colorIcono: EstilosAdmin.verde,
                      colorFondoIcono: EstilosAdmin.verdePastel,
                      descripcion: 'Aprobados para trabajar',
                      destacada: true,
                    ),
                    TarjetaEstadisticaFutura(
                      titulo: 'Total de solicitudes',
                      futuro: _solicitudes,
                      icono: Icons.list_alt_rounded,
                      colorIcono: EstilosAdmin.azulEstado,
                      colorFondoIcono: EstilosAdmin.azulPastel,
                      descripcion: 'Histórico de publicaciones',
                      destacada: true,
                    ),
                    TarjetaEstadisticaFutura(
                      titulo: 'Servicios completados',
                      futuro: _completadas,
                      icono: Icons.verified_outlined,
                      colorIcono: EstilosAdmin.turquesaOscuro,
                      colorFondoIcono: EstilosAdmin.turquesaPastel,
                      descripcion: 'Finalizados con confirmación',
                      destacada: true,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                // B. Estado de usuarios y C. Estado de solicitudes
                if (esEscritorio)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: bloqueUsuarios),
                      const SizedBox(width: 16),
                      Expanded(child: bloqueSolicitudes),
                    ],
                  )
                else ...[
                  bloqueUsuarios,
                  const SizedBox(height: 14),
                  bloqueSolicitudes,
                ],
                const SizedBox(height: 22),
                // D. Resumen financiero y E. Gráfico de comisiones
                _seccionFinanzas(ancho),
              ],
            ),
          ),
        );
      },
    );
  }
}

import 'package:flutter/material.dart';

import 'estilos_admin.dart';

/// Tarjeta KPI administrativa con icono en contenedor pastel, valor destacado y descripción opcional.
class TarjetaEstadistica extends StatelessWidget {
  const TarjetaEstadistica({
    super.key,
    required this.titulo,
    required this.valor,
    required this.icono,
    this.descripcion,
    this.colorIcono = EstilosAdmin.turquesa,
    this.colorFondoIcono = EstilosAdmin.turquesaPastel,
    this.colorBorde = EstilosAdmin.bordeSuave,
    this.destacada = false,
  });

  final String titulo;
  final String valor;
  final IconData icono;
  final String? descripcion;
  final Color colorIcono;
  final Color colorFondoIcono;
  final Color colorBorde;
  final bool destacada;

  @override
  Widget build(BuildContext context) {
    return TarjetaAdmin(
      colorBorde: colorBorde,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: colorFondoIcono,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icono, color: colorIcono, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  titulo,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: EstilosAdmin.textoSecundario,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              valor,
              style: TextStyle(
                fontSize: destacada ? 26 : 22,
                fontWeight: FontWeight.w800,
                color: EstilosAdmin.azulMarino,
              ),
            ),
          ),
          if (descripcion != null && descripcion!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              descripcion!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: EstilosAdmin.textoSecundario,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Versión reactiva a un `Future<int>` para los indicadores del Dashboard.
class TarjetaEstadisticaFutura extends StatelessWidget {
  const TarjetaEstadisticaFutura({
    super.key,
    required this.titulo,
    required this.futuro,
    required this.icono,
    this.descripcion,
    this.colorIcono = EstilosAdmin.turquesa,
    this.colorFondoIcono = EstilosAdmin.turquesaPastel,
    this.destacada = false,
  });

  final String titulo;
  final Future<int> futuro;
  final IconData icono;
  final String? descripcion;
  final Color colorIcono;
  final Color colorFondoIcono;
  final bool destacada;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<int>(
      future: futuro,
      builder: (context, instantanea) {
        final valor = instantanea.hasError
            ? '—'
            : instantanea.hasData
            ? '${instantanea.data}'
            : '…';

        return TarjetaEstadistica(
          titulo: titulo,
          valor: valor,
          icono: icono,
          descripcion: descripcion,
          colorIcono: colorIcono,
          colorFondoIcono: colorFondoIcono,
          destacada: destacada,
        );
      },
    );
  }
}

/// Cuadrícula adaptable sin desbordamientos basada en `LayoutBuilder`.
class CuadriculaResponsiveAdmin extends StatelessWidget {
  const CuadriculaResponsiveAdmin({
    super.key,
    required this.hijos,
    this.columnasEscritorio = 4,
    this.columnasTablet = 2,
    this.columnasMovil = 2,
    this.espaciado = 14,
  });

  final List<Widget> hijos;
  final int columnasEscritorio;
  final int columnasTablet;
  final int columnasMovil;
  final double espaciado;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, restricciones) {
        final ancho = restricciones.maxWidth;
        int columnas;
        if (ancho >= 1024) {
          columnas = columnasEscritorio;
        } else if (ancho >= 600) {
          columnas = columnasTablet;
        } else if (ancho < 340) {
          columnas = 1;
        } else {
          columnas = columnasMovil;
        }

        final anchoItem =
            ((ancho - (espaciado * (columnas - 1))) / columnas).clamp(
              140.0,
              double.infinity,
            );

        return Wrap(
          spacing: espaciado,
          runSpacing: espaciado,
          children: [
            for (final hijo in hijos) SizedBox(width: anchoItem, child: hijo),
          ],
        );
      },
    );
  }
}

'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const {
  ServicioHelpi,
  ErrorHelpi,
  distanciaKm,
  estaDisponibleParaTrabajar,
} = require('../src/dominio');
const { AlmacenFirestore } = require('../src/almacen_firestore');
const { AlmacenEnMemoria } = require('./almacen_memoria_prueba');

async function crearEscenarioPrestador() {
  const almacen = new AlmacenEnMemoria();
  let instanteMs = Date.parse('2026-11-10T12:00:00.000Z');
  const servicio = new ServicioHelpi(almacen, () => new Date(instanteMs));

  const terminosAceptados = {
    documentoId: 'terminos_condiciones_helpi',
    versionTerminos: 'v1.0',
    avisoPrivacidadId: 'aviso_privacidad_helpi',
    versionPrivacidad: 'v1.0',
    fechaAceptacion: new Date(instanteMs).toISOString(),
  };

  const uidSolicitante = 'sol_cliente_1';
  const uidPrestador = 'prest_disponible_1';
  const uidPrestadorNoDisp = 'prest_nodisp_2';
  const uidPrestadorLegacy = 'prest_legacy_3';

  await almacen.set(`usuarios/${uidSolicitante}`, {
    uid: uidSolicitante,
    nombre: 'Laura Solicitante',
    rol: 'solicitante',
    ciudad: 'Riobamba',
    perfilCompleto: true,
    suspendido: false,
    terminosAceptados,
  });

  const prefsCercanas = {
    habilitadas: true,
    latitud: -1.6636,
    longitud: -78.6546,
    radioKm: 5,
    ultimaActualizacion: new Date(instanteMs).toISOString(),
  };

  await almacen.set(`usuarios/${uidPrestador}`, {
    uid: uidPrestador,
    nombre: 'Mateo Prestador',
    rol: 'prestador',
    estadoProveedor: 'aprobado',
    ciudad: 'Riobamba',
    disponibilidad: 'Lunes a viernes 08:00 a 18:00',
    disponibleParaTrabajar: true,
    categorias: ['Reparaciones', 'Tutorías'],
    avisosCercanosActivos: true,
    preferenciasNotificaciones: prefsCercanas,
    perfilCompleto: true,
    suspendido: false,
    terminosAceptados,
  });

  await almacen.set(`usuarios/${uidPrestadorNoDisp}`, {
    uid: uidPrestadorNoDisp,
    nombre: 'Sofía No Disponible',
    rol: 'prestador',
    estadoProveedor: 'aprobado',
    ciudad: 'Riobamba',
    disponibilidad: 'Fines de semana',
    disponibleParaTrabajar: false,
    categorias: ['Reparaciones', 'Tutorías'],
    avisosCercanosActivos: true,
    preferenciasNotificaciones: prefsCercanas,
    perfilCompleto: true,
    suspendido: false,
    terminosAceptados,
  });

  // Usuario existente sin campo `disponibleParaTrabajar`
  await almacen.set(`usuarios/${uidPrestadorLegacy}`, {
    uid: uidPrestadorLegacy,
    nombre: 'Diego Legacy',
    rol: 'prestador',
    estadoProveedor: 'aprobado',
    ciudad: 'Riobamba',
    disponibilidad: 'Tardes',
    categorias: ['Reparaciones'],
    avisosCercanosActivos: true,
    preferenciasNotificaciones: prefsCercanas,
    perfilCompleto: true,
    suspendido: false,
    terminosAceptados,
  });

  for (const uid of [uidPrestador, uidPrestadorNoDisp, uidPrestadorLegacy]) {
    await almacen.set(`billeteras/${uid}`, {
      uid,
      disponibleCentavos: 100000,
      retenidoCentavos: 0,
      totalRecargadoCentavos: 100000,
      totalComisionesCentavos: 0,
    });
  }

  return {
    almacen,
    servicio,
    avanzarMs: (ms) => {
      instanteMs += ms;
    },
    uidSolicitante,
    uidPrestador,
    uidPrestadorNoDisp,
    uidPrestadorLegacy,
  };
}

test('Radio geográfico: incluye dentro del radio, incluye límite exacto y excluye fuera del radio', async () => {
  const { almacen, servicio, uidSolicitante, uidPrestador } =
    await crearEscenarioPrestador();

  const origen = { latitud: -1.6636, longitud: -78.6546 };

  // Punto cercano (~1.1 km al norte)
  const puntoDentro = { latitud: -1.6536, longitud: -78.6546 };
  // Punto intermedio (~5.56 km al norte)
  const puntoLimite = { latitud: -1.6136, longitud: -78.6546 };
  // Punto lejano (~15 km al norte)
  const puntoFuera = { latitud: -1.5286, longitud: -78.6546 };

  const radioExacto = distanciaKm(origen, puntoLimite);
  assert.ok(distanciaKm(origen, puntoDentro) < radioExacto);
  assert.ok(distanciaKm(origen, puntoFuera) > radioExacto);

  const crearEnPunto = async (id, titulo, ubicacion) => {
    await almacen.set(`solicitudes/${id}`, {
      id,
      titulo,
      tituloNormalizado: titulo.toLowerCase(),
      descripcion: 'Descripción de prueba suficientemente larga para validar.',
      categoria: 'Reparaciones',
      ciudad: 'Riobamba',
      ciudadNormalizada: 'riobamba',
      sector: 'Centro',
      horario: '10:00 a 12:00',
      fechaServicio: '2026-11-20T10:00:00.000Z',
      montoCentavos: 2000,
      ubicacion,
      solicitanteUid: uidSolicitante,
      prestadorUid: null,
      estado: 'Publicada',
      creada: '2026-11-10T12:05:00.000Z',
      version: 1,
    });
  };

  await crearEnPunto('sol_dentro', 'Reparación dentro del radio', puntoDentro);
  await crearEnPunto('sol_limite', 'Reparación en el límite exacto', puntoLimite);
  await crearEnPunto('sol_fuera', 'Reparación fuera del radio', puntoFuera);

  const res = await servicio.listar(uidPrestador, {
    ciudad: 'Riobamba',
    latitud: String(origen.latitud),
    longitud: String(origen.longitud),
    radio: String(radioExacto),
    orden: 'cercanas',
  });

  assert.deepEqual(
    res.datos.map((s) => s.id),
    ['sol_dentro', 'sol_limite'],
  );
  assert.equal(res.datos[1].distanciaKm, radioExacto);
});

test('Validación de compatibilidad: rechaza orden cercanas sin coordenadas y coordenadas incompletas', async () => {
  const { servicio, uidPrestador } = await crearEscenarioPrestador();

  await assert.rejects(
    async () =>
      servicio.listar(uidPrestador, {
        ciudad: 'Riobamba',
        orden: 'cercanas',
      }),
    (err) => err instanceof ErrorHelpi && err.estado === 400,
  );

  await assert.rejects(
    async () =>
      servicio.listar(uidPrestador, {
        ciudad: 'Riobamba',
        latitud: '-1.6636',
      }),
    (err) => err instanceof ErrorHelpi && err.estado === 400,
  );
});

test('Ordenamiento y paginación estable sin duplicados ni omisiones en todos los criterios (incluyendo empates)', async () => {
  const { almacen, servicio, uidSolicitante, uidPrestador } =
    await crearEscenarioPrestador();

  const origen = { latitud: -1.6636, longitud: -78.6546 };

  // 5 solicitudes con empates deliberados en fecha de creación, monto, fechaServicio y distancia
  const registros = [
    {
      id: 'sol_01',
      titulo: 'Reparación Alpha',
      creada: '2026-11-10T12:01:00.000Z',
      fechaServicio: '2026-11-20T10:00:00.000Z',
      montoCentavos: 2000,
      ubicacion: { latitud: -1.6636, longitud: -78.6546 }, // 0 km
    },
    {
      id: 'sol_02',
      titulo: 'Reparación Beta',
      creada: '2026-11-10T12:01:00.000Z', // empate creada con sol_01
      fechaServicio: '2026-11-18T09:00:00.000Z',
      montoCentavos: 3500,
      ubicacion: { latitud: -1.6536, longitud: -78.6546 }, // ~1.11 km
    },
    {
      id: 'sol_03',
      titulo: 'Reparación Gamma',
      creada: '2026-11-10T12:03:00.000Z',
      fechaServicio: '2026-11-18T09:00:00.000Z', // empate fechaServicio con sol_02
      montoCentavos: 2000, // empate monto con sol_01
      ubicacion: { latitud: -1.6536, longitud: -78.6546 }, // empate distancia con sol_02
    },
    {
      id: 'sol_04',
      titulo: 'Reparación Delta',
      creada: '2026-11-10T12:04:00.000Z',
      fechaServicio: '2026-11-25T15:00:00.000Z',
      montoCentavos: 1000,
      ubicacion: { latitud: -1.6436, longitud: -78.6546 }, // ~2.22 km
    },
    {
      id: 'sol_05',
      titulo: 'Reparación Epsilon',
      creada: '2026-11-10T12:02:00.000Z',
      fechaServicio: '2026-11-19T12:00:00.000Z',
      montoCentavos: 3500, // empate monto con sol_02
      ubicacion: { latitud: -1.6636, longitud: -78.6546 }, // empate distancia 0 km con sol_01
    },
  ];

  for (const r of registros) {
    await almacen.set(`solicitudes/${r.id}`, {
      ...r,
      tituloNormalizado: r.titulo.toLowerCase(),
      descripcion: 'Descripción válida para pruebas de ordenamiento y paginación.',
      categoria: 'Reparaciones',
      ciudad: 'Riobamba',
      ciudadNormalizada: 'riobamba',
      sector: 'Centro',
      horario: '09:00 a 11:00',
      solicitanteUid: uidSolicitante,
      prestadorUid: null,
      estado: 'Publicada',
      version: 1,
    });
  }

  async function paginarTodo(orden) {
    const acumulados = [];
    let cursor = null;
    let vueltas = 0;

    while (vueltas < 10) {
      vueltas += 1;
      const pagina = await servicio.listar(uidPrestador, {
        ciudad: 'Riobamba',
        latitud: String(origen.latitud),
        longitud: String(origen.longitud),
        radio: '10',
        orden,
        limite: '2',
        ...(cursor ? { cursor } : {}),
      });

      acumulados.push(...pagina.datos.map((s) => s.id));
      cursor = pagina.siguienteCursor;
      if (!cursor) break;
    }

    // Sin duplicados ni omisiones
    assert.equal(acumulados.length, 5, `Orden ${orden} debe devolver los 5 registros`);
    assert.equal(new Set(acumulados).size, 5, `Orden ${orden} no debe tener duplicados`);
    return acumulados;
  }

  assert.deepEqual(await paginarTodo('recientes'), [
    'sol_04',
    'sol_03',
    'sol_05',
    'sol_02',
    'sol_01',
  ]);

  assert.deepEqual(await paginarTodo('cercanas'), [
    'sol_01',
    'sol_05',
    'sol_02',
    'sol_03',
    'sol_04',
  ]);

  assert.deepEqual(await paginarTodo('mayor_monto'), [
    'sol_05',
    'sol_02',
    'sol_03',
    'sol_01',
    'sol_04',
  ]);

  assert.deepEqual(await paginarTodo('menor_monto'), [
    'sol_04',
    'sol_01',
    'sol_03',
    'sol_02',
    'sol_05',
  ]);

  assert.deepEqual(await paginarTodo('fecha_servicio'), [
    'sol_02',
    'sol_03',
    'sol_05',
    'sol_01',
    'sol_04',
  ]);
});

test('Combinación de categoría, búsqueda por prefijo y radio antes de ordenar y paginar', async () => {
  const { almacen, servicio, uidSolicitante, uidPrestador } =
    await crearEscenarioPrestador();

  const origen = { latitud: -1.6636, longitud: -78.6546 };

  const crear = async (id, { titulo, categoria, montoCentavos, ubicacion }) => {
    await almacen.set(`solicitudes/${id}`, {
      id,
      titulo,
      tituloNormalizado: titulo
        .normalize('NFD')
        .replace(/[\u0300-\u036f]/g, '')
        .toLowerCase(),
      descripcion: 'Descripción de servicio para prueba de filtros combinados.',
      categoria,
      ciudad: 'Riobamba',
      ciudadNormalizada: 'riobamba',
      sector: 'Centro',
      horario: '14:00 a 16:00',
      fechaServicio: '2026-11-22T14:00:00.000Z',
      montoCentavos,
      ubicacion,
      solicitanteUid: uidSolicitante,
      prestadorUid: null,
      estado: 'Publicada',
      creada: '2026-11-10T12:10:00.000Z',
      version: 1,
    });
  };

  await crear('match_1', {
    titulo: 'Tutoría de Física',
    categoria: 'Tutorías',
    montoCentavos: 2500,
    ubicacion: { latitud: -1.6600, longitud: -78.6546 }, // < 2 km
  });
  await crear('match_2', {
    titulo: 'Tutoría de Cálculo',
    categoria: 'Tutorías',
    montoCentavos: 4000,
    ubicacion: { latitud: -1.6580, longitud: -78.6546 }, // < 2 km
  });
  await crear('fuera_radio', {
    titulo: 'Tutoría de Química',
    categoria: 'Tutorías',
    montoCentavos: 5000,
    ubicacion: { latitud: -1.5500, longitud: -78.6546 }, // > 12 km
  });
  await crear('otra_categoria', {
    titulo: 'Tutoría en Reparaciones',
    categoria: 'Reparaciones',
    montoCentavos: 3000,
    ubicacion: { latitud: -1.6636, longitud: -78.6546 },
  });

  const pag1 = await servicio.listar(uidPrestador, {
    ciudad: 'Riobamba',
    categoria: 'Tutorías',
    busqueda: 'tutoria',
    latitud: String(origen.latitud),
    longitud: String(origen.longitud),
    radio: '2',
    orden: 'mayor_monto',
    limite: '1',
  });

  assert.deepEqual(
    pag1.datos.map((s) => s.id),
    ['match_2'],
  );
  assert.ok(pag1.siguienteCursor);

  const pag2 = await servicio.listar(uidPrestador, {
    ciudad: 'Riobamba',
    categoria: 'Tutorías',
    busqueda: 'tutoria',
    latitud: String(origen.latitud),
    longitud: String(origen.longitud),
    radio: '2',
    orden: 'mayor_monto',
    limite: '1',
    cursor: pag1.siguienteCursor,
  });

  assert.deepEqual(
    pag2.datos.map((s) => s.id),
    ['match_1'],
  );
  assert.equal(pag2.siguienteCursor, null);
});

test('Disponibilidad del prestador: persistencia, rechazo de aceptación estando no disponible, gestión de servicios activos y exclusión de avisos de nuevos trabajos', async () => {
  const {
    almacen,
    servicio,
    uidSolicitante,
    uidPrestador,
    uidPrestadorNoDisp,
    uidPrestadorLegacy,
  } = await crearEscenarioPrestador();

  // 1. Compatibilidad con usuario existente sin campo `disponibleParaTrabajar`
  const perfilLegacy = await almacen.get(`usuarios/${uidPrestadorLegacy}`);
  assert.equal(perfilLegacy.disponibleParaTrabajar, undefined);
  assert.equal(estaDisponibleParaTrabajar(perfilLegacy), true);

  // 2. Publicar una nueva solicitud dispara avisos solo a prestadores disponibles y legacy (NO a uidPrestadorNoDisp)
  const solNueva = await servicio.crear(uidSolicitante, {
    titulo: 'Reparación de cerradura principal',
    descripcion: 'Cambio de cilindro y ajuste de bisagra en puerta principal.',
    categoria: 'Reparaciones',
    ciudad: 'Riobamba',
    sector: 'Centro',
    horario: '10:00 a 12:00',
    fechaServicio: '2026-11-20T10:00:00.000Z',
    montoCentavos: 3000,
    ubicacion: { latitud: -1.6636, longitud: -78.6546 },
  });

  // Esperar microtask del aviso en segundo plano
  await new Promise((resolve) => setTimeout(resolve, 25));

  const notifsDisp = await servicio.listarNotificaciones(uidPrestador);
  const notifsNoDisp = await servicio.listarNotificaciones(uidPrestadorNoDisp);
  const notifsLegacy = await servicio.listarNotificaciones(uidPrestadorLegacy);

  assert.ok(
    notifsDisp.datos.some(
      (n) => n.tipo === 'nueva_solicitud_zona' && n.solicitudId === solNueva.id,
    ),
    'Prestador disponible debe recibir aviso de nueva solicitud',
  );
  assert.ok(
    notifsLegacy.datos.some(
      (n) => n.tipo === 'nueva_solicitud_zona' && n.solicitudId === solNueva.id,
    ),
    'Prestador existente sin campo debe recibir aviso por compatibilidad',
  );
  assert.equal(
    notifsNoDisp.datos.some((n) => n.tipo === 'nueva_solicitud_zona'),
    false,
    'Prestador no disponible NO debe recibir avisos de nuevas solicitudes',
  );

  // 3. Prestador no disponible SÍ puede consultar solicitudes
  const exploracion = await servicio.listar(uidPrestadorNoDisp, {
    ciudad: 'Riobamba',
  });
  assert.ok(exploracion.datos.some((s) => s.id === solNueva.id));

  // 4. Prestador no disponible NO puede aceptar nuevas solicitudes (409)
  await assert.rejects(
    async () => servicio.cambiarEstado(uidPrestadorNoDisp, solNueva.id, 'aceptar'),
    (err) => err instanceof ErrorHelpi && err.estado === 409,
  );

  // 5. Prestador disponible acepta la solicitud, luego se marca como no disponible
  const aceptada = await servicio.cambiarEstado(uidPrestador, solNueva.id, 'aceptar');
  assert.equal(aceptada.estado, 'Aceptada');

  const perfilActualizado = await servicio.actualizarPerfil(uidPrestador, {
    disponibleParaTrabajar: false,
  });
  assert.equal(perfilActualizado.disponibleParaTrabajar, false);
  // Conserva el texto de disponibilidad general intacto
  assert.equal(perfilActualizado.disponibilidad, 'Lunes a viernes 08:00 a 18:00');

  // Persistencia verificada en almacén
  const perfilPersistido = await almacen.get(`usuarios/${uidPrestador}`);
  assert.equal(perfilPersistido.disponibleParaTrabajar, false);

  // 6. Estando no disponible, todavía puede iniciar y solicitar finalización de su servicio activo
  const iniciada = await servicio.cambiarEstado(uidPrestador, solNueva.id, 'iniciar');
  assert.equal(iniciada.estado, 'En Proceso');

  const finalizada = await servicio.cambiarEstado(uidPrestador, solNueva.id, 'finalizar');
  assert.equal(finalizada.finalizacionSolicitada, true);

  // Solicitante confirma -> prestador no disponible SÍ recibe notificación de su servicio activo
  const completada = await servicio.cambiarEstado(
    uidSolicitante,
    solNueva.id,
    'confirmar',
  );
  assert.equal(completada.estado, 'Completada');

  const notifsActivo = await servicio.listarNotificaciones(uidPrestador);
  assert.ok(
    notifsActivo.datos.some(
      (n) => n.tipo === 'servicio_completado' && n.solicitudId === solNueva.id,
    ),
    'Prestador no disponible debe seguir recibiendo avisos de servicios activos',
  );

  // 7. Usuario legacy puede aceptar sin tener el campo `disponibleParaTrabajar`
  const solOtra = await servicio.crear(uidSolicitante, {
    titulo: 'Reparación de llave de agua',
    descripcion: 'Goteo constante en lavamanos del baño principal.',
    categoria: 'Reparaciones',
    ciudad: 'Riobamba',
    sector: 'Norte',
    horario: '15:00 a 16:00',
    fechaServicio: '2026-11-21T15:00:00.000Z',
    montoCentavos: 1800,
    ubicacion: { latitud: -1.6636, longitud: -78.6546 },
  });

  const aceptadaLegacy = await servicio.cambiarEstado(
    uidPrestadorLegacy,
    solOtra.id,
    'aceptar',
  );
  assert.equal(aceptadaLegacy.estado, 'Aceptada');
  assert.equal(aceptadaLegacy.prestadorUid, uidPrestadorLegacy);
});

test('AlmacenFirestore.listSolicitudesPublicadas aplica respaldo cuando faltan índices compuestos', async () => {
  const docs = new Map([
    [
      'solicitudes/s1',
      {
        estado: 'Publicada',
        ciudadNormalizada: 'riobamba',
        categoria: 'Hogar',
        titulo: 'Limpieza general',
      },
    ],
    [
      'solicitudes/s2',
      {
        estado: 'Cancelada',
        ciudadNormalizada: 'riobamba',
        categoria: 'Hogar',
        titulo: 'Cancelada',
      },
    ],
  ]);

  function consultaSimulada(filtros = []) {
    return {
      where(campo, op, valor) {
        return consultaSimulada([...filtros, { campo, op, valor }]);
      },
      limit() {
        return this;
      },
      async get() {
        if (filtros.length > 1) {
          const err = new Error('9 FAILED_PRECONDITION: requires index');
          err.code = 9;
          throw err;
        }
        const salida = [];
        for (const [ruta, data] of docs.entries()) {
          const id = ruta.split('/')[1];
          if (filtros.every((f) => data[f.campo] === f.valor)) {
            salida.push({ id, data: () => data });
          }
        }
        return { docs: salida, size: salida.length };
      },
    };
  }

  const almacen = new AlmacenFirestore(
    { collection: () => consultaSimulada() },
    () => '__name__',
  );

  const res = await almacen.listSolicitudesPublicadas({
    ciudadNormalizada: 'riobamba',
    categoria: 'Hogar',
  });

  assert.deepEqual(
    res.datos.map((d) => d.id),
    ['s1'],
  );
});

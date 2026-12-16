'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const { crearAplicacion } = require('../src/aplicacion');
const {
  ServicioHelpi,
  MOTIVOS_RECLAMO_VALIDOS,
  VERSION_TERMINOS_VIGENTE,
  VERSION_PRIVACIDAD_VIGENTE,
  DOCUMENTO_TERMINOS_ID,
} = require('../src/dominio');

class AlmacenMemoria {
  constructor() {
    this.datos = new Map();
    this._cola = Promise.resolve();
    this.fallarEnEscrituraDe = null;
  }

  async get(ruta) {
    const valor = this.datos.get(ruta);
    return valor ? structuredClone(valor) : null;
  }

  async set(ruta, valor) {
    this.datos.set(ruta, structuredClone(valor));
  }

  async delete(ruta) {
    this.datos.delete(ruta);
  }

  async list(coleccion, campo, valor) {
    const prefijo = `${coleccion}/`;
    const lista = [];
    for (const [ruta, doc] of this.datos.entries()) {
      if (!ruta.startsWith(prefijo)) continue;
      if (campo && doc[campo] !== valor) continue;
      lista.push(structuredClone(doc));
    }
    return { datos: lista, siguienteCursor: null };
  }

  async atomic(operacion) {
    const ejecutar = async () => {
      const respaldo = structuredClone(this.datos);
      const escrituras = [];
      const tx = {
        get: (ruta) => this.get(ruta),
        set: (ruta, valor) => {
          escrituras.push({ tipo: 'set', ruta, valor: structuredClone(valor) });
        },
        delete: (ruta) => {
          escrituras.push({ tipo: 'delete', ruta });
        },
      };
      try {
        const resultado = await operacion(tx);
        for (const op of escrituras) {
          if (
            this.fallarEnEscrituraDe &&
            op.ruta.startsWith(this.fallarEnEscrituraDe)
          ) {
            throw new Error(`Fallo simulado escribiendo ${op.ruta}`);
          }
          if (op.tipo === 'set') {
            this.datos.set(op.ruta, op.valor);
          } else {
            this.datos.delete(op.ruta);
          }
        }
        return resultado;
      } catch (error) {
        this.datos = respaldo;
        throw error;
      }
    };

    const resultado = this._cola.then(ejecutar, ejecutar);
    this._cola = resultado.then(
      () => {},
      () => {},
    );
    return resultado;
  }

  contarColeccion(coleccion) {
    const prefijo = `${coleccion}/`;
    let total = 0;
    for (const ruta of this.datos.keys()) {
      if (ruta.startsWith(prefijo)) total += 1;
    }
    return total;
  }
}

function perfilValido(uid, nombre, extra = {}) {
  return {
    uid,
    nombre,
    rol: 'solicitante',
    ciudad: 'Riobamba',
    sector: 'Centro',
    telefono: '+593991234567',
    correo: `${uid}@helpi.ec`,
    perfilCompleto: true,
    reportesActivos: 0,
    suspendido: false,
    terminosAceptados: {
      uid,
      documentoId: DOCUMENTO_TERMINOS_ID,
      versionTerminos: VERSION_TERMINOS_VIGENTE,
      versionPrivacidad: VERSION_PRIVACIDAD_VIGENTE,
      fechaAceptacion: '2026-11-01T10:00:00.000Z',
    },
    ...extra,
  };
}

async function iniciarEntorno(relojInicial = '2026-12-01T12:00:00.000Z') {
  const almacen = new AlmacenMemoria();
  let ahoraMs = Date.parse(relojInicial);
  const reloj = () => new Date(ahoraMs);
  const avanzarMs = (ms) => {
    ahoraMs += ms;
  };

  const servicio = new ServicioHelpi(almacen, reloj);

  await almacen.set('usuarios/u_sol', perfilValido('u_sol', 'Ana Solicitante'));
  await almacen.set(
    'usuarios/u_pres',
    perfilValido('u_pres', 'Pedro Prestador', {
      rol: 'prestador',
      estadoProveedor: 'aprobado',
    }),
  );
  await almacen.set('usuarios/u_ajeno', perfilValido('u_ajeno', 'Luis Ajeno'));
  await almacen.set(
    'usuarios/u_admin',
    perfilValido('u_admin', 'Carla Admin', { esAdmin: true }),
  );
  await almacen.set('billeteras/u_pres', {
    uid: 'u_pres',
    disponibleCentavos: 5000,
    retenidoCentavos: 260,
    totalRecargadoCentavos: 5260,
    totalComisionesCentavos: 0,
  });

  await almacen.set('solicitudes/sol_completada', {
    id: 'sol_completada',
    titulo: 'Instalación eléctrica',
    categoria: 'Electricidad',
    montoCentavos: 2000,
    fechaServicio: '2026-12-10T15:00:00.000Z',
    estado: 'Completada',
    solicitanteUid: 'u_sol',
    prestadorUid: 'u_pres',
    comisionEstado: 'cobrada',
    comisionRetenidaCentavos: 260,
    finalizacionSolicitada: true,
    version: 5,
    creada: '2026-11-25T10:00:00.000Z',
  });

  await almacen.set('solicitudes/sol_publicada', {
    id: 'sol_publicada',
    titulo: 'Pintura de sala',
    categoria: 'Pintura',
    montoCentavos: 3500,
    fechaServicio: '2026-12-20T10:00:00.000Z',
    estado: 'Publicada',
    solicitanteUid: 'u_sol',
    prestadorUid: null,
    comisionEstado: null,
    comisionRetenidaCentavos: 0,
    version: 1,
    creada: '2026-11-26T10:00:00.000Z',
  });

  await almacen.set('solicitudes/sol_cancelada_sin_prestador', {
    id: 'sol_cancelada_sin_prestador',
    titulo: 'Limpieza general',
    categoria: 'Limpieza',
    montoCentavos: 1500,
    fechaServicio: '2026-12-18T10:00:00.000Z',
    estado: 'Cancelada',
    solicitanteUid: 'u_sol',
    prestadorUid: null,
    comisionEstado: null,
    comisionRetenidaCentavos: 0,
    version: 2,
    creada: '2026-11-26T12:00:00.000Z',
  });

  await almacen.set('solicitudes/sol_cancelada_con_prestador', {
    id: 'sol_cancelada_con_prestador',
    titulo: 'Reparación de tubería',
    categoria: 'Plomería',
    montoCentavos: 2500,
    fechaServicio: '2026-12-15T09:00:00.000Z',
    estado: 'Cancelada',
    solicitanteUid: 'u_sol',
    prestadorUid: 'u_pres',
    comisionEstado: 'liberada',
    comisionRetenidaCentavos: 325,
    version: 3,
    creada: '2026-11-27T09:00:00.000Z',
  });

  await almacen.set('solicitudes/sol_bloqueada', {
    id: 'sol_bloqueada',
    titulo: 'Mantenimiento de PC',
    categoria: 'Soporte técnico',
    montoCentavos: 2000,
    fechaServicio: '2026-12-12T14:00:00.000Z',
    estado: 'En Proceso',
    finalizacionSolicitada: true,
    solicitanteUid: 'u_sol',
    prestadorUid: 'u_pres',
    comisionEstado: 'retenida',
    comisionRetenidaCentavos: 260,
    version: 4,
    creada: '2026-11-28T09:00:00.000Z',
  });

  const tokens = {
    tok_sol: { uid: 'u_sol', email: 'u_sol@helpi.ec' },
    tok_pres: { uid: 'u_pres', email: 'u_pres@helpi.ec' },
    tok_ajeno: { uid: 'u_ajeno', email: 'u_ajeno@helpi.ec' },
    tok_admin: { uid: 'u_admin', email: 'u_admin@helpi.ec', admin: true },
  };

  const auth = {
    verifyIdToken: async (token) => {
      if (!tokens[token]) {
        const err = new Error('Token inválido');
        err.code = 'auth/argument-error';
        throw err;
      }
      return tokens[token];
    },
  };

  const app = crearAplicacion({ auth, almacen, servicio });
  const servidor = await new Promise((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });
  const { port } = servidor.address();
  const baseUrl = `http://127.0.0.1:${port}`;

  const peticion = async (metodo, ruta, { token, body } = {}) => {
    const headers = { 'Content-Type': 'application/json' };
    if (token) headers.Authorization = `Bearer ${token}`;
    const respuesta = await fetch(`${baseUrl}${ruta}`, {
      method: metodo,
      headers,
      body: body !== undefined ? JSON.stringify(body) : undefined,
    });
    const texto = await respuesta.text();
    let json = null;
    try {
      json = texto ? JSON.parse(texto) : null;
    } catch (_) {
      json = { raw: texto };
    }
    return { status: respuesta.status, body: json };
  };

  const cerrar = () => new Promise((resolve) => servidor.close(resolve));

  return { almacen, servicio, peticion, avanzarMs, cerrar };
}

test('Creación por solicitante y prestador, independencia de versiones y derivación segura de campos', async () => {
  const { almacen, peticion, cerrar } = await iniciarEntorno();
  try {
    // 1. Creación por solicitante (intentando falsificar rolAutor/estado/participantes)
    const rSol = await peticion(
      'POST',
      '/api/solicitudes/sol_completada/reclamos',
      {
        token: 'tok_sol',
        body: {
          motivo: 'Trabajo incompleto o defectuoso',
          descripcion: 'El interruptor quedó suelto y no encendió la lámpara principal.',
          rolAutor: 'prestador',
          estado: 'resuelto',
          autorUid: 'u_admin',
          solicitanteUid: 'u_ajeno',
          prestadorUid: 'u_ajeno',
        },
      },
    );

    assert.equal(rSol.status, 201);
    assert.equal(rSol.body.datos.solicitudId, 'sol_completada');
    assert.equal(rSol.body.datos.autorUid, 'u_sol');
    assert.equal(rSol.body.datos.rolAutor, 'solicitante');
    assert.equal(rSol.body.datos.estado, 'abierto');
    assert.equal(rSol.body.datos.justificacionAdmin, null);
    assert.equal(rSol.body.datos.atendidoPor, undefined);

    const guardadoSol = await almacen.get(`reclamos/${rSol.body.datos.id}`);
    assert.equal(guardadoSol.solicitanteUid, 'u_sol');
    assert.equal(guardadoSol.prestadorUid, 'u_pres');
    assert.equal(guardadoSol.atendidoPor, null);

    // 2 y 11. Creación independiente por el prestador en el mismo servicio
    const rPres = await peticion(
      'POST',
      '/api/solicitudes/sol_completada/reclamos',
      {
        token: 'tok_pres',
        body: {
          motivo: 'Problemas con el pago acordado',
          descripcion: 'El solicitante entregó un monto inferior al acordado originalmente.',
        },
      },
    );

    assert.equal(rPres.status, 201);
    assert.equal(rPres.body.datos.autorUid, 'u_pres');
    assert.equal(rPres.body.datos.rolAutor, 'prestador');
    assert.notEqual(rPres.body.datos.id, rSol.body.datos.id);

    // También permite reclamo en Cancelada cuando hay contraparte identificable
    const rCanc = await peticion(
      'POST',
      '/api/solicitudes/sol_cancelada_con_prestador/reclamos',
      {
        token: 'tok_sol',
        body: {
          motivo: 'Inasistencia',
          descripcion: 'El prestador no se presentó a la hora acordada y luego canceló.',
        },
      },
    );
    assert.equal(rCanc.status, 201);
  } finally {
    await cerrar();
  }
});

test('Validaciones de autenticación, participación, existencia, estado del servicio, motivos y descripción', async () => {
  const { peticion, cerrar } = await iniciarEntorno();
  try {
    // 3. Usuario no autenticado
    const sinAuth = await peticion(
      'POST',
      '/api/solicitudes/sol_completada/reclamos',
      {
        body: {
          motivo: 'Otro',
          descripcion: 'Descripción suficientemente larga para validar autenticación.',
        },
      },
    );
    assert.equal(sinAuth.status, 401);

    // 4. Usuario ajeno al servicio
    const ajeno = await peticion(
      'POST',
      '/api/solicitudes/sol_completada/reclamos',
      {
        token: 'tok_ajeno',
        body: {
          motivo: 'Incumplimiento del servicio',
          descripcion: 'Intento de reclamo por una persona ajena al servicio.',
        },
      },
    );
    assert.equal(ajeno.status, 403);

    // 5. Solicitud inexistente
    const inexistente = await peticion(
      'POST',
      '/api/solicitudes/sol_no_existe/reclamos',
      {
        token: 'tok_sol',
        body: {
          motivo: 'Incumplimiento del servicio',
          descripcion: 'Descripción válida para una solicitud que no existe.',
        },
      },
    );
    assert.equal(inexistente.status, 404);

    // 6. Solicitud Publicada sin prestador y Cancelada sin prestador
    const publicada = await peticion(
      'POST',
      '/api/solicitudes/sol_publicada/reclamos',
      {
        token: 'tok_sol',
        body: {
          motivo: 'Otro',
          descripcion: 'No debería permitirse reclamo en solicitud sin prestador.',
        },
      },
    );
    assert.equal(publicada.status, 409);

    const canceladaSinContraparte = await peticion(
      'POST',
      '/api/solicitudes/sol_cancelada_sin_prestador/reclamos',
      {
        token: 'tok_sol',
        body: {
          motivo: 'Otro',
          descripcion: 'No debería permitirse reclamo en cancelada sin contraparte.',
        },
      },
    );
    assert.equal(canceladaSinContraparte.status, 409);

    // 7. Motivo inválido
    const motivoInvalido = await peticion(
      'POST',
      '/api/solicitudes/sol_completada/reclamos',
      {
        token: 'tok_sol',
        body: {
          motivo: 'Motivo inventado',
          descripcion: 'Descripción válida de más de quince caracteres.',
        },
      },
    );
    assert.equal(motivoInvalido.status, 400);
    assert.equal(MOTIVOS_RECLAMO_VALIDOS.length, 6);

    // 8. Descripción demasiado corta y demasiado larga
    const descCorta = await peticion(
      'POST',
      '/api/solicitudes/sol_completada/reclamos',
      {
        token: 'tok_sol',
        body: {
          motivo: 'Otro',
          descripcion: 'Muy corta',
        },
      },
    );
    assert.equal(descCorta.status, 400);

    const descLarga = await peticion(
      'POST',
      '/api/solicitudes/sol_completada/reclamos',
      {
        token: 'tok_sol',
        body: {
          motivo: 'Otro',
          descripcion: 'a'.repeat(1001),
        },
      },
    );
    assert.equal(descLarga.status, 400);
  } finally {
    await cerrar();
  }
});

test('Prevención de reclamos duplicados secuenciales y simultáneos', async () => {
  const { almacen, peticion, cerrar } = await iniciarEntorno();
  try {
    // 10. Solicitudes simultáneas del mismo usuario para el mismo servicio
    const [r1, r2] = await Promise.all([
      peticion('POST', '/api/solicitudes/sol_completada/reclamos', {
        token: 'tok_sol',
        body: {
          motivo: 'Incumplimiento del servicio',
          descripcion: 'Primer intento simultáneo de reclamo sobre el servicio.',
        },
      }),
      peticion('POST', '/api/solicitudes/sol_completada/reclamos', {
        token: 'tok_sol',
        body: {
          motivo: 'Incumplimiento del servicio',
          descripcion: 'Segundo intento simultáneo de reclamo sobre el servicio.',
        },
      }),
    ]);

    const estados = [r1.status, r2.status].sort((a, b) => a - b);
    assert.deepEqual(estados, [201, 409]);
    assert.equal(almacen.contarColeccion('reclamos'), 1);

    // 9. Intento secuencial duplicado mientras sigue abierto
    const r3 = await peticion(
      'POST',
      '/api/solicitudes/sol_completada/reclamos',
      {
        token: 'tok_sol',
        body: {
          motivo: 'Otro',
          descripcion: 'Tercer intento mientras el reclamo sigue abierto.',
        },
      },
    );
    assert.equal(r3.status, 409);
    assert.equal(almacen.contarColeccion('reclamos'), 1);
  } finally {
    await cerrar();
  }
});

test('Consulta autorizada y protección de información privada entre partes y terceros', async () => {
  const { peticion, cerrar } = await iniciarEntorno();
  try {
    const rSol = await peticion(
      'POST',
      '/api/solicitudes/sol_completada/reclamos',
      {
        token: 'tok_sol',
        body: {
          motivo: 'Trabajo incompleto o defectuoso',
          descripcion: 'Versión privada del solicitante sobre el problema eléctrico.',
        },
      },
    );
    const idSol = rSol.body.datos.id;

    const rPres = await peticion(
      'POST',
      '/api/solicitudes/sol_completada/reclamos',
      {
        token: 'tok_pres',
        body: {
          motivo: 'Problemas con el pago acordado',
          descripcion: 'Versión privada del prestador sobre el pago recibido.',
        },
      },
    );
    const idPres = rPres.body.datos.id;

    // 12. Solicitante ve únicamente su propio reclamo en la lista del servicio
    const listaSol = await peticion(
      'GET',
      '/api/solicitudes/sol_completada/reclamos',
      { token: 'tok_sol' },
    );
    assert.equal(listaSol.status, 200);
    assert.equal(listaSol.body.datos.length, 1);
    assert.equal(listaSol.body.datos[0].id, idSol);

    // 13. Prestador NO ve el reclamo del solicitante ni en lista ni por ID directo
    const listaPres = await peticion(
      'GET',
      '/api/solicitudes/sol_completada/reclamos',
      { token: 'tok_pres' },
    );
    assert.equal(listaPres.status, 200);
    assert.equal(listaPres.body.datos.length, 1);
    assert.equal(listaPres.body.datos[0].id, idPres);

    const crucePres = await peticion('GET', `/api/reclamos/${idSol}`, {
      token: 'tok_pres',
    });
    assert.equal(crucePres.status, 403);

    // Tercero ajeno recibe 403 en ambos endpoints
    const ajenoLista = await peticion(
      'GET',
      '/api/solicitudes/sol_completada/reclamos',
      { token: 'tok_ajeno' },
    );
    assert.equal(ajenoLista.status, 403);

    const ajenoDetalle = await peticion('GET', `/api/reclamos/${idSol}`, {
      token: 'tok_ajeno',
    });
    assert.equal(ajenoDetalle.status, 403);

    // Autor y admin pueden consultar el detalle autorizado
    const detalleAutor = await peticion('GET', `/api/reclamos/${idSol}`, {
      token: 'tok_sol',
    });
    assert.equal(detalleAutor.status, 200);
    assert.equal(detalleAutor.body.datos.id, idSol);
    assert.equal(detalleAutor.body.datos.atendidoPor, undefined);

    const detalleAdmin = await peticion('GET', `/api/reclamos/${idSol}`, {
      token: 'tok_admin',
    });
    assert.equal(detalleAdmin.status, 200);
    assert.equal(detalleAdmin.body.datos.servicioEstado, 'Completada');
    assert.equal(detalleAdmin.body.datos.comisionEstado, 'cobrada');
  } finally {
    await cerrar();
  }
});

test('Administración: acceso restringido, filtrado por estado, paginación estable, resolución/rechazo y auditoría', async () => {
  const { almacen, peticion, avanzarMs, cerrar } = await iniciarEntorno();
  try {
    // 14. Acceso administrativo restringido
    const noAdminGet = await peticion('GET', '/api/admin/reclamos', {
      token: 'tok_sol',
    });
    assert.equal(noAdminGet.status, 403);

    const noAdminPatch = await peticion('PATCH', '/api/admin/reclamos/r_1', {
      token: 'tok_pres',
      body: {
        estado: 'resuelto',
        justificacionAdmin: 'Intento no autorizado de resolución.',
      },
    });
    assert.equal(noAdminPatch.status, 403);

    // Crear 4 reclamos (2 con mismo timestamp para probar desempate estable por ID)
    const rA = await peticion(
      'POST',
      '/api/solicitudes/sol_completada/reclamos',
      {
        token: 'tok_sol',
        body: {
          motivo: 'Trabajo incompleto o defectuoso',
          descripcion: 'Reclamo A creado en el primer instante del reloj.',
        },
      },
    );
    const rB = await peticion(
      'POST',
      '/api/solicitudes/sol_completada/reclamos',
      {
        token: 'tok_pres',
        body: {
          motivo: 'Problemas con el pago acordado',
          descripcion: 'Reclamo B creado exactamente en el mismo instante que A.',
        },
      },
    );

    avanzarMs(60_000);
    const rC = await peticion(
      'POST',
      '/api/solicitudes/sol_cancelada_con_prestador/reclamos',
      {
        token: 'tok_sol',
        body: {
          motivo: 'Inasistencia',
          descripcion: 'Reclamo C creado un minuto después para paginación.',
        },
      },
    );

    avanzarMs(60_000);
    const rD = await peticion(
      'POST',
      '/api/solicitudes/sol_cancelada_con_prestador/reclamos',
      {
        token: 'tok_pres',
        body: {
          motivo: 'Otro',
          descripcion: 'Reclamo D creado dos minutos después para paginación.',
        },
      },
    );

    const idsEsperados = [
      rA.body.datos.id,
      rB.body.datos.id,
      rC.body.datos.id,
      rD.body.datos.id,
    ];

    // 15 y 16. Paginación estable con limite=2 sin duplicados ni omisiones
    const pag1 = await peticion(
      'GET',
      '/api/admin/reclamos?estado=abierto&limite=2',
      { token: 'tok_admin' },
    );
    assert.equal(pag1.status, 200);
    assert.equal(pag1.body.datos.length, 2);
    assert.ok(pag1.body.siguienteCursor);
    assert.equal(pag1.body.datos[0].solicitanteNombre, 'Ana Solicitante');
    assert.equal(pag1.body.datos[0].prestadorNombre, 'Pedro Prestador');
    assert.equal(pag1.body.datos[0].servicioEstado, 'Cancelada');
    assert.equal(pag1.body.datos[0].comisionEstado, 'liberada');

    const pag2 = await peticion(
      'GET',
      `/api/admin/reclamos?estado=abierto&limite=2&cursor=${encodeURIComponent(
        pag1.body.siguienteCursor,
      )}`,
      { token: 'tok_admin' },
    );
    assert.equal(pag2.status, 200);
    assert.equal(pag2.body.datos.length, 2);
    assert.equal(pag2.body.siguienteCursor, null);

    const recibidos = [...pag1.body.datos, ...pag2.body.datos].map((x) => x.id);
    assert.equal(new Set(recibidos).size, 4);
    assert.deepEqual([...recibidos].sort(), [...idsEsperados].sort());

    // Filtro inválido -> 400
    const filtroInvalido = await peticion(
      'GET',
      '/api/admin/reclamos?estado=pendiente',
      { token: 'tok_admin' },
    );
    assert.equal(filtroInvalido.status, 400);

    // 17. Resolución exige justificación obligatoria
    const sinJustificacion = await peticion(
      'PATCH',
      `/api/admin/reclamos/${rA.body.datos.id}`,
      {
        token: 'tok_admin',
        body: { estado: 'resuelto', justificacionAdmin: 'corta' },
      },
    );
    assert.equal(sinJustificacion.status, 400);

    const resuelto = await peticion(
      'PATCH',
      `/api/admin/reclamos/${rA.body.datos.id}`,
      {
        token: 'tok_admin',
        body: {
          estado: 'resuelto',
          justificacionAdmin:
            'Se verificó el historial del servicio completado y se cerró con orientación a ambas partes.',
        },
      },
    );
    assert.equal(resuelto.status, 200);
    assert.equal(resuelto.body.datos.estado, 'resuelto');
    assert.equal(resuelto.body.datos.atendidoPor, 'u_admin');

    // Autor consulta su respuesta administrativa sin ver atendidoPor interno
    const vistaAutorResuelto = await peticion(
      'GET',
      `/api/reclamos/${rA.body.datos.id}`,
      { token: 'tok_sol' },
    );
    assert.equal(vistaAutorResuelto.status, 200);
    assert.equal(vistaAutorResuelto.body.datos.estado, 'resuelto');
    assert.match(
      vistaAutorResuelto.body.datos.justificacionAdmin,
      /orientación a ambas partes/,
    );
    assert.equal(vistaAutorResuelto.body.datos.atendidoPor, undefined);

    // 18. Rechazo con justificación
    const rechazado = await peticion(
      'PATCH',
      `/api/admin/reclamos/${rB.body.datos.id}`,
      {
        token: 'tok_admin',
        body: {
          estado: 'rechazado',
          justificacionAdmin:
            'No se encontró sustento suficiente respecto al monto acordado en la solicitud.',
        },
      },
    );
    assert.equal(rechazado.status, 200);
    assert.equal(rechazado.body.datos.estado, 'rechazado');

    // 19. Prevención de doble resolución/rechazo
    const dobleResolucion = await peticion(
      'PATCH',
      `/api/admin/reclamos/${rA.body.datos.id}`,
      {
        token: 'tok_admin',
        body: {
          estado: 'rechazado',
          justificacionAdmin: 'Intento de volver a cerrar un reclamo ya atendido.',
        },
      },
    );
    assert.equal(dobleResolucion.status, 409);

    // Filtrado por resuelto y rechazado
    const soloResueltos = await peticion(
      'GET',
      '/api/admin/reclamos?estado=resuelto',
      { token: 'tok_admin' },
    );
    assert.equal(soloResueltos.body.datos.length, 1);
    assert.equal(soloResueltos.body.datos[0].id, rA.body.datos.id);

    const soloRechazados = await peticion(
      'GET',
      '/api/admin/reclamos?estado=rechazado',
      { token: 'tok_admin' },
    );
    assert.equal(soloRechazados.body.datos.length, 1);
    assert.equal(soloRechazados.body.datos[0].id, rB.body.datos.id);

    // 20. Registro correcto en acciones_admin sin duplicados
    const acciones = (await almacen.list('acciones_admin')).datos;
    assert.equal(acciones.length, 2);
    const accRes = acciones.find((a) => a.objetivoId === rA.body.datos.id);
    const accRech = acciones.find((a) => a.objetivoId === rB.body.datos.id);
    assert.equal(accRes.accion, 'reclamo_resuelto');
    assert.equal(accRes.adminUid, 'u_admin');
    assert.equal(accRes.detalle.solicitudId, 'sol_completada');
    assert.equal(accRes.detalle.decision, 'resuelto');
    assert.ok(accRes.creada);
    assert.equal(accRech.accion, 'reclamo_rechazado');
  } finally {
    await cerrar();
  }
});

test('Reversión ante fallos de transacción, conservación de conflictos operativos y cero efectos colaterales', async () => {
  const { almacen, peticion, cerrar } = await iniciarEntorno();
  try {
    const billeteraInicial = await almacen.get('billeteras/u_pres');
    const usuarioSolInicial = await almacen.get('usuarios/u_sol');
    const usuarioPresInicial = await almacen.get('usuarios/u_pres');

    // Crear reclamo sobre servicio bloqueado (En Proceso + finalizacionSolicitada = true)
    const rBloq = await peticion(
      'POST',
      '/api/solicitudes/sol_bloqueada/reclamos',
      {
        token: 'tok_sol',
        body: {
          motivo: 'Problemas con la finalización',
          descripcion: 'El prestador solicitó finalizar pero el equipo aún no funciona.',
        },
      },
    );
    assert.equal(rBloq.status, 201);
    const idBloq = rBloq.body.datos.id;

    // 26. No permitir marcar como resuelto un conflicto operativo bloqueado ni acciones de comisión
    const intentoCerrarBloq = await peticion(
      'PATCH',
      `/api/admin/reclamos/${idBloq}`,
      {
        token: 'tok_admin',
        body: {
          estado: 'resuelto',
          justificacionAdmin: 'Intentando resolver mientras el servicio sigue bloqueado.',
        },
      },
    );
    assert.equal(intentoCerrarBloq.status, 409);

    const intentoLiberarComision = await peticion(
      'PATCH',
      `/api/admin/reclamos/${idBloq}`,
      {
        token: 'tok_admin',
        body: {
          estado: 'rechazado',
          liberarComision: true,
          justificacionAdmin: 'Intentando liberar comisión en la etapa básica.',
        },
      },
    );
    assert.equal(intentoLiberarComision.status, 409);

    const reclamoSigueAbierto = await almacen.get(`reclamos/${idBloq}`);
    assert.equal(reclamoSigueAbierto.estado, 'abierto');
    assert.equal(almacen.contarColeccion('acciones_admin'), 0);

    // 21. Reversión ante fallo en medio de la transacción (al escribir acciones_admin)
    const rComp = await peticion(
      'POST',
      '/api/solicitudes/sol_completada/reclamos',
      {
        token: 'tok_sol',
        body: {
          motivo: 'Incumplimiento del servicio',
          descripcion: 'Reclamo para comprobar rollback atómico ante fallo de escritura.',
        },
      },
    );
    assert.equal(rComp.status, 201);
    const idComp = rComp.body.datos.id;

    almacen.fallarEnEscrituraDe = 'acciones_admin/';
    const falloTx = await peticion('PATCH', `/api/admin/reclamos/${idComp}`, {
      token: 'tok_admin',
      body: {
        estado: 'resuelto',
        justificacionAdmin: 'Resolución que debe revertirse completamente por fallo.',
      },
    });
    almacen.fallarEnEscrituraDe = null;

    assert.equal(falloTx.status, 500);
    const trasRollback = await almacen.get(`reclamos/${idComp}`);
    assert.equal(trasRollback.estado, 'abierto');
    assert.equal(trasRollback.justificacionAdmin, null);
    assert.ok(await almacen.get('reclamos_activos/sol_completada_u_sol'));
    assert.equal(almacen.contarColeccion('acciones_admin'), 0);

    // 22, 23, 24, 25. Cero modificaciones en billeteras, calificaciones, reportes/suspensiones ni notificaciones
    assert.deepEqual(await almacen.get('billeteras/u_pres'), billeteraInicial);
    assert.equal(almacen.contarColeccion('movimientos_billetera'), 0);
    assert.equal(almacen.contarColeccion('calificaciones'), 0);
    assert.equal(almacen.contarColeccion('notificaciones'), 0);
    assert.equal(
      (await almacen.get('usuarios/u_sol')).reportesActivos,
      usuarioSolInicial.reportesActivos,
    );
    assert.equal(
      (await almacen.get('usuarios/u_pres')).reportesActivos,
      usuarioPresInicial.reportesActivos,
    );
    assert.equal((await almacen.get('usuarios/u_pres')).suspendido, false);
  } finally {
    await cerrar();
  }
});

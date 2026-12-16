'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const { crearAplicacion } = require('../src/aplicacion');
const {
  ServicioHelpi,
  ErrorHelpi,
  VERSION_TERMINOS_VIGENTE,
  VERSION_PRIVACIDAD_VIGENTE,
  DOCUMENTO_TERMINOS_ID,
} = require('../src/dominio');

class AlmacenMemoria {
  constructor() {
    this.datos = new Map();
    this._cola = Promise.resolve();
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
      const tx = {
        get: (ruta) => this.get(ruta),
        set: (ruta, valor) => this.set(ruta, valor),
        delete: (ruta) => this.delete(ruta),
      };
      return operacion(tx);
    };
    const resultado = this._cola.then(ejecutar, ejecutar);
    this._cola = resultado.then(() => {}, () => {});
    return resultado;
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

async function prepararServicioCompletado(almacen, servicio, id = 'sol_1') {
  await almacen.set(
    'usuarios/u_sol',
    perfilValido('u_sol', 'Ana Solicitante'),
  );
  await almacen.set(
    'usuarios/u_pres',
    perfilValido('u_pres', 'Pedro Prestador', {
      rol: 'prestador',
      estadoProveedor: 'aprobado',
    }),
  );
  await almacen.set('usuarios/u_ajeno', perfilValido('u_ajeno', 'Luis Ajeno'));
  await almacen.set('billeteras/u_pres', {
    uid: 'u_pres',
    disponibleCentavos: 5000,
    retenidoCentavos: 0,
    comisionesCentavos: 0,
  });

  await almacen.set(`solicitudes/${id}`, {
    id,
    titulo: 'Reparación de laptop',
    descripcion: 'No enciende la pantalla.',
    categoria: 'Soporte técnico',
    ciudad: 'Riobamba',
    sector: 'ESPOCH',
    horario: '10:00',
    fechaServicio: '2026-12-20T15:00:00.000Z',
    montoCentavos: 2000,
    estado: 'Publicada',
    solicitanteUid: 'u_sol',
    prestadorUid: null,
    version: 1,
    creada: '2026-11-10T10:00:00.000Z',
  });

  await servicio.cambiarEstado('u_pres', id, 'aceptar');
  await servicio.cambiarEstado('u_pres', id, 'iniciar');
  await servicio.cambiarEstado('u_pres', id, 'finalizar');
  await servicio.cambiarEstado('u_sol', id, 'confirmar');
}

test('Calificaciones mutuas: ambos roles, orden independiente, simultaneidad, separación de promedios y notificaciones sin duplicados', async () => {
  const almacen = new AlmacenMemoria();
  let ahora = Date.parse('2026-11-15T12:00:00.000Z');
  const servicio = new ServicioHelpi(almacen, () => new Date(ahora), {
    correo: { enviar: async () => ({ enviado: false }) },
    sms: { enviar: async () => ({ enviado: false }) },
  });

  await prepararServicioCompletado(almacen, servicio, 'sol_1');

  // 1. Verificar movimientos financieros intactos (comisión 13% de 2000 = 260)
  const billeteraTrasConfirmar = await almacen.get('billeteras/u_pres');
  assert.equal(billeteraTrasConfirmar.totalComisionesCentavos, 260);
  assert.equal(billeteraTrasConfirmar.retenidoCentavos, 0);
  assert.equal(billeteraTrasConfirmar.disponibleCentavos, 4740);

  // 2. Verificar notificaciones calificar_servicio para ambos participantes con nombres reales
  const notifsSol = await servicio.listarNotificaciones('u_sol');
  const invSol = notifsSol.datos.find((n) => n.tipo === 'calificar_servicio');
  assert.ok(invSol);
  assert.equal(invSol.titulo, '¿Cómo fue tu experiencia?');
  assert.ok(invSol.mensaje.includes('Pedro Prestador'));

  const notifsPres = await servicio.listarNotificaciones('u_pres');
  const invPres = notifsPres.datos.find((n) => n.tipo === 'calificar_servicio');
  assert.ok(invPres);
  assert.equal(invPres.titulo, '¿Cómo fue tu experiencia?');
  assert.ok(invPres.mensaje.includes('Ana Solicitante'));

  // 3. Metadatos de obtener() antes de calificar
  const detSolAntes = await servicio.obtener('u_sol', 'sol_1');
  assert.equal(detSolAntes.puedeCalificar, true);
  assert.equal(detSolAntes.yaCalifico, false);
  assert.equal(detSolAntes.rolDestinoCalificacion, 'prestador');

  const detPresAntes = await servicio.obtener('u_pres', 'sol_1');
  assert.equal(detPresAntes.puedeCalificar, true);
  assert.equal(detPresAntes.yaCalifico, false);
  assert.equal(detPresAntes.rolDestinoCalificacion, 'solicitante');

  // 4. Calificaciones simultáneas de ambos participantes sobre el mismo servicio
  ahora += 5000;
  const [calPres, calSol] = await Promise.all([
    servicio.calificar('u_pres', 'sol_1', {
      estrellas: 4,
      comentario: '   Muy amable y puntual.   ',
    }),
    servicio.calificar('u_sol', 'sol_1', {
      estrellas: 5,
      comentario: '   ', // solo espacios -> se guarda vacío
    }),
  ]);

  assert.equal(calPres.rolAutor, 'prestador');
  assert.equal(calPres.rolDestino, 'solicitante');
  assert.equal(calPres.destinoUid, 'u_sol');
  assert.equal(calPres.comentario, 'Muy amable y puntual.');

  assert.equal(calSol.rolAutor, 'solicitante');
  assert.equal(calSol.rolDestino, 'prestador');
  assert.equal(calSol.destinoUid, 'u_pres');
  assert.equal(calSol.comentario, '');

  // 5. Reputaciones separadas por rol
  const perfilSol = await servicio.obtenerPerfilPublico('u_pres', 'u_sol', {
    rol: 'solicitante',
  });
  assert.equal(perfilSol.promedio, 4);
  assert.equal(perfilSol.totalCalificaciones, 1);

  const perfilSolComoPrestador = await servicio.obtenerPerfilPublico(
    'u_pres',
    'u_sol',
    { rol: 'prestador' },
  );
  assert.equal(perfilSolComoPrestador.promedio, null);
  assert.equal(perfilSolComoPrestador.totalCalificaciones, 0);

  const perfilPres = await servicio.obtenerPerfilPublico('u_sol', 'u_pres', {
    rol: 'prestador',
  });
  assert.equal(perfilPres.promedio, 5);
  assert.equal(perfilPres.totalCalificaciones, 1);

  const perfilPresComoSolicitante = await servicio.obtenerPerfilPublico(
    'u_sol',
    'u_pres',
    { rol: 'solicitante' },
  );
  assert.equal(perfilPresComoSolicitante.promedio, null);
  assert.equal(perfilPresComoSolicitante.totalCalificaciones, 0);

  // 6. Intento de calificación duplicada o reintento tras perder respuesta -> 409
  await assert.rejects(
    () => servicio.calificar('u_pres', 'sol_1', { estrellas: 5 }),
    (err) => err instanceof ErrorHelpi && err.estado === 409,
  );
  await assert.rejects(
    () => servicio.calificar('u_sol', 'sol_1', { estrellas: 5 }),
    (err) => err instanceof ErrorHelpi && err.estado === 409,
  );

  // 7. Movimientos financieros no se alteraron por calificar
  const billeteraFinal = await almacen.get('billeteras/u_pres');
  assert.equal(billeteraFinal.totalComisionesCentavos, 260);
  assert.equal(billeteraFinal.disponibleCentavos, 4740);
});

test('Calificaciones mutuas: validaciones estrictas de estado, permisos, puntuación, comentario e historial legado', async () => {
  const almacen = new AlmacenMemoria();
  const servicio = new ServicioHelpi(almacen, () => new Date('2026-11-15T12:00:00.000Z'), {
    correo: { enviar: async () => ({ enviado: false }) },
    sms: { enviar: async () => ({ enviado: false }) },
  });

  await prepararServicioCompletado(almacen, servicio, 'sol_comp');

  // Servicio en estado Publicada, Cancelada y Expirada -> 409
  for (const estado of ['Publicada', 'Aceptada', 'En Proceso', 'Cancelada', 'Expirada']) {
    await almacen.set(`solicitudes/sol_${estado}`, {
      id: `sol_${estado}`,
      titulo: 'Prueba',
      estado,
      solicitanteUid: 'u_sol',
      prestadorUid: 'u_pres',
    });

    await assert.rejects(
      () => servicio.calificar('u_pres', `sol_${estado}`, { estrellas: 5 }),
      (err) => err instanceof ErrorHelpi && err.estado === 409,
    );
  }

  // Usuario ajeno -> 403
  await assert.rejects(
    () => servicio.calificar('u_ajeno', 'sol_comp', { estrellas: 5 }),
    (err) => err instanceof ErrorHelpi && err.estado === 403,
  );

  // Puntuación < 1, > 5, decimal -> 400
  for (const estrellas of [0, 6, 4.5, -1, null]) {
    await assert.rejects(
      () => servicio.calificar('u_pres', 'sol_comp', { estrellas }),
      (err) => err instanceof ErrorHelpi && err.estado === 400,
    );
  }

  // Comentario > 500 caracteres -> 400
  await assert.rejects(
    () =>
      servicio.calificar('u_pres', 'sol_comp', {
        estrellas: 5,
        comentario: 'a'.repeat(501),
      }),
    (err) => err instanceof ErrorHelpi && err.estado === 400,
  );

  // Compatibilidad con calificación histórica sin rolDestino: impide recalificar
  await almacen.set('solicitudes/sol_legada', {
    id: 'sol_legada',
    titulo: 'Servicio histórico',
    estado: 'Completada',
    solicitanteUid: 'u_sol',
    prestadorUid: 'u_pres',
    calificadaPorSolicitante: true,
  });
  await almacen.set('calificaciones/sol_legada_u_sol', {
    id: 'sol_legada_u_sol',
    solicitudId: 'sol_legada',
    autorUid: 'u_sol',
    autorNombre: 'Ana',
    destinoUid: 'u_pres',
    estrellas: 5,
    comentario: 'Reseña histórica',
    creada: '2026-10-01T10:00:00.000Z',
  });

  // Solicitante no puede recalificar servicio histórico -> 409
  await assert.rejects(
    () => servicio.calificar('u_sol', 'sol_legada', { estrellas: 4 }),
    (err) => err instanceof ErrorHelpi && err.estado === 409,
  );

  // Pero el prestador SÍ puede calificar al solicitante en ese servicio histórico
  const calPresLegada = await servicio.calificar('u_pres', 'sol_legada', {
    estrellas: 5,
    comentario: 'Gran experiencia',
  });
  assert.equal(calPresLegada.rolDestino, 'solicitante');
  assert.equal(calPresLegada.destinoUid, 'u_sol');

  // Reseña histórica sigue apareciendo en el perfil del prestador
  const resPres = await servicio.listarCalificacionesPerfil('u_sol', 'u_pres', {
    rol: 'prestador',
  });
  assert.ok(resPres.datos.some((r) => r.id === 'sol_legada_u_sol'));

  // Endpoint HTTP /api/solicitudes/:id/calificaciones responde 200 al prestador
  const app = crearAplicacion({
    almacen,
    auth: {
      verifyIdToken: async (token) => ({ uid: token, email: `${token}@helpi.ec` }),
    },
    pasarela: null,
    correo: { enviar: async () => ({ enviado: false }) },
    sms: { enviar: async () => ({ enviado: false }) },
  });
  const srv = await new Promise((r) => {
    const s = app.listen(0, '127.0.0.1', () => r(s));
  });
  try {
    const { port } = srv.address();
    const res = await fetch(
      `http://127.0.0.1:${port}/api/solicitudes/sol_comp/calificaciones`,
      {
        method: 'POST',
        headers: {
          Authorization: 'Bearer u_pres',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ estrellas: 5, comentario: 'Todo perfecto' }),
      },
    );
    assert.equal(res.status, 200);
    const body = await res.json();
    assert.equal(body.rolDestino, 'solicitante');
    assert.equal(body.destinoUid, 'u_sol');
  } finally {
    await new Promise((r) => srv.close(r));
  }
});

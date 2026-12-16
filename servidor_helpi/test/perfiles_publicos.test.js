'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const { crearAplicacion } = require('../src/aplicacion');
const {
  VERSION_TERMINOS_VIGENTE,
  VERSION_PRIVACIDAD_VIGENTE,
  DOCUMENTO_TERMINOS_ID,
} = require('../src/dominio');

class AlmacenMemoria {
  constructor() {
    this.datos = new Map();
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
    const tx = {
      get: (ruta) => this.get(ruta),
      set: (ruta, valor) => this.set(ruta, valor),
      delete: (ruta) => this.delete(ruta),
    };
    return operacion(tx);
  }
}

function perfilBase(uid, extra = {}) {
  return {
    uid,
    nombre: `Usuario ${uid}`,
    rol: 'solicitante',
    ciudad: 'Riobamba',
    sector: 'Dirección privada exacta #123',
    telefono: '+593991234567',
    telefonoVerificado: true,
    correo: `${uid}@privado.ec`,
    cedula: '0604123456',
    fotoCedulaFrente: 'secret_frente',
    fotoCedulaReverso: 'secret_reverso',
    saldoCentavos: 9500,
    reportesActivos: 1,
    motivoRechazoProveedor: 'Motivo interno confidencial',
    fotoPublicId: 'cloudinary_interno_1',
    creado: '2026-08-15T12:00:00.000Z',
    perfilCompleto: true,
    terminosAceptados: {
      uid,
      documentoId: DOCUMENTO_TERMINOS_ID,
      versionTerminos: VERSION_TERMINOS_VIGENTE,
      versionPrivacidad: VERSION_PRIVACIDAD_VIGENTE,
      fechaAceptacion: '2026-08-15T12:00:00.000Z',
    },
    ...extra,
  };
}

async function iniciarServidor(almacen) {
  const app = crearAplicacion({
    almacen,
    auth: {
      verifyIdToken: async (token) => ({
        uid: token,
        email: `${token}@helpi.ec`,
      }),
    },
    pasarela: null,
    correo: { enviar: async () => ({ enviado: false }) },
    sms: { enviar: async () => ({ enviado: false }) },
  });

  const servidor = await new Promise((resolver) => {
    const s = app.listen(0, '127.0.0.1', () => resolver(s));
  });
  const { port } = servidor.address();
  const baseUrl = `http://127.0.0.1:${port}`;

  async function pedir(metodo, ruta, token, body) {
    const res = await fetch(`${baseUrl}${ruta}`, {
      method: metodo,
      headers: {
        Authorization: `Bearer ${token}`,
        ...(body ? { 'Content-Type': 'application/json' } : {}),
      },
      ...(body ? { body: JSON.stringify(body) } : {}),
    });
    const texto = await res.text();
    let json = null;
    try {
      json = JSON.parse(texto);
    } catch (_) {
      json = texto;
    }
    return { status: res.status, body: json };
  }

  return {
    pedir,
    cerrar: () => new Promise((r) => servidor.close(r)),
  };
}

test('Perfiles públicos: separa estadísticas y reseñas por rol y protege estrictamente datos privados', async () => {
  const almacen = new AlmacenMemoria();

  await almacen.set('usuarios/consulta_1', perfilBase('consulta_1'));
  await almacen.set(
    'usuarios/dual_1',
    perfilBase('dual_1', {
      nombre: 'Elena Vargas',
      rol: 'prestador',
      estadoProveedor: 'aprobado',
      presentacion: 'Técnica de soporte y vecina de Riobamba.',
      categorias: ['Soporte técnico', 'Reparaciones'],
      habilidades: 'Redes, mantenimiento de laptops.',
      disponibilidad: 'Lunes a viernes tardes',
      promedio: 4.8,
      totalCalificaciones: 2,
      promedioSolicitante: null,
      totalCalificacionesSolicitante: 0,
    }),
  );

  // 2 servicios completados como prestador y 1 completado como solicitante (+1 cancelado)
  await almacen.set('solicitudes/s1', {
    id: 's1',
    solicitanteUid: 'otro_1',
    prestadorUid: 'dual_1',
    estado: 'Completada',
  });
  await almacen.set('solicitudes/s2', {
    id: 's2',
    solicitanteUid: 'otro_2',
    prestadorUid: 'dual_1',
    estado: 'Completada',
  });
  await almacen.set('solicitudes/s3', {
    id: 's3',
    solicitanteUid: 'dual_1',
    prestadorUid: 'otro_3',
    estado: 'Completada',
  });
  await almacen.set('solicitudes/s4', {
    id: 's4',
    solicitanteUid: 'dual_1',
    prestadorUid: 'otro_3',
    estado: 'Cancelada',
  });

  // 2 reseñas como prestador (1 de usuario eliminado) y 1 reseña futura como solicitante
  await almacen.set('calificaciones/c1', {
    id: 'c1',
    solicitudId: 's1',
    autorUid: 'consulta_1',
    autorNombre: 'Carlos',
    destinoUid: 'dual_1',
    estrellas: 5,
    comentario: 'Excelente reparación.',
    tituloSolicitud: 'Arreglo de laptop',
    creada: '2026-11-10T10:00:00.000Z',
  });
  await almacen.set('calificaciones/c2', {
    id: 'c2',
    solicitudId: 's2',
    autorUid: 'eliminado_9',
    autorNombre: 'Usuario eliminado',
    autorEliminado: true,
    destinoUid: 'dual_1',
    estrellas: 4,
    comentario: 'Muy puntual.',
    tituloSolicitud: 'Instalación de Wi-Fi',
    creada: '2026-11-12T10:00:00.000Z',
  });
  await almacen.set('calificaciones/c3', {
    id: 'c3',
    solicitudId: 's3',
    autorUid: 'otro_3',
    autorNombre: 'Luis',
    destinoUid: 'dual_1',
    rolDestino: 'solicitante',
    estrellas: 5,
    comentario: 'Excelente trato como solicitante.',
    tituloSolicitud: 'Limpieza general',
    creada: '2026-11-15T10:00:00.000Z',
  });

  const srv = await iniciarServidor(almacen);
  try {
    // 1. Consulta como PRESTADOR
    const respPrestador = await srv.pedir(
      'GET',
      '/api/perfiles/dual_1?rol=prestador',
      'consulta_1',
    );
    assert.equal(respPrestador.status, 200);
    const p = respPrestador.body.datos;
    assert.equal(p.rolConsultado, 'prestador');
    assert.equal(p.nombre, 'Elena Vargas');
    assert.equal(p.ciudad, 'Riobamba');
    assert.equal(p.serviciosCompletados, 2);
    assert.equal(p.promedio, 4.8);
    assert.equal(p.totalCalificaciones, 2);
    assert.equal(p.proveedorVerificado, true);
    assert.equal(p.telefonoVerificado, true);
    assert.deepEqual(p.categorias, ['Soporte técnico', 'Reparaciones']);
    assert.equal(p.habilidades, 'Redes, mantenimiento de laptops.');
    assert.equal(p.disponibilidad, 'Lunes a viernes tardes');

    // Campos privados estrictamente ausentes
    for (const campoPrivado of [
      'cedula',
      'fotoCedulaFrente',
      'fotoCedulaReverso',
      'correo',
      'telefono',
      'sector',
      'saldoCentavos',
      'reportesActivos',
      'motivoRechazoProveedor',
      'fotoPublicId',
      'terminosAceptados',
      'suspendido',
    ]) {
      assert.equal(
        Object.prototype.hasOwnProperty.call(p, campoPrivado),
        false,
        `No debe exponer el campo privado: ${campoPrivado}`,
      );
    }

    // 2. Consulta del MISMO usuario como SOLICITANTE
    const respSolicitante = await srv.pedir(
      'GET',
      '/api/perfiles/dual_1?rol=solicitante',
      'consulta_1',
    );
    assert.equal(respSolicitante.status, 200);
    const s = respSolicitante.body.datos;
    assert.equal(s.rolConsultado, 'solicitante');
    assert.equal(s.serviciosCompletados, 1);
    assert.equal(s.promedio, null);
    assert.equal(s.totalCalificaciones, 0);
    assert.equal(Object.prototype.hasOwnProperty.call(s, 'categorias'), false);
    assert.equal(Object.prototype.hasOwnProperty.call(s, 'habilidades'), false);
    assert.equal(
      Object.prototype.hasOwnProperty.call(s, 'disponibilidad'),
      false,
    );

    // 3. Paginación de reseñas como PRESTADOR (no incluye la reseña de solicitante c3)
    const pag1 = await srv.pedir(
      'GET',
      '/api/perfiles/dual_1/calificaciones?rol=prestador&limite=1',
      'consulta_1',
    );
    assert.equal(pag1.status, 200);
    assert.equal(pag1.body.datos.length, 1);
    assert.equal(pag1.body.datos[0].id, 'c2');
    assert.equal(pag1.body.datos[0].autorNombre, 'Usuario eliminado');
    assert.equal(pag1.body.datos[0].autorFotoUrl, '');
    assert.ok(pag1.body.siguienteCursor);

    const pag2 = await srv.pedir(
      'GET',
      `/api/perfiles/dual_1/calificaciones?rol=prestador&limite=1&cursor=${encodeURIComponent(pag1.body.siguienteCursor)}`,
      'consulta_1',
    );
    assert.equal(pag2.status, 200);
    assert.equal(pag2.body.datos.length, 1);
    assert.equal(pag2.body.datos[0].id, 'c1');
    assert.equal(pag2.body.siguienteCursor, null);

    // 4. Reseñas como SOLICITANTE (solo devuelve c3, nunca mezcla las de prestador)
    const resSol = await srv.pedir(
      'GET',
      '/api/perfiles/dual_1/calificaciones?rol=solicitante',
      'consulta_1',
    );
    assert.equal(resSol.status, 200);
    assert.equal(resSol.body.datos.length, 1);
    assert.equal(resSol.body.datos[0].id, 'c3');
  } finally {
    await srv.cerrar();
  }
});

test('Perfiles públicos: respeta usuarios eliminados, suspendidos y bloqueos bidireccionales', async () => {
  const almacen = new AlmacenMemoria();

  await almacen.set('usuarios/u_activo', perfilBase('u_activo'));
  await almacen.set(
    'usuarios/u_suspendido',
    perfilBase('u_suspendido', {
      suspendido: true,
      suspendidoHasta: null,
      motivoSuspension: 'Incumplimiento grave',
    }),
  );
  await almacen.set('usuarios/u_bloqueador', perfilBase('u_bloqueador'));
  await almacen.set('usuarios/u_bloqueado_por_mi', perfilBase('u_bloqueado_por_mi'));

  // u_bloqueador bloqueó a u_activo -> u_activo no puede consultar su perfil ni reseñas
  await almacen.set('bloqueos/u_bloqueador_u_activo', {
    uid: 'u_bloqueador',
    destino: 'u_activo',
  });

  const srv = await iniciarServidor(almacen);
  try {
    // Eliminado / inexistente -> 404
    const respInexistente = await srv.pedir(
      'GET',
      '/api/perfiles/no_existe?rol=solicitante',
      'u_activo',
    );
    assert.equal(respInexistente.status, 404);

    // Suspendido -> 404
    const respSuspendido = await srv.pedir(
      'GET',
      '/api/perfiles/u_suspendido?rol=prestador',
      'u_activo',
    );
    assert.equal(respSuspendido.status, 404);

    // Bloqueado por el otro usuario -> 403 en perfil y en calificaciones
    const respBloqueado = await srv.pedir(
      'GET',
      '/api/perfiles/u_bloqueador?rol=solicitante',
      'u_activo',
    );
    assert.equal(respBloqueado.status, 403);

    const respCalBloqueado = await srv.pedir(
      'GET',
      '/api/perfiles/u_bloqueador/calificaciones?rol=solicitante',
      'u_activo',
    );
    assert.equal(respCalBloqueado.status, 403);

    // Bloquear y desbloquear desde el usuario autenticado
    const respPostBloqueo = await srv.pedir(
      'POST',
      '/api/bloqueos/u_bloqueado_por_mi',
      'u_activo',
    );
    assert.equal(respPostBloqueo.status, 200);

    const perfilConBloqueo = await srv.pedir(
      'GET',
      '/api/perfiles/u_bloqueado_por_mi?rol=solicitante',
      'u_activo',
    );
    assert.equal(perfilConBloqueo.status, 200);
    assert.equal(perfilConBloqueo.body.datos.bloqueadoPorMi, true);

    const respDelBloqueo = await srv.pedir(
      'DELETE',
      '/api/bloqueos/u_bloqueado_por_mi',
      'u_activo',
    );
    assert.equal(respDelBloqueo.status, 200);

    const perfilSinBloqueo = await srv.pedir(
      'GET',
      '/api/perfiles/u_bloqueado_por_mi?rol=solicitante',
      'u_activo',
    );
    assert.equal(perfilSinBloqueo.status, 200);
    assert.equal(perfilSinBloqueo.body.datos.bloqueadoPorMi, false);
  } finally {
    await srv.cerrar();
  }
});

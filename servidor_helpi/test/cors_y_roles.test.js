'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');

const { crearAplicacion } = require('../src/aplicacion');
const {
  VERSION_TERMINOS_VIGENTE,
  VERSION_PRIVACIDAD_VIGENTE,
} = require('../src/dominio');

class AlmacenEnMemoria {
  constructor() {
    this.datos = new Map();
  }

  async get(ruta) {
    const doc = this.datos.get(ruta);
    return doc ? JSON.parse(JSON.stringify(doc)) : null;
  }

  async set(ruta, valor) {
    this.datos.set(ruta, JSON.parse(JSON.stringify(valor)));
  }

  async delete(ruta) {
    this.datos.delete(ruta);
  }

  async list(coleccion, campo, valor) {
    const resultados = [];
    for (const [ruta, doc] of this.datos.entries()) {
      if (ruta.startsWith(`${coleccion}/`) && doc[campo] === valor) {
        resultados.push({
          ...JSON.parse(JSON.stringify(doc)),
          id: doc.id ?? ruta.slice(coleccion.length + 1),
        });
      }
    }
    return { datos: resultados, siguienteCursor: null };
  }

  async atomic(operacion) {
    const instantanea = new Map();
    for (const [clave, valor] of this.datos.entries()) {
      instantanea.set(clave, JSON.parse(JSON.stringify(valor)));
    }

    const resultado = await operacion({
      get: async (ruta) => {
        const doc = instantanea.get(ruta);
        return doc ? JSON.parse(JSON.stringify(doc)) : null;
      },
      set: (ruta, valor) => {
        instantanea.set(ruta, JSON.parse(JSON.stringify(valor)));
      },
      delete: (ruta) => {
        instantanea.delete(ruta);
      },
    });

    this.datos = instantanea;
    return resultado;
  }
}

function crearDatosPrueba() {
  const almacen = new AlmacenEnMemoria();
  const terminos = {
    documentoId: 'terminos_condiciones_helpi',
    versionTerminos: VERSION_TERMINOS_VIGENTE,
    versionPrivacidad: VERSION_PRIVACIDAD_VIGENTE,
    fechaAceptacion: '2026-11-10T12:00:00.000Z',
  };

  almacen.datos.set('usuarios/uid_solicitante', {
    uid: 'uid_solicitante',
    nombre: 'Ana Solicitante',
    correo: 'ana@helpi.ec',
    rol: 'solicitante',
    perfilCompleto: true,
    estadoProveedor: null,
    terminosAceptados: { ...terminos, uid: 'uid_solicitante' },
  });

  almacen.datos.set('usuarios/uid_aprobado', {
    uid: 'uid_aprobado',
    nombre: 'Pedro Proveedor',
    correo: 'pedro@helpi.ec',
    rol: 'solicitante',
    perfilCompleto: true,
    estadoProveedor: 'aprobado',
    terminosAceptados: { ...terminos, uid: 'uid_aprobado' },
  });

  almacen.datos.set('billeteras/uid_aprobado', {
    uid: 'uid_aprobado',
    disponibleCentavos: 1000,
    retenidoCentavos: 0,
  });

  almacen.datos.set('usuarios/uid_admin', {
    uid: 'uid_admin',
    nombre: 'Admin Helpi',
    correo: 'admin@helpi.ec',
    rol: 'solicitante',
    perfilCompleto: true,
    esAdmin: true,
    terminosAceptados: { ...terminos, uid: 'uid_admin' },
  });

  almacen.datos.set('solicitudes/sol_publicada_1', {
    id: 'sol_publicada_1',
    solicitanteUid: 'uid_solicitante',
    prestadorUid: null,
    titulo: 'Ayuda con instalación de red',
    descripcion: 'Necesito configurar un router doméstico y cableado.',
    categoria: 'Soporte técnico',
    ciudad: 'Riobamba',
    ciudadNormalizada: 'riobamba',
    sector: 'Centro',
    horario: '15:00 a 17:00',
    fechaServicio: '2099-01-15T15:00:00.000Z',
    montoCentavos: 2500,
    ubicacion: { latitud: -1.6636, longitud: -78.6546 },
    estado: 'Publicada',
    creada: '2026-11-10T12:00:00.000Z',
    version: 1,
  });

  almacen.datos.set('notificaciones/notif_1', {
    id: 'notif_1',
    uid: 'uid_aprobado',
    destinatarioUid: 'uid_aprobado',
    tipo: 'aviso_admin',
    titulo: 'Bienvenido',
    mensaje: 'Tu cuenta fue verificada.',
    leida: false,
    fechaLectura: null,
    creada: '2026-11-10T12:05:00.000Z',
  });

  almacen.datos.set('solicitudes_proveedor/uid_solicitante', {
    id: 'uid_solicitante',
    uid: 'uid_solicitante',
    nombre: 'Ana Solicitante',
    estado: 'pendiente',
    enviada: '2026-11-10T12:10:00.000Z',
  });

  const authFalso = {
    verifyIdToken: async (token) => {
      if (token === 'token_solicitante') return { uid: 'uid_solicitante' };
      if (token === 'token_aprobado') return { uid: 'uid_aprobado' };
      if (token === 'token_admin') {
        return { uid: 'uid_admin', admin: true, email: 'admin@helpi.ec' };
      }
      throw new Error('Token inválido');
    },
  };

  return { almacen, authFalso };
}

async function iniciarServidor(envOverrides = {}) {
  const respaldos = {};
  for (const [clave, valor] of Object.entries(envOverrides)) {
    respaldos[clave] = process.env[clave];
    if (valor === undefined) {
      delete process.env[clave];
    } else {
      process.env[clave] = valor;
    }
  }

  const { almacen, authFalso } = crearDatosPrueba();
  const app = crearAplicacion({ almacen, auth: authFalso, db: {} });
  const servidor = await new Promise((resolve) => {
    const s = http.createServer(app);
    s.listen(0, '127.0.0.1', () => resolve(s));
  });

  const direccion = servidor.address();
  const baseUrl = `http://127.0.0.1:${direccion.port}`;

  return {
    baseUrl,
    cerrar: async () => {
      await new Promise((resolve) => servidor.close(resolve));
      for (const [clave, anterior] of Object.entries(respaldos)) {
        if (anterior === undefined) {
          delete process.env[clave];
        } else {
          process.env[clave] = anterior;
        }
      }
    },
  };
}

test('CORS en desarrollo permite puertos aleatorios de Flutter Web en localhost/127.0.0.1 y rechaza orígenes externos', async (t) => {
  const srv = await iniciarServidor({
    NODE_ENV: 'development',
    CORS_ORIGINS: 'http://localhost:5000',
    CORS_ALLOW_LOCALHOST: undefined,
  });
  t.after(srv.cerrar);

  for (const origen of [
    'http://localhost:5000',
    'http://localhost:56077',
    'http://127.0.0.1:41234',
  ]) {
    const opt = await fetch(`${srv.baseUrl}/api/perfil`, {
      method: 'OPTIONS',
      headers: {
        Origin: origen,
        'Access-Control-Request-Method': 'PATCH',
        'Access-Control-Request-Headers': 'Authorization,Content-Type,Accept',
      },
    });
    assert.equal(opt.status, 204, `OPTIONS debe responder 204 para ${origen}`);
    assert.equal(opt.headers.get('access-control-allow-origin'), origen);
  }

  const externo = await fetch(`${srv.baseUrl}/api/perfil`, {
    method: 'OPTIONS',
    headers: { Origin: 'https://origen-externo.test' },
  });
  assert.equal(externo.status, 403);
  assert.equal(externo.headers.get('access-control-allow-origin'), null);
});

test('CORS en producción restringe a CORS_ORIGINS salvo si se habilita localhost explícitamente', async (t) => {
  const srvEstricto = await iniciarServidor({
    NODE_ENV: 'production',
    CORS_ORIGINS: 'https://helpi.app',
    CORS_ALLOW_LOCALHOST: undefined,
  });
  t.after(srvEstricto.cerrar);

  const bloqueado = await fetch(`${srvEstricto.baseUrl}/api/perfil`, {
    method: 'OPTIONS',
    headers: { Origin: 'http://localhost:56077' },
  });
  assert.equal(bloqueado.status, 403);

  const permitido = await fetch(`${srvEstricto.baseUrl}/api/perfil`, {
    method: 'OPTIONS',
    headers: { Origin: 'https://helpi.app' },
  });
  assert.equal(permitido.status, 204);
  assert.equal(
    permitido.headers.get('access-control-allow-origin'),
    'https://helpi.app',
  );

  const srvConWildcardLocal = await iniciarServidor({
    NODE_ENV: 'production',
    CORS_ORIGINS: 'https://helpi.app,http://localhost:*',
    CORS_ALLOW_LOCALHOST: undefined,
  });
  t.after(srvConWildcardLocal.cerrar);

  const localOk = await fetch(`${srvConWildcardLocal.baseUrl}/api/perfil`, {
    method: 'OPTIONS',
    headers: { Origin: 'http://localhost:58912' },
  });
  assert.equal(localOk.status, 204);
  assert.equal(
    localOk.headers.get('access-control-allow-origin'),
    'http://localhost:58912',
  );
});

test('Endpoints de perfil, notificaciones, admin y cambio de rol Solicitante <-> Prestador funcionan respetando permisos', async (t) => {
  const srv = await iniciarServidor({ NODE_ENV: 'development' });
  t.after(srv.cerrar);

  const origenWeb = 'http://localhost:54321';
  const headersJson = (token) => ({
    Origin: origenWeb,
    Authorization: `Bearer ${token}`,
    'Content-Type': 'application/json',
    Accept: 'application/json',
  });

  // 1. Estado público y rutas protegidas
  const estado = await fetch(`${srv.baseUrl}/api/estado`, {
    headers: { Origin: origenWeb },
  });
  assert.equal(estado.status, 200);
  assert.equal(estado.headers.get('access-control-allow-origin'), origenWeb);

  const perfilAprobado = await fetch(`${srv.baseUrl}/api/perfil`, {
    headers: headersJson('token_aprobado'),
  });
  assert.equal(perfilAprobado.status, 200);
  const cuerpoPerfil = await perfilAprobado.json();
  assert.equal(cuerpoPerfil.datos.estadoProveedor, 'aprobado');

  const sinLeer = await fetch(`${srv.baseUrl}/api/notificaciones/sin-leer`, {
    headers: headersJson('token_aprobado'),
  });
  assert.equal(sinLeer.status, 200);
  assert.equal((await sinLeer.json()).total, 1);

  const avisos = await fetch(
    `${srv.baseUrl}/api/notificaciones/avisos-pendientes`,
    { headers: headersJson('token_aprobado') },
  );
  assert.equal(avisos.status, 200);
  assert.equal((await avisos.json()).datos.length, 1);

  // 2. Permisos de admin en /api/admin/proveedores/solicitudes
  const adminDenegado = await fetch(
    `${srv.baseUrl}/api/admin/proveedores/solicitudes`,
    { headers: headersJson('token_aprobado') },
  );
  assert.equal(adminDenegado.status, 403);

  const adminOk = await fetch(
    `${srv.baseUrl}/api/admin/proveedores/solicitudes`,
    { headers: headersJson('token_admin') },
  );
  assert.equal(adminOk.status, 200);
  assert.equal((await adminOk.json()).datos.length, 1);

  // 3. Solicitante NO aprobado no puede cambiar a rol prestador (403)
  const cambioBloqueado = await fetch(`${srv.baseUrl}/api/perfil`, {
    method: 'PATCH',
    headers: headersJson('token_solicitante'),
    body: JSON.stringify({ rol: 'prestador' }),
  });
  assert.equal(cambioBloqueado.status, 403);

  // 4. Proveedor aprobado puede cambiar Solicitante -> Prestador, operar y volver a Solicitante
  const cambioPrestador = await fetch(`${srv.baseUrl}/api/perfil`, {
    method: 'PATCH',
    headers: headersJson('token_aprobado'),
    body: JSON.stringify({ rol: 'prestador' }),
  });
  assert.equal(cambioPrestador.status, 200);
  assert.equal((await cambioPrestador.json()).datos.rol, 'prestador');

  const disponibles = await fetch(`${srv.baseUrl}/api/solicitudes?ciudad=Riobamba`, {
    headers: headersJson('token_aprobado'),
  });
  assert.equal(disponibles.status, 200);
  assert.equal((await disponibles.json()).datos.length, 1);

  const aceptar = await fetch(
    `${srv.baseUrl}/api/solicitudes/sol_publicada_1/aceptar`,
    {
      method: 'POST',
      headers: headersJson('token_aprobado'),
      body: JSON.stringify({}),
    },
  );
  assert.equal(aceptar.status, 200);
  assert.equal((await aceptar.json()).estado, 'Aceptada');

  const volverSolicitante = await fetch(`${srv.baseUrl}/api/perfil`, {
    method: 'PATCH',
    headers: headersJson('token_aprobado'),
    body: JSON.stringify({ rol: 'solicitante' }),
  });
  assert.equal(volverSolicitante.status, 200);
  assert.equal((await volverSolicitante.json()).datos.rol, 'solicitante');

  // 5. Administrador puede cambiar a rol prestador y volver sin verificación previa
  const adminAPrestador = await fetch(`${srv.baseUrl}/api/perfil`, {
    method: 'PATCH',
    headers: headersJson('token_admin'),
    body: JSON.stringify({ rol: 'prestador' }),
  });
  assert.equal(adminAPrestador.status, 200);
  assert.equal((await adminAPrestador.json()).datos.rol, 'prestador');

  const adminASolicitante = await fetch(`${srv.baseUrl}/api/perfil`, {
    method: 'PATCH',
    headers: headersJson('token_admin'),
    body: JSON.stringify({ rol: 'solicitante' }),
  });
  assert.equal(adminASolicitante.status, 200);
  assert.equal((await adminASolicitante.json()).datos.rol, 'solicitante');
});

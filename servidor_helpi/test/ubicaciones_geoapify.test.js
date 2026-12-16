'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const { crearAplicacion } = require('../src/aplicacion');
const {
  ServicioGeoapify,
  normalizarConsulta,
  detectarCiudadExplicita,
  normalizarFeatureGeoapify,
} = require('../src/geoapify');
const {
  ServicioHelpi,
  VERSION_TERMINOS_VIGENTE,
  VERSION_PRIVACIDAD_VIGENTE,
  DOCUMENTO_TERMINOS_ID,
} = require('../src/dominio');

class AlmacenMemoria {
  constructor() {
    this.datos = new Map();
  }
  async get(ruta) {
    const v = this.datos.get(ruta);
    return v ? structuredClone(v) : null;
  }
  async set(ruta, valor) {
    this.datos.set(ruta, structuredClone(valor));
  }
  async delete(ruta) {
    this.datos.delete(ruta);
  }
  async list() {
    return { datos: [], siguienteCursor: null };
  }
  async atomic(op) {
    return op({
      get: (r) => this.get(r),
      set: (r, v) => this.set(r, v),
      delete: (r) => this.delete(r),
    });
  }
}

function featureGeo({
  name,
  street = '',
  suburb = '',
  city = 'Riobamba',
  state = 'Chimborazo',
  category = '',
  resultType = 'amenity',
  lat,
  lng,
  confidence = 0.85,
}) {
  return {
    type: 'Feature',
    geometry: { type: 'Point', coordinates: [lng, lat] },
    properties: {
      place_id: `pid_${name}_${lat}_${lng}`,
      name,
      street,
      suburb,
      city,
      state,
      category,
      result_type: resultType,
      rank: { confidence },
    },
  };
}

test('Normalización de consultas, siglas ESPOCH/UNACH, abreviaturas y detección de ciudad', () => {
  const espoch = normalizarConsulta('  espoch  ');
  assert.equal(espoch.siglaDetectada, 'ESPOCH');
  assert.equal(espoch.expandido, 'Escuela Superior Politécnica de Chimborazo');

  const unach = normalizarConsulta('UNACH');
  assert.equal(unach.siglaDetectada, 'UNACH');
  assert.equal(unach.expandido, 'Universidad Nacional de Chimborazo');

  const av = normalizarConsulta('Av. 11 de Noviembre');
  assert.equal(av.normalizado, 'Avenida 11 de Noviembre');

  assert.equal(detectarCiudadExplicita('parque la carolina quito')?.nombre, 'Quito');
  assert.equal(detectarCiudadExplicita('avenida 11 de noviembre'), null);
});

test('Priorización urbana en Riobamba: 11 de Noviembre y Sucre no desvían a parroquias lejanas, y respeta otra ciudad explícita', async () => {
  const llamadas = [];
  const geoapify = new ServicioGeoapify({
    apiKey: 'clave_prueba_geoapify_123456',
    fetchFn: async (url) => {
      llamadas.push(new URL(url));
      const text = new URL(url).searchParams.get('text') || '';
      if (text.includes('11 de Noviembre')) {
        return {
          ok: true,
          status: 200,
          json: async () => ({
            features: [
              featureGeo({
                name: 'Vía Chambo - Quimiag',
                street: '11 de Noviembre',
                city: 'Quimiag',
                resultType: 'street',
                lat: -1.662,
                lng: -78.56,
                confidence: 0.9,
              }),
              featureGeo({
                name: 'Avenida 11 de Noviembre',
                street: 'Avenida 11 de Noviembre',
                suburb: 'Lizarzaburu',
                city: 'Riobamba',
                resultType: 'street',
                lat: -1.6622,
                lng: -78.665,
                confidence: 0.88,
              }),
            ],
          }),
        };
      }
      if (text.includes('Quito')) {
        return {
          ok: true,
          status: 200,
          json: async () => ({
            features: [
              featureGeo({
                name: 'Parque La Carolina',
                street: 'Avenida Amazonas',
                city: 'Quito',
                state: 'Pichincha',
                category: 'leisure.park',
                lat: -0.184,
                lng: -78.485,
              }),
            ],
          }),
        };
      }
      return { ok: true, status: 200, json: async () => ({ features: [] }) };
    },
  });

  const resRiobamba = await geoapify.autocompletar('u1', {
    q: 'Av. 11 de Noviembre',
    ciudad: 'Riobamba',
    lat: '-1.6636',
    lng: '-78.6546',
  });
  assert.equal(resRiobamba.datos[0].nombre, 'Avenida 11 de Noviembre');
  assert.equal(resRiobamba.datos[0].ciudad, 'Riobamba');
  assert.ok(!resRiobamba.datos[0].subtitulo.includes('Avenida 11 de Noviembre'));

  // Ciudad explícita distinta ("Quito") no se sobrescribe con Riobamba
  const resQuito = await geoapify.autocompletar('u1', {
    q: 'Parque La Carolina Quito',
    ciudad: 'Riobamba',
    lat: '-1.6636',
    lng: '-78.6546',
  });
  assert.equal(resQuito.datos[0].ciudad, 'Quito');
  assert.equal(resQuito.datos[0].tipo, 'parque');
});

test('Endpoints HTTP /api/ubicaciones/* validan autenticación, parámetros, errores HTTP y clave ausente', async () => {
  const almacen = new AlmacenMemoria();
  await almacen.set('usuarios/u1', {
    uid: 'u1',
    nombre: 'Ana',
    rol: 'solicitante',
    perfilCompleto: true,
    terminosAceptados: {
      uid: 'u1',
      documentoId: DOCUMENTO_TERMINOS_ID,
      versionTerminos: VERSION_TERMINOS_VIGENTE,
      versionPrivacidad: VERSION_PRIVACIDAD_VIGENTE,
      fechaAceptacion: '2026-11-01T10:00:00.000Z',
    },
  });

  let statusSimulado = 200;
  const geoapify = new ServicioGeoapify({
    apiKey: 'clave_prueba_geoapify_123456',
    fetchFn: async (url) => {
      if (statusSimulado !== 200) {
        return { ok: false, status: statusSimulado, json: async () => ({}) };
      }
      if (url.includes('/reverse')) {
        return {
          ok: true,
          status: 200,
          json: async () => ({
            features: [
              featureGeo({
                name: 'ESPOCH',
                street: 'Av. Panamericana Sur',
                suburb: 'Espoch',
                city: 'Riobamba',
                category: 'education.university',
                lat: -1.6552,
                lng: -78.6789,
              }),
            ],
          }),
        };
      }
      return {
        ok: true,
        status: 200,
        json: async () => ({
          features: [
            featureGeo({
              name: 'Escuela Superior Politécnica de Chimborazo',
              street: 'Av. Panamericana Sur',
              suburb: 'Espoch',
              city: 'Riobamba',
              category: 'education.university',
              lat: -1.6552,
              lng: -78.6789,
            }),
          ],
        }),
      };
    },
  });

  const servicio = new ServicioHelpi(almacen);
  const auth = {
    verifyIdToken: async (tok) => {
      if (tok !== 'tok_u1') throw new Error('inválido');
      return { uid: 'u1', email: 'u1@helpi.ec' };
    },
  };
  const app = crearAplicacion({ almacen, auth, servicio, geoapify });
  const srv = await new Promise((r) => {
    const s = app.listen(0, '127.0.0.1', () => r(s));
  });
  const base = `http://127.0.0.1:${srv.address().port}`;

  try {
    // Sin token -> 401
    const sinAuth = await fetch(`${base}/api/ubicaciones/autocompletar?q=ESPOCH`);
    assert.equal(sinAuth.status, 401);

    // Consulta < 3 chars en autocompletar -> 400
    const corta = await fetch(`${base}/api/ubicaciones/autocompletar?q=Es`, {
      headers: { Authorization: 'Bearer tok_u1' },
    });
    assert.equal(corta.status, 400);

    // Coordenadas inválidas en inversa -> 400
    const coordInv = await fetch(`${base}/api/ubicaciones/inversa?lat=999&lng=-78`, {
      headers: { Authorization: 'Bearer tok_u1' },
    });
    assert.equal(coordInv.status, 400);

    // Autocompletar sigla ESPOCH -> 200
    const okAuto = await fetch(
      `${base}/api/ubicaciones/autocompletar?q=ESPOCH&ciudad=Riobamba&lat=-1.6636&lng=-78.6546`,
      { headers: { Authorization: 'Bearer tok_u1' } },
    );
    assert.equal(okAuto.status, 200);
    const jsonAuto = await okAuto.json();
    assert.equal(jsonAuto.datos.length, 1);
    assert.equal(jsonAuto.datos[0].tipo, 'universidad');

    // Inversa -> 200
    const okInv = await fetch(
      `${base}/api/ubicaciones/inversa?lat=-1.6552&lng=-78.6789`,
      { headers: { Authorization: 'Bearer tok_u1' } },
    );
    assert.equal(okInv.status, 200);
    const jsonInv = await okInv.json();
    assert.equal(jsonInv.datos.ciudad, 'Riobamba');
    assert.equal(jsonInv.datos.nombre, 'ESPOCH');

    // Error 429 de Geoapify -> 429 controlado sin exponer detalles internos
    statusSimulado = 429;
    const r429 = await fetch(`${base}/api/ubicaciones/buscar?q=Parque%20Sucre`, {
      headers: { Authorization: 'Bearer tok_u1' },
    });
    assert.equal(r429.status, 429);

    // Error 401 de Geoapify -> 503 sin exponer clave
    statusSimulado = 401;
    const r401 = await fetch(`${base}/api/ubicaciones/buscar?q=Parque%20Maldonado`, {
      headers: { Authorization: 'Bearer tok_u1' },
    });
    assert.equal(r401.status, 503);
  } finally {
    await new Promise((r) => srv.close(r));
  }

  // Sin clave configurada -> 503 controlado
  const sinClave = new ServicioGeoapify({ apiKey: '' });
  await assert.rejects(
    () => sinClave.buscar('u1', { q: 'ESPOCH' }),
    (err) => err.estado === 503,
  );
});

test('buscar ESPOCH combina autocomplete, descarta centro de ciudad genérico y normaliza calle cuando name === city', async () => {
  const geo = new ServicioGeoapify({
    apiKey: 'clave_prueba_geoapify_123456',
    fetchFn: async (url) => {
      if (url.includes('/autocomplete')) {
        return {
          ok: true,
          status: 200,
          json: async () => ({
            features: [
              featureGeo({
                name: 'Escuela Superior Politécnica de Chimborazo',
                street: 'Avenida Canónigo Ramos',
                city: 'Riobamba',
                category: 'education.university',
                lat: -1.65446,
                lng: -78.67989,
              }),
            ],
          }),
        };
      }
      return {
        ok: true,
        status: 200,
        json: async () => ({
          features: [
            featureGeo({
              name: 'Escuela San Luis',
              city: 'Riobamba',
              result_type: 'amenity',
              lat: -1.70867,
              lng: -78.64584,
            }),
            featureGeo({
              name: 'Riobamba',
              city: 'Riobamba',
              result_type: 'city',
              lat: -1.67328,
              lng: -78.64825,
            }),
          ],
        }),
      };
    },
  });

  const res = await geo.buscar('u1', {
    q: 'ESPOCH',
    ciudad: 'Riobamba',
    lat: -1.6636,
    lng: -78.6546,
    limite: 5,
  });
  assert.equal(res.datos[0].nombre, 'Escuela Superior Politécnica de Chimborazo');
  assert.ok(!res.datos.some((d) => d.tipo === 'ciudad' && d.nombre === 'Riobamba'));

  // Cuando Geoapify entrega name === city pero con street, usa la calle como nombre.
  const calleNorm = normalizarFeatureGeoapify(
    featureGeo({
      name: 'Riobamba',
      street: 'Avenida Daniel León Borja',
      city: 'Riobamba',
      result_type: 'street',
      lat: -1.66984,
      lng: -78.65357,
    }),
    { latitud: -1.6636, longitud: -78.6546 },
  );
  assert.equal(calleNorm.nombre, 'Avenida Daniel León Borja');
  assert.equal(calleNorm.calle, 'Avenida Daniel León Borja');
});

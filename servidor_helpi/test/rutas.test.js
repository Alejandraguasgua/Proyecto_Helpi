'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { crearRuteador } = require('../src/rutas');

const origen = { latitud: -1.6636, longitud: -78.6546 };
const destino = { latitud: -1.6710, longitud: -78.6470 };

test('Ruta: usa OSRM y convierte [lng, lat] a [lat, lng]', async () => {
  let llamadas = 0;
  const fetchFn = async (url) => {
    llamadas++;
    assert.match(url, /route\/v1\/driving\/-78\.6546,-1\.6636;-78\.647,-1\.671/);
    return {
      ok: true,
      status: 200,
      json: async () => ({
        code: 'Ok',
        routes: [{
          distance: 1523.4,
          duration: 245.7,
          geometry: { coordinates: [[-78.6546, -1.6636], [-78.65, -1.667], [-78.647, -1.671]] },
        }],
      }),
    };
  };

  const ruteador = crearRuteador({ fetchFn, base: 'http://osrm.prueba' });
  const ruta = await ruteador.calcular(origen, destino);

  assert.equal(ruta.fuente, 'osrm');
  assert.equal(ruta.distanciaMetros, 1523);
  assert.equal(ruta.duracionSegundos, 246);
  assert.deepEqual(ruta.puntos[0], [-1.6636, -78.6546]);

  // La segunda consulta igual sale de la caché.
  await ruteador.calcular(origen, destino);
  assert.equal(llamadas, 1);
});

test('Ruta: si OSRM falla devuelve una línea recta con tiempo estimado', async () => {
  const ruteador = crearRuteador({
    fetchFn: async () => { throw new Error('sin internet'); },
  });
  const ruta = await ruteador.calcular(origen, destino);

  assert.equal(ruta.fuente, 'linea_recta');
  assert.equal(ruta.puntos.length, 2);
  assert.ok(ruta.distanciaMetros > 1000 && ruta.distanciaMetros < 2000);
  assert.ok(ruta.duracionSegundos >= 120);
});

'use strict';

// Ruta por calles entre dos puntos, para mostrarla DENTRO de la app.
//
// Usa OSRM (gratis, sin clave). Por defecto el servidor público de demostración
// https://router.project-osrm.org (uso ligero). Se puede cambiar con OSRM_URL
// en el .env si el equipo monta su propio servidor OSRM.
//
// Si OSRM no responde, devuelve una línea recta con un tiempo estimado,
// para que la pantalla nunca se quede vacía.

const FACTOR_CALLES = 1.35;
const VELOCIDAD_CIUDAD_KMH = 25;
const DURACION_CACHE_MS = 10 * 60 * 1000;

function distanciaMetros(a, b) {
  const radio = 6371000;
  const rad = (g) => (g * Math.PI) / 180;
  const dLat = rad(b.latitud - a.latitud);
  const dLng = rad(b.longitud - a.longitud);
  const h =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(rad(a.latitud)) * Math.cos(rad(b.latitud)) * Math.sin(dLng / 2) ** 2;
  return 2 * radio * Math.asin(Math.sqrt(h));
}

function lineaRecta(origen, destino) {
  const recta = distanciaMetros(origen, destino);
  const metros = Math.round(recta * FACTOR_CALLES);
  return {
    fuente: 'linea_recta',
    distanciaMetros: metros,
    duracionSegundos: Math.max(120, Math.round((metros / 1000 / VELOCIDAD_CIUDAD_KMH) * 3600)),
    puntos: [
      [origen.latitud, origen.longitud],
      [destino.latitud, destino.longitud],
    ],
  };
}

function crearRuteador({ fetchFn = globalThis.fetch, base = process.env.OSRM_URL } = {}) {
  const servidor = (base || 'https://router.project-osrm.org').replace(/\/+$/, '');
  const cache = new Map();

  return {
    async calcular(origen, destino) {
      const clave = [origen.latitud, origen.longitud, destino.latitud, destino.longitud]
        .map((n) => n.toFixed(5))
        .join(',');

      const guardada = cache.get(clave);
      if (guardada && guardada.expira > Date.now()) return guardada.ruta;

      let ruta;
      try {
        const url =
          `${servidor}/route/v1/driving/` +
          `${origen.longitud},${origen.latitud};${destino.longitud},${destino.latitud}` +
          '?overview=full&geometries=geojson';

        const respuesta = await fetchFn(url, {
          headers: { 'User-Agent': 'Helpi/1.0 (proyecto estudiantil)' },
          signal: AbortSignal.timeout(8000),
        });
        const datos = await respuesta.json();
        const primera = datos?.routes?.[0];

        if (!respuesta.ok || datos.code !== 'Ok' || !primera) {
          throw new Error(datos?.message || `OSRM respondió ${respuesta.status}`);
        }

        ruta = {
          fuente: 'osrm',
          distanciaMetros: Math.round(primera.distance),
          duracionSegundos: Math.round(primera.duration),
          // GeoJSON viene como [longitud, latitud]; la app usa [latitud, longitud].
          puntos: primera.geometry.coordinates.map(([lng, lat]) => [lat, lng]),
        };
      } catch (error) {
        console.warn('No se pudo calcular la ruta con OSRM:', error.message);
        return lineaRecta(origen, destino); // no se guarda: se reintenta luego
      }

      cache.set(clave, { ruta, expira: Date.now() + DURACION_CACHE_MS });
      if (cache.size > 500) cache.delete(cache.keys().next().value);
      return ruta;
    },
  };
}

module.exports = { crearRuteador, lineaRecta, distanciaMetros };

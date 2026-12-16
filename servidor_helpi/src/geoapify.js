'use strict';

const { ErrorHelpi, exigir, distanciaKm } = require('./dominio');

const GEOAPIFY_BASE_URL = 'https://api.geoapify.com';
const TIMEOUT_MS = 8000;
const TTL_CACHE_MS = 60 * 1000;
const MAX_CACHE_ENTRADAS = 250;

const CENTROS_CIUDADES_EC = Object.freeze({
  riobamba: { nombre: 'Riobamba', latitud: -1.6636, longitud: -78.6546 },
  quito: { nombre: 'Quito', latitud: -0.1807, longitud: -78.4678 },
  cuenca: { nombre: 'Cuenca', latitud: -2.9001, longitud: -79.0059 },
  guayaquil: { nombre: 'Guayaquil', latitud: -2.1894, longitud: -79.8891 },
  ambato: { nombre: 'Ambato', latitud: -1.2491, longitud: -78.6168 },
  latacunga: { nombre: 'Latacunga', latitud: -0.9346, longitud: -78.6155 },
  ibarra: { nombre: 'Ibarra', latitud: 0.3517, longitud: -78.1223 },
  loja: { nombre: 'Loja', latitud: -3.9931, longitud: -79.2042 },
  manta: { nombre: 'Manta', latitud: -0.9677, longitud: -80.7089 },
  machala: { nombre: 'Machala', latitud: -3.2581, longitud: -79.9554 },
  portoviejo: { nombre: 'Portoviejo', latitud: -1.0546, longitud: -80.4545 },
  'santo domingo': {
    nombre: 'Santo Domingo',
    latitud: -0.253,
    longitud: -79.1754,
  },
  guaranda: { nombre: 'Guaranda', latitud: -1.5926, longitud: -79.0009 },
});

const EXPANSION_SIGLAS = Object.freeze({
  espoch: 'Escuela Superior Politécnica de Chimborazo',
  unach: 'Universidad Nacional de Chimborazo',
  epn: 'Escuela Politécnica Nacional',
  uce: 'Universidad Central del Ecuador',
  espe: 'Universidad de las Fuerzas Armadas ESPE',
  utpl: 'Universidad Técnica Particular de Loja',
});

function quitarTildes(valor) {
  return String(valor || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .replace(/\s+/g, ' ')
    .trim();
}

function normalizarConsulta(textoCrudo) {
  let texto = String(textoCrudo || '')
    .replace(/\s+/g, ' ')
    .trim();

  // Normaliza variaciones comunes de abreviaturas viales.
  texto = texto
    .replace(/\bav\.?\s+/gi, 'Avenida ')
    .replace(/\bcll\.?\s+/gi, 'Calle ')
    .replace(/\bcdla\.?\s+/gi, 'Ciudadela ')
    .replace(/\burb\.?\s+/gi, 'Urbanización ')
    .replace(/\bdr\.?\s+/gi, 'Doctor ')
    .replace(/\bgral\.?\s+/gi, 'General ')
    .replace(/\s+/g, ' ')
    .trim();

  const clave = quitarTildes(texto);
  let expandido = texto;
  let siglaDetectada = null;

  for (const [sigla, nombreCompleto] of Object.entries(EXPANSION_SIGLAS)) {
    const regex = new RegExp(`(^|\\s)${sigla}(\\s|$)`, 'i');
    if (regex.test(clave)) {
      siglaDetectada = sigla.toUpperCase();
      expandido = texto.replace(
        new RegExp(`(^|\\s)${sigla}(\\s|$)`, 'gi'),
        `$1${nombreCompleto}$2`,
      );
      break;
    }
  }

  return {
    original: String(textoCrudo || '').trim(),
    normalizado: texto,
    expandido: expandido.replace(/\s+/g, ' ').trim(),
    claveNormalizada: quitarTildes(texto),
    siglaDetectada,
  };
}

function detectarCiudadExplicita(claveNormalizada) {
  for (const [clave, info] of Object.entries(CENTROS_CIUDADES_EC)) {
    const regex = new RegExp(`(^|\\s|,)${clave}(\\s|,|$)`, 'i');
    if (regex.test(claveNormalizada)) {
      return info;
    }
  }
  return null;
}

function clasificarTipo(props = {}) {
  const categoria = String(props.category || '').toLowerCase();
  const tipoResultado = String(props.result_type || '').toLowerCase();
  const nombreNorm = quitarTildes(props.name || props.address_line1 || '');

  if (
    categoria.includes('university') ||
    categoria.includes('college') ||
    nombreNorm.includes('universidad') ||
    nombreNorm.includes('politecnica') ||
    nombreNorm.includes('espoch') ||
    nombreNorm.includes('unach')
  ) {
    return 'universidad';
  }
  if (
    categoria.includes('hospital') ||
    categoria.includes('clinic') ||
    nombreNorm.includes('hospital')
  ) {
    return 'hospital';
  }
  if (
    categoria.includes('shopping') ||
    categoria.includes('mall') ||
    nombreNorm.includes('shopping') ||
    nombreNorm.includes('centro comercial')
  ) {
    return 'comercial';
  }
  if (categoria.includes('park') || nombreNorm.includes('parque')) {
    return 'parque';
  }
  if (
    categoria.includes('bus') ||
    categoria.includes('transport') ||
    nombreNorm.includes('terminal')
  ) {
    return 'terminal';
  }
  if (tipoResultado === 'street' || props.street) {
    return 'calle';
  }
  if (tipoResultado === 'suburb' || tipoResultado === 'district') {
    return 'sector';
  }
  if (tipoResultado === 'city' || tipoResultado === 'county') {
    return 'ciudad';
  }
  return 'lugar';
}

function limpiarPartesUnicas(partes) {
  const vistos = new Set();
  const salida = [];
  for (const parte of partes) {
    const limpia = String(parte || '').trim();
    if (!limpia) continue;
    const clave = quitarTildes(limpia);
    if (!clave || vistos.has(clave)) continue;
    vistos.add(clave);
    salida.push(limpia);
  }
  return salida;
}

function normalizarFeatureGeoapify(feature, puntoReferencia) {
  if (!feature || typeof feature !== 'object') return null;

  const props = feature.properties || feature;
  const coords = feature.geometry?.coordinates;
  const lat = Number(
    Array.isArray(coords) && coords.length >= 2 ? coords[1] : props.lat,
  );
  const lng = Number(
    Array.isArray(coords) && coords.length >= 2 ? coords[0] : props.lon,
  );

  if (
    !Number.isFinite(lat) ||
    !Number.isFinite(lng) ||
    lat < -90 ||
    lat > 90 ||
    lng < -180 ||
    lng > 180
  ) {
    return null;
  }

  const ciudad = String(
    props.city || props.town || props.village || props.county || '',
  ).trim();
  const provincia = String(props.state || '').trim();
  const barrio = String(
    props.suburb || props.neighbourhood || props.district || '',
  ).trim();
  const calle = String(props.street || '').trim();
  const nombreLugar = String(props.name || '').trim();
  const linea1 = String(props.address_line1 || '').trim();

  const nombreEsCiudad =
    nombreLugar && ciudad && quitarTildes(nombreLugar) === quitarTildes(ciudad);
  const nombre =
    (nombreEsCiudad ? calle || barrio || nombreLugar : nombreLugar) ||
    calle ||
    barrio ||
    linea1 ||
    ciudad ||
    'Ubicación';

  // Evita duplicar la misma cadena entre título (nombre) y subtítulo/dirección.
  const partesSubtitulo = limpiarPartesUnicas([
    calle && quitarTildes(calle) !== quitarTildes(nombre) ? calle : '',
    barrio && quitarTildes(barrio) !== quitarTildes(nombre) ? barrio : '',
    ciudad && quitarTildes(ciudad) !== quitarTildes(nombre) ? ciudad : '',
    provincia &&
    quitarTildes(provincia) !== quitarTildes(nombre) &&
    quitarTildes(provincia) !== quitarTildes(ciudad)
      ? provincia
      : '',
  ]);

  const subtitulo =
    partesSubtitulo.join(', ') ||
    (ciudad && quitarTildes(ciudad) !== quitarTildes(nombre)
      ? `${ciudad}, Ecuador`
      : 'Ecuador');

  const sector =
    barrio ||
    (nombreLugar && quitarTildes(nombreLugar) !== quitarTildes(ciudad)
      ? nombreLugar
      : '') ||
    calle ||
    ciudad;

  const partesDireccion = limpiarPartesUnicas([
    calle,
    barrio && quitarTildes(barrio) !== quitarTildes(calle) ? barrio : '',
    ciudad && quitarTildes(ciudad) !== quitarTildes(calle) ? ciudad : '',
  ]);
  const direccion = partesDireccion.join(', ') || subtitulo;

  let distKm = null;
  if (
    puntoReferencia &&
    Number.isFinite(puntoReferencia.latitud) &&
    Number.isFinite(puntoReferencia.longitud)
  ) {
    distKm = Number(
      distanciaKm(
        {
          latitud: puntoReferencia.latitud,
          longitud: puntoReferencia.longitud,
        },
        { latitud: lat, longitud: lng },
      ).toFixed(2),
    );
  }

  return {
    id: String(
      props.place_id ||
        `${quitarTildes(nombre)}_${lat.toFixed(5)}_${lng.toFixed(5)}`,
    ),
    nombre,
    subtitulo,
    ciudad,
    sector,
    direccion,
    calle,
    barrio,
    tipo: clasificarTipo(props),
    latitud: lat,
    longitud: lng,
    distanciaKm: distKm,
    _rankScore: Number(props.rank?.confidence ?? 0.5),
  };
}

class ServicioGeoapify {
  constructor({ apiKey, fetchFn } = {}) {
    this._apiKeyFija = apiKey;
    this._fetch = fetchFn || globalThis.fetch;
    this._cache = new Map();
    this._contadoresUsuario = new Map();
  }

  get apiKey() {
    return String(
      this._apiKeyFija ?? process.env.GEOAPIFY_API_KEY ?? '',
    ).trim();
  }

  estaConfigurado() {
    return this.apiKey.length >= 10;
  }

  _verificarLimiteUsuario(uid) {
    if (!uid) return;
    const ahora = Date.now();
    let registro = this._contadoresUsuario.get(uid);
    if (!registro || registro.fin < ahora) {
      registro = { conteo: 0, fin: ahora + 60 * 1000 };
      this._contadoresUsuario.set(uid, registro);
    }
    registro.conteo += 1;
    if (registro.conteo > 60) {
      throw new ErrorHelpi(
        429,
        'Demasiadas búsquedas en poco tiempo. Espera unos segundos.',
      );
    }
  }

  _leerCache(clave) {
    const entrada = this._cache.get(clave);
    if (!entrada) return null;
    if (entrada.expira < Date.now()) {
      this._cache.delete(clave);
      return null;
    }
    return structuredClone(entrada.valor);
  }

  _guardarCache(clave, valor) {
    if (this._cache.size >= MAX_CACHE_ENTRADAS) {
      const primeraClave = this._cache.keys().next().value;
      if (primeraClave) this._cache.delete(primeraClave);
    }
    this._cache.set(clave, {
      expira: Date.now() + TTL_CACHE_MS,
      valor: structuredClone(valor),
    });
  }

  _resolverReferencia(parametros = {}, consultaNorm = null) {
    const ciudadExplicita = consultaNorm
      ? detectarCiudadExplicita(consultaNorm.claveNormalizada)
      : null;

    if (ciudadExplicita) {
      return {
        ciudadObjetivo: ciudadExplicita.nombre,
        ciudadExplicita: true,
        punto: {
          latitud: ciudadExplicita.latitud,
          longitud: ciudadExplicita.longitud,
        },
      };
    }

    const latRaw = parametros.latitud ?? parametros.lat;
    const lngRaw = parametros.longitud ?? parametros.lng;
    const lat = latRaw != null && latRaw !== '' ? Number(latRaw) : null;
    const lng = lngRaw != null && lngRaw !== '' ? Number(lngRaw) : null;
    const tieneCoord =
      lat != null &&
      lng != null &&
      Number.isFinite(lat) &&
      Number.isFinite(lng) &&
      lat >= -90 &&
      lat <= 90 &&
      lng >= -180 &&
      lng <= 180;

    const ciudadParam = String(parametros.ciudad || '').trim();
    const centroCiudad = CENTROS_CIUDADES_EC[quitarTildes(ciudadParam)] || null;

    return {
      ciudadObjetivo: centroCiudad?.nombre || ciudadParam || '',
      ciudadExplicita: false,
      punto: tieneCoord
        ? { latitud: lat, longitud: lng }
        : centroCiudad
          ? { latitud: centroCiudad.latitud, longitud: centroCiudad.longitud }
          : null,
    };
  }

  async _consultarGeoapify(ruta, queryParams) {
    if (!this.estaConfigurado()) {
      throw new ErrorHelpi(
        503,
        'El servicio de búsqueda de direcciones no está configurado.',
      );
    }

    const url = new URL(ruta, GEOAPIFY_BASE_URL);
    for (const [clave, valor] of Object.entries(queryParams)) {
      if (valor != null && String(valor).trim() !== '') {
        url.searchParams.set(clave, String(valor));
      }
    }
    url.searchParams.set('apiKey', this.apiKey);

    const controlador = new AbortController();
    const temporizador = setTimeout(() => controlador.abort(), TIMEOUT_MS);

    let respuesta;
    try {
      respuesta = await this._fetch(url.toString(), {
        method: 'GET',
        headers: { Accept: 'application/json' },
        signal: controlador.signal,
      });
    } catch (error) {
      clearTimeout(temporizador);
      if (error?.name === 'AbortError') {
        throw new ErrorHelpi(
          504,
          'La búsqueda tardó demasiado. Inténtalo nuevamente.',
        );
      }
      throw new ErrorHelpi(
        503,
        'No pudimos conectar con el servicio de direcciones.',
      );
    } finally {
      clearTimeout(temporizador);
    }

    if (respuesta.status === 400) {
      throw new ErrorHelpi(400, 'Los parámetros de búsqueda no son válidos.');
    }
    if (respuesta.status === 401 || respuesta.status === 403) {
      throw new ErrorHelpi(
        503,
        'El servicio de direcciones no está disponible temporalmente.',
      );
    }
    if (respuesta.status === 429) {
      throw new ErrorHelpi(
        429,
        'Demasiadas búsquedas en este momento. Espera unos segundos.',
      );
    }
    if (respuesta.status >= 500 || !respuesta.ok) {
      throw new ErrorHelpi(
        503,
        'No pudimos consultar direcciones en este momento. Inténtalo nuevamente.',
      );
    }

    try {
      return await respuesta.json();
    } catch (_) {
      throw new ErrorHelpi(
        502,
        'Respuesta inesperada del servicio de direcciones.',
      );
    }
  }

  _ordenarYDeduplicar(resultados, consultaNorm, referencia, limite) {
    const ciudadObjNorm = quitarTildes(referencia.ciudadObjetivo);
    const esConsultaSoloCiudad = Boolean(
      CENTROS_CIUDADES_EC[consultaNorm.claveNormalizada],
    );
    const terminos = consultaNorm.claveNormalizada
      .split(' ')
      .filter((t) => t.length >= 2);

    // Si el usuario buscó un lugar/calle y existen coincidencias específicas,
    // descarta respaldos genéricos del centro de la ciudad (ej. "Riobamba").
    const hayEspecificos = resultados.some((item) => item.tipo !== 'ciudad');
    const filtrados =
      !esConsultaSoloCiudad && hayEspecificos
        ? resultados.filter(
            (item) =>
              !(
                item.tipo === 'ciudad' &&
                ciudadObjNorm &&
                quitarTildes(item.nombre) === ciudadObjNorm
              ),
          )
        : resultados;

    const puntuados = filtrados.map((item) => {
      let puntaje = item._rankScore || 0.5;
      const ciudadItemNorm = quitarTildes(item.ciudad);
      const nombreItemNorm = quitarTildes(item.nombre);
      const subItemNorm = quitarTildes(item.subtitulo);

      // Coincidencia de ciudad objetivo (prioridad urbana).
      if (ciudadObjNorm) {
        if (ciudadItemNorm === ciudadObjNorm) {
          puntaje += 3.0;
        } else if (subItemNorm.includes(ciudadObjNorm)) {
          puntaje += 1.5;
        } else if (!referencia.ciudadExplicita) {
          puntaje -= 1.8;
        }
      }

      // Proximidad al punto de referencia (evita parroquias/cantones alejados).
      if (typeof item.distanciaKm === 'number') {
        if (item.distanciaKm <= 5) puntaje += 2.2;
        else if (item.distanciaKm <= 12) puntaje += 1.2;
        else if (item.distanciaKm <= 25) puntaje += 0.2;
        else if (!referencia.ciudadExplicita) puntaje -= 1.5;
      }

      // Coincidencia textual con nombre o sigla expandida.
      const textoExpandidoNorm = quitarTildes(consultaNorm.expandido);
      if (
        nombreItemNorm.includes(consultaNorm.claveNormalizada) ||
        nombreItemNorm.includes(textoExpandidoNorm)
      ) {
        puntaje += 2.6;
      } else {
        let coincidencias = 0;
        for (const t of terminos) {
          if (nombreItemNorm.includes(t) || subItemNorm.includes(t)) {
            coincidencias += 1;
          }
        }
        puntaje += coincidencias * 0.45;
      }

      // Cuando se busca una sigla universitaria (ej. ESPOCH / UNACH), evita
      // confundirla con escuelas primarias por coincidencia parcial con "Escuela".
      if (consultaNorm.siglaDetectada) {
        const siglaNorm = consultaNorm.siglaDetectada.toLowerCase();
        const coincideSigla =
          nombreItemNorm.includes(siglaNorm) ||
          nombreItemNorm.includes(textoExpandidoNorm) ||
          item.tipo === 'universidad';
        if (coincideSigla) {
          puntaje += 2.5;
        } else {
          puntaje -= 2.5;
        }
      }

      // Bonus para POIs relevantes (universidad, hospital, comercial, parque, terminal).
      if (
        ['universidad', 'hospital', 'comercial', 'parque', 'terminal'].includes(
          item.tipo,
        )
      ) {
        puntaje += 0.6;
      }

      return { item, puntaje };
    });

    puntuados.sort((a, b) => {
      if (b.puntaje !== a.puntaje) return b.puntaje - a.puntaje;
      const dA = a.item.distanciaKm ?? 99999;
      const dB = b.item.distanciaKm ?? 99999;
      return dA - dB;
    });

    const vistos = new Set();
    const salida = [];
    for (const { item } of puntuados) {
      const claveDedup = `${quitarTildes(item.nombre)}|${quitarTildes(item.ciudad)}|${item.latitud.toFixed(3)}|${item.longitud.toFixed(3)}`;
      if (vistos.has(claveDedup)) continue;
      vistos.add(claveDedup);
      const limpio = { ...item };
      delete limpio._rankScore;
      salida.push(limpio);
      if (salida.length >= limite) break;
    }
    return salida;
  }

  async _ejecutarBusquedaGeoapify(
    endpoint,
    textoBusqueda,
    referencia,
    limite,
  ) {
    const params = {
      text: textoBusqueda,
      lang: 'es',
      limit: String(Math.min(10, Math.max(limite * 2, 6))),
      filter: 'countrycode:ec',
      format: 'geojson',
    };

    if (referencia.punto) {
      params.bias = `proximity:${referencia.punto.longitud.toFixed(5)},${referencia.punto.latitud.toFixed(5)}`;
    }

    const cuerpo = await this._consultarGeoapify(endpoint, params);
    const features = Array.isArray(cuerpo?.features) ? cuerpo.features : [];
    return features
      .map((f) => normalizarFeatureGeoapify(f, referencia.punto))
      .filter(Boolean);
  }

  async autocompletar(uid, parametros = {}) {
    this._verificarLimiteUsuario(uid);

    const textoCrudo = String(parametros.q ?? parametros.texto ?? '').trim();
    exigir(
      textoCrudo.length >= 3 && textoCrudo.length <= 120,
      'Escribe entre 3 y 120 caracteres para buscar.',
      400,
    );

    const limite =
      parametros.limite == null || parametros.limite === ''
        ? 5
        : Number(parametros.limite);
    exigir(
      Number.isInteger(limite) && limite >= 1 && limite <= 5,
      'El límite de sugerencias debe estar entre 1 y 5.',
      400,
    );

    const consultaNorm = normalizarConsulta(textoCrudo);
    const referencia = this._resolverReferencia(parametros, consultaNorm);

    const claveCache = `auto|${consultaNorm.expandido}|${referencia.ciudadObjetivo}|${referencia.punto ? `${referencia.punto.latitud.toFixed(2)},${referencia.punto.longitud.toFixed(2)}` : ''}|${limite}`;
    const cacheado = this._leerCache(claveCache);
    if (cacheado) return cacheado;

    const textoConsulta =
      referencia.ciudadObjetivo &&
      !quitarTildes(consultaNorm.expandido).includes(
        quitarTildes(referencia.ciudadObjetivo),
      )
        ? `${consultaNorm.expandido}, ${referencia.ciudadObjetivo}`
        : consultaNorm.expandido;

    let candidatos = await this._ejecutarBusquedaGeoapify(
      '/v1/geocode/autocomplete',
      textoConsulta,
      referencia,
      limite,
    );

    // Respaldo complementario con Search solo cuando autocomplete devuelve pocos resultados locales.
    const locales = candidatos.filter(
      (c) =>
        !referencia.ciudadObjetivo ||
        quitarTildes(c.ciudad) === quitarTildes(referencia.ciudadObjetivo) ||
        (typeof c.distanciaKm === 'number' && c.distanciaKm <= 12),
    );

    if (locales.length < 2) {
      const complementarios = await this._ejecutarBusquedaGeoapify(
        '/v1/geocode/search',
        textoConsulta,
        referencia,
        limite,
      );
      candidatos = [...candidatos, ...complementarios];
    }

    const datos = this._ordenarYDeduplicar(
      candidatos,
      consultaNorm,
      referencia,
      limite,
    );

    const resultado = {
      datos,
      proveedor: 'geoapify',
      consultaNormalizada: consultaNorm.expandido,
    };
    this._guardarCache(claveCache, resultado);
    return resultado;
  }

  async buscar(uid, parametros = {}) {
    this._verificarLimiteUsuario(uid);

    const textoCrudo = String(parametros.q ?? parametros.texto ?? '').trim();
    exigir(
      textoCrudo.length >= 2 && textoCrudo.length <= 120,
      'Escribe entre 2 y 120 caracteres para buscar.',
      400,
    );

    const limite =
      parametros.limite == null || parametros.limite === ''
        ? 5
        : Number(parametros.limite);
    exigir(
      Number.isInteger(limite) && limite >= 1 && limite <= 5,
      'El límite de resultados debe estar entre 1 y 5.',
      400,
    );

    const consultaNorm = normalizarConsulta(textoCrudo);
    const referencia = this._resolverReferencia(parametros, consultaNorm);

    const claveCache = `buscar|${consultaNorm.expandido}|${referencia.ciudadObjetivo}|${referencia.punto ? `${referencia.punto.latitud.toFixed(2)},${referencia.punto.longitud.toFixed(2)}` : ''}|${limite}`;
    const cacheado = this._leerCache(claveCache);
    if (cacheado) return cacheado;

    const textoConsulta =
      referencia.ciudadObjetivo &&
      !quitarTildes(consultaNorm.expandido).includes(
        quitarTildes(referencia.ciudadObjetivo),
      )
        ? `${consultaNorm.expandido}, ${referencia.ciudadObjetivo}`
        : consultaNorm.expandido;

    let candidatos = await this._ejecutarBusquedaGeoapify(
      '/v1/geocode/search',
      textoConsulta,
      referencia,
      limite,
    );

    const especificosLocales = candidatos.filter(
      (c) =>
        c.tipo !== 'ciudad' &&
        (!referencia.ciudadObjetivo ||
          quitarTildes(c.ciudad) === quitarTildes(referencia.ciudadObjetivo) ||
          (typeof c.distanciaKm === 'number' && c.distanciaKm <= 12)),
    );

    if (consultaNorm.siglaDetectada || especificosLocales.length < 2) {
      const autoCandidatos = await this._ejecutarBusquedaGeoapify(
        '/v1/geocode/autocomplete',
        textoConsulta,
        referencia,
        limite,
      );
      candidatos = [...autoCandidatos, ...candidatos];
    }

    const datos = this._ordenarYDeduplicar(
      candidatos,
      consultaNorm,
      referencia,
      limite,
    );

    const resultado = {
      datos,
      proveedor: 'geoapify',
      consultaNormalizada: consultaNorm.expandido,
    };
    this._guardarCache(claveCache, resultado);
    return resultado;
  }

  async inversa(uid, parametros = {}) {
    this._verificarLimiteUsuario(uid);

    const lat = Number(parametros.latitud ?? parametros.lat);
    const lng = Number(parametros.longitud ?? parametros.lng);

    exigir(
      Number.isFinite(lat) &&
        Number.isFinite(lng) &&
        lat >= -90 &&
        lat <= 90 &&
        lng >= -180 &&
        lng <= 180,
      'Las coordenadas proporcionadas no son válidas.',
      400,
    );

    const cuerpo = await this._consultarGeoapify('/v1/geocode/reverse', {
      lat: lat.toFixed(6),
      lon: lng.toFixed(6),
      lang: 'es',
      limit: '1',
      format: 'geojson',
    });

    const features = Array.isArray(cuerpo?.features) ? cuerpo.features : [];
    const primero = features.length
      ? normalizarFeatureGeoapify(features[0], { latitud: lat, longitud: lng })
      : null;

    if (primero) {
      delete primero._rankScore;
    }

    return {
      datos: primero,
      proveedor: 'geoapify',
    };
  }
}

module.exports = {
  ServicioGeoapify,
  normalizarConsulta,
  quitarTildes,
  detectarCiudadExplicita,
  normalizarFeatureGeoapify,
  CENTROS_CIUDADES_EC,
};

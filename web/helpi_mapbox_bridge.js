(function () {
  'use strict';

  const mapas = new Map();

  function crearPoligonoCirculo(lng, lat, radioKm, pasos = 64) {
    const coords = [];
    const distanciaX = radioKm / (111.32 * Math.cos((lat * Math.PI) / 180));
    const distanciaY = radioKm / 110.574;
    for (let i = 0; i <= pasos; i++) {
      const theta = (i / pasos) * (2 * Math.PI);
      coords.push([
        lng + distanciaX * Math.cos(theta),
        lat + distanciaY * Math.sin(theta),
      ]);
    }
    return {
      type: 'FeatureCollection',
      features: [
        {
          type: 'Feature',
          geometry: { type: 'Polygon', coordinates: [coords] },
          properties: {},
        },
      ],
    };
  }

  window.helpiObtenerGps = function (timeoutMs, onOk, onErr) {
    if (!window.isSecureContext) {
      onErr(
        'contexto_no_seguro',
        'La geolocalización requiere HTTPS o localhost.',
      );
      return;
    }
    if (!navigator || !navigator.geolocation) {
      onErr('no_soportado', 'Tu navegador no admite geolocalización.');
      return;
    }

    const limiteMs = timeoutMs || 20000;
    let terminado = false;
    let mejorPos = null;
    let watchId = null;
    let timerRefinamiento = null;

    const limpiar = () => {
      if (watchId !== null) {
        try {
          navigator.geolocation.clearWatch(watchId);
        } catch (_) {}
        watchId = null;
      }
      if (timerRefinamiento !== null) {
        clearTimeout(timerRefinamiento);
        timerRefinamiento = null;
      }
    };

    const finalizarOk = (pos) => {
      if (terminado) return;
      terminado = true;
      limpiar();
      const acc =
        pos && pos.coords && Number.isFinite(pos.coords.accuracy)
          ? pos.coords.accuracy
          : 9999;
      const edadMs =
        pos && Number.isFinite(pos.timestamp)
          ? Math.max(0, Date.now() - pos.timestamp)
          : 0;
      try {
        window.__helpiDiagUbicacion = {
          navegador: {
            lat: pos.coords.latitude,
            lng: pos.coords.longitude,
            precisionMetros: acc,
            antiguedadMs: edadMs,
            capturadoEn: Date.now(),
          },
          lecturas: lecturasDiag,
        };
      } catch (_) {}
      onOk(pos.coords.latitude, pos.coords.longitude, acc, edadMs);
    };

    const lecturasDiag = [];
    const registrarLecturaDiag = (pos, fuente) => {
      if (!pos || !pos.coords) return;
      const acc = Number.isFinite(pos.coords.accuracy)
        ? pos.coords.accuracy
        : 9999;
      const edadMs = Number.isFinite(pos.timestamp)
        ? Math.max(0, Date.now() - pos.timestamp)
        : 0;
      lecturasDiag.push({
        fuente,
        lat: pos.coords.latitude,
        lng: pos.coords.longitude,
        precisionMetros: acc,
        antiguedadMs: edadMs,
      });
    };

    const esMejorLectura = (actual, candidata) => {
      if (!actual) return true;
      const accActual = Number.isFinite(actual.coords.accuracy)
        ? actual.coords.accuracy
        : 9999;
      const accCand = Number.isFinite(candidata.coords.accuracy)
        ? candidata.coords.accuracy
        : 9999;
      const edadActual = Number.isFinite(actual.timestamp)
        ? Math.max(0, Date.now() - actual.timestamp)
        : 0;
      const edadCand = Number.isFinite(candidata.timestamp)
        ? Math.max(0, Date.now() - candidata.timestamp)
        : 0;

      // Prioriza lecturas recientes si la anterior era obsoleta (> 60 s).
      if (edadActual > 60000 && edadCand <= 30000) return true;
      if (edadCand > 60000 && edadActual <= 30000) return false;
      return accCand < accActual;
    };

    const finalizarErr = (codigo, msg) => {
      if (terminado) return;
      if (mejorPos) {
        finalizarOk(mejorPos);
        return;
      }
      terminado = true;
      limpiar();
      onErr(codigo, msg);
    };

    const evaluarError = (err) => {
      if (err && err.code === 1) {
        finalizarErr(
          'permiso_denegado',
          'Permite el acceso a tu ubicación.',
        );
      } else if (err && err.code === 2) {
        finalizarErr(
          'no_disponible',
          'No se pudo determinar tu ubicación actual.',
        );
      } else if (err && err.code === 3) {
        finalizarErr(
          'tiempo_agotado',
          'La solicitud de ubicación tardó demasiado.',
        );
      } else {
        finalizarErr('desconocido', 'No pudimos obtener tu ubicación actual.');
      }
    };

    try {
      navigator.geolocation.getCurrentPosition(
        function (pos) {
          mejorPos = pos;
          registrarLecturaDiag(pos, 'getCurrentPosition');
          const acc = Number.isFinite(pos.coords.accuracy)
            ? pos.coords.accuracy
            : 9999;
          const edadMs = Number.isFinite(pos.timestamp)
            ? Math.max(0, Date.now() - pos.timestamp)
            : 0;
          if (acc <= 65 && edadMs <= 30000) {
            finalizarOk(pos);
            return;
          }
          // Precisión baja o lectura antigua: intenta refinar durante máximo 6 s y 5 lecturas.
          let lecturas = 0;
          watchId = navigator.geolocation.watchPosition(
            function (nueva) {
              lecturas += 1;
              registrarLecturaDiag(nueva, 'watchPosition');
              if (esMejorLectura(mejorPos, nueva)) {
                mejorPos = nueva;
              }
              const accNueva = Number.isFinite(nueva.coords.accuracy)
                ? nueva.coords.accuracy
                : 9999;
              const edadNueva = Number.isFinite(nueva.timestamp)
                ? Math.max(0, Date.now() - nueva.timestamp)
                : 0;
              if ((accNueva <= 65 && edadNueva <= 30000) || lecturas >= 5) {
                finalizarOk(mejorPos);
              }
            },
            function () {
              finalizarOk(mejorPos);
            },
            {
              enableHighAccuracy: true,
              timeout: 6000,
              maximumAge: 0,
            },
          );
          timerRefinamiento = setTimeout(function () {
            finalizarOk(mejorPos);
          }, 6000);
        },
        evaluarError,
        {
          enableHighAccuracy: true,
          timeout: limiteMs,
          maximumAge: 0,
        },
      );
    } catch (_) {
      finalizarErr('desconocido', 'No pudimos acceder a la geolocalización.');
    }
  };

  window.helpiCrearMapaWeb = function (
    id,
    contenedor,
    token,
    styleUri,
    fallbackStyleUri,
    lat,
    lng,
    zoom,
    onStyleLoaded,
    onStyleFallback,
    onErrorFatal,
    onMoveEnd,
    onTap,
    onMarkerTap,
  ) {
    if (!window.mapboxgl) {
      if (onErrorFatal) {
        onErrorFatal('Mapbox GL JS no está disponible en el navegador.');
      }
      return false;
    }

    if (mapas.has(id)) {
      window.helpiDestruirMapaWeb(id);
    }

    try {
      window.mapboxgl.accessToken = token;
      const mapa = new window.mapboxgl.Map({
        container: contenedor,
        style: styleUri,
        center: [lng, lat],
        zoom: zoom || 14.5,
        attributionControl: true,
        pitchWithRotate: false,
      });

      const estado = {
        mapa,
        contenedor,
        estiloCargado: false,
        usoRespaldo: false,
        redimensionando: false,
        observadorTamano: null,
        marcadores: [],
        marcadorUsuario: null,
        circuloPendiente: null,
        marcadoresPendientes: null,
        usuarioPendiente: null,
      };
      mapas.set(id, estado);

      const aplicarCapasPendientes = () => {
        if (estado.circuloPendiente) {
          const c = estado.circuloPendiente;
          window.helpiActualizarCirculoWeb(id, c.lat, c.lng, c.radioKm);
        }
        if (estado.usuarioPendiente) {
          const u = estado.usuarioPendiente;
          window.helpiActualizarUsuarioWeb(id, u.lat, u.lng);
        }
        if (estado.marcadoresPendientes) {
          window.helpiActualizarMarcadoresWeb(
            id,
            estado.marcadoresPendientes.json,
            estado.marcadoresPendientes.seleccionadoId,
          );
        }
      };

      mapa.on('style.load', function () {
        estado.estiloCargado = true;
        aplicarCapasPendientes();
        if (onStyleLoaded) onStyleLoaded(estado.usoRespaldo);
      });

      mapa.on('error', function (ev) {
        if (!estado.estiloCargado && !estado.usoRespaldo && fallbackStyleUri) {
          estado.usoRespaldo = true;
          try {
            mapa.setStyle(fallbackStyleUri);
            if (onStyleFallback) {
              onStyleFallback(
                'No se pudo cargar Helpi Map; usando mapa estándar.',
              );
            }
          } catch (_) {
            if (onErrorFatal) {
              onErrorFatal('No se pudo cargar el mapa.');
            }
          }
          return;
        }
        if (!estado.estiloCargado && estado.usoRespaldo && onErrorFatal) {
          const msg =
            (ev && ev.error && ev.error.message) ||
            'Error al cargar el mapa.';
          onErrorFatal(msg);
        }
      });

      mapa.on('moveend', function (ev) {
        if (!onMoveEnd) return;
        const c = mapa.getCenter();
        const esProgramatico =
          Boolean(ev && ev.helpiProgramatico) ||
          estado.redimensionando ||
          !Boolean(ev && ev.originalEvent);
        const esManual = !esProgramatico;
        onMoveEnd(c.lat, c.lng, mapa.getZoom(), esManual);
      });

      mapa.on('click', function (e) {
        if (!onTap || !e || !e.lngLat) return;
        onTap(e.lngLat.lat, e.lngLat.lng);
      });

      estado.onMarkerTap = onMarkerTap;

      const redimensionarSeguro = () => {
        try {
          estado.redimensionando = true;
          mapa.resize();
        } catch (_) {
        } finally {
          estado.redimensionando = false;
        }
      };

      // Mantiene sincronizado el canvas con el PlatformView de Flutter Web.
      if (typeof ResizeObserver !== 'undefined') {
        try {
          estado.observadorTamano = new ResizeObserver(function () {
            redimensionarSeguro();
          });
          estado.observadorTamano.observe(contenedor);
        } catch (_) {}
      }

      setTimeout(redimensionarSeguro, 120);

      return true;
    } catch (err) {
      if (onErrorFatal) {
        onErrorFatal(err && err.message ? err.message : 'Error creando mapa.');
      }
      return false;
    }
  };

  window.helpiMoverMapaWeb = function (id, lat, lng, zoom, origen) {
    const estado = mapas.get(id);
    if (!estado) return;
    try {
      estado.mapa.stop();
      estado.mapa.flyTo(
        {
          center: [lng, lat],
          zoom: zoom || estado.mapa.getZoom(),
          duration: 320,
          essential: true,
        },
        {
          helpiProgramatico: true,
          helpiOrigen: origen || 'programatico',
        },
      );
    } catch (_) {}
  };

  window.helpiInspeccionarMapaWeb = function (id) {
    const estado = mapas.get(id);
    if (!estado || !estado.mapa) return null;
    try {
      const mapa = estado.mapa;
      const c = mapa.getCenter();
      const rect = estado.contenedor
        ? estado.contenedor.getBoundingClientRect()
        : { width: 0, height: 0 };
      const centroPx = [rect.width / 2, rect.height / 2];
      const unproj =
        rect.width > 0 && rect.height > 0 ? mapa.unproject(centroPx) : c;
      const padding =
        typeof mapa.getPadding === 'function' ? mapa.getPadding() : {};
      return JSON.stringify({
        centerLat: c.lat,
        centerLng: c.lng,
        unprojLat: unproj.lat,
        unprojLng: unproj.lng,
        width: rect.width,
        height: rect.height,
        pixelRatio: window.devicePixelRatio || 1,
        zoom: mapa.getZoom(),
        paddingTop: padding.top || 0,
        paddingBottom: padding.bottom || 0,
        paddingLeft: padding.left || 0,
        paddingRight: padding.right || 0,
      });
    } catch (_) {
      return null;
    }
  };

  window.helpiAjustarZoomWeb = function (id, delta) {
    const estado = mapas.get(id);
    if (!estado) return;
    try {
      const z = Math.min(18, Math.max(3, estado.mapa.getZoom() + delta));
      estado.mapa.easeTo({ zoom: z, duration: 200 });
    } catch (_) {}
  };

  window.helpiActualizarCirculoWeb = function (id, lat, lng, radioKm) {
    const estado = mapas.get(id);
    if (!estado) return;
    estado.circuloPendiente = { lat, lng, radioKm };
    if (!estado.estiloCargado) return;
    try {
      const data = crearPoligonoCirculo(lng, lat, radioKm);
      const fuente = estado.mapa.getSource('helpi_radio_src');
      if (fuente) {
        fuente.setData(data);
      } else {
        estado.mapa.addSource('helpi_radio_src', { type: 'geojson', data });
        estado.mapa.addLayer({
          id: 'helpi_radio_fill',
          type: 'fill',
          source: 'helpi_radio_src',
          paint: { 'fill-color': '#087F8C', 'fill-opacity': 0.12 },
        });
        estado.mapa.addLayer({
          id: 'helpi_radio_line',
          type: 'line',
          source: 'helpi_radio_src',
          paint: { 'line-color': '#087F8C', 'line-width': 2 },
        });
      }
    } catch (_) {}
  };

  window.helpiRutaWeb = function (id, datos) {
    const estado = mapas.get(id);
    if (!estado || !estado.estiloCargado) return false;
    const mapa = estado.mapa;
    const [destino, origen, camino] = JSON.parse(datos);
    const data = {
      type: 'FeatureCollection',
      features: camino.length < 2 ? [] : [{
        type: 'Feature', properties: {},
        geometry: { type: 'LineString', coordinates: camino },
      }],
    };
    const fuente = mapa.getSource('helpi_ruta');
    if (fuente) {
      fuente.setData(data);
    } else {
      mapa.addSource('helpi_ruta', { type: 'geojson', data });
      for (const [nombre, color, ancho] of [
        ['borde', '#FFFFFF', 10], ['camino', '#087F8C', 6],
      ]) {
        mapa.addLayer({
          id: 'helpi_ruta_' + nombre, type: 'line', source: 'helpi_ruta',
          layout: { 'line-cap': 'round', 'line-join': 'round' },
          paint: { 'line-color': color, 'line-width': ancho },
        });
      }
    }
    if (!estado.destino) {
      estado.destino = new window.mapboxgl.Marker({ color: '#008577' })
        .setLngLat(destino).addTo(mapa);
    }
    estado.destino.setLngLat(destino);
    if (origen) {
      window.helpiActualizarUsuarioWeb(id, origen[1], origen[0]);
      const limites = new window.mapboxgl.LngLatBounds().extend(destino).extend(origen);
      camino.forEach(punto => limites.extend(punto));
      mapa.resize();
      mapa.fitBounds(limites, {
        padding: { top: 52, left: 28, right: 76, bottom: 45 },
        maxZoom: 16, duration: 0, retainPadding: false,
      });
    } else {
      if (estado.marcadorUsuario) estado.marcadorUsuario.remove();
      estado.marcadorUsuario = null;
      estado.usuarioPendiente = null;
      mapa.jumpTo({ center: destino, zoom: 15 });
    }
    return true;
  };

  window.helpiActualizarUsuarioWeb = function (id, lat, lng) {
    const estado = mapas.get(id);
    if (!estado) return;
    estado.usuarioPendiente = { lat, lng };
    if (!estado.estiloCargado) return;
    try {
      if (estado.marcadorUsuario) {
        estado.marcadorUsuario.setLngLat([lng, lat]);
        return;
      }
      const el = document.createElement('div');
      el.style.width = '18px';
      el.style.height = '18px';
      el.style.borderRadius = '50%';
      el.style.background = '#102847';
      el.style.border = '3px solid #FFFFFF';
      el.style.boxShadow = '0 2px 6px rgba(16,40,71,0.35)';
      estado.marcadorUsuario = new window.mapboxgl.Marker({ element: el })
        .setLngLat([lng, lat])
        .addTo(estado.mapa);
    } catch (_) {}
  };

  window.helpiActualizarMarcadoresWeb = function (id, jsonLista, seleccionadoId) {
    const estado = mapas.get(id);
    if (!estado) return;
    estado.marcadoresPendientes = { json: jsonLista, seleccionadoId };
    if (!estado.estiloCargado) return;

    try {
      for (const m of estado.marcadores) {
        m.remove();
      }
      estado.marcadores = [];
      const lista = JSON.parse(jsonLista || '[]');
      for (const item of lista) {
        const activo = item.id === seleccionadoId;
        const el = document.createElement('button');
        el.type = 'button';
        el.textContent = item.precio || '';
        el.style.padding = '5px 10px';
        el.style.borderRadius = '999px';
        el.style.border = activo ? '2px solid #FFFFFF' : '1.5px solid #008577';
        el.style.background = activo ? '#102847' : '#FFFFFF';
        el.style.color = activo ? '#FFFFFF' : '#102847';
        el.style.fontWeight = '700';
        el.style.fontSize = '12px';
        el.style.cursor = 'pointer';
        el.style.boxShadow = '0 3px 8px rgba(16,40,71,0.22)';
        el.addEventListener('click', function (ev) {
          ev.stopPropagation();
          if (estado.onMarkerTap) estado.onMarkerTap(item.id);
        });
        const marcador = new window.mapboxgl.Marker({ element: el })
          .setLngLat([item.lng, item.lat])
          .addTo(estado.mapa);
        estado.marcadores.push(marcador);
      }
    } catch (_) {}
  };

  window.helpiCrearContenedorMapaWeb = function (
    id,
    token,
    styleUri,
    fallbackStyleUri,
    lat,
    lng,
    zoom,
    onStyleLoaded,
    onStyleFallback,
    onErrorFatal,
    onMoveEnd,
    onTap,
    onMarkerTap,
  ) {
    const div = document.createElement('div');
    div.id = id;
    div.style.width = '100%';
    div.style.height = '100%';
    div.style.position = 'relative';
    requestAnimationFrame(function () {
      window.helpiCrearMapaWeb(
        id,
        div,
        token,
        styleUri,
        fallbackStyleUri,
        lat,
        lng,
        zoom,
        onStyleLoaded,
        onStyleFallback,
        onErrorFatal,
        onMoveEnd,
        onTap,
        onMarkerTap,
      );
    });
    return div;
  };

  window.helpiDestruirMapaWeb = function (id) {
    const estado = mapas.get(id);
    if (!estado) return;
    try {
      if (estado.observadorTamano) {
        estado.observadorTamano.disconnect();
        estado.observadorTamano = null;
      }
      for (const m of estado.marcadores) m.remove();
      if (estado.marcadorUsuario) estado.marcadorUsuario.remove();
      if (estado.destino) estado.destino.remove();
      estado.mapa.remove();
    } catch (_) {}
    mapas.delete(id);
  };
})();

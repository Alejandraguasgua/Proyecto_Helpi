'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const { crearAplicacion } = require('../src/aplicacion');
const {
  CANAL_ANDROID_HELPI,
  COLOR_ANDROID_HELPI,
  construirMensajeMulticast,
  enviarPush,
} = require('../src/notificador_push');
const { AlmacenEnMemoria } = require('./almacen_memoria_prueba');

function crearDbSimulada(docsIniciales = []) {
  const mapa = new Map(docsIniciales);

  return {
    mapa,
    collection(nombre) {
      return {
        where(campo, op, valor) {
          return {
            async get() {
              const docs = [];
              for (const [ruta, datos] of mapa.entries()) {
                if (!ruta.startsWith(`${nombre}/`)) continue;
                if (op === '==' && datos[campo] === valor) {
                  docs.push({
                    id: ruta.slice(nombre.length + 1),
                    data: () => ({ ...datos }),
                    ref: {
                      async delete() {
                        mapa.delete(ruta);
                      },
                    },
                  });
                }
              }
              return { docs, size: docs.length };
            },
          };
        },
        doc(id) {
          const ruta = `${nombre}/${id}`;
          return {
            async set(datos, opciones) {
              if (opciones && opciones.merge && mapa.has(ruta)) {
                mapa.set(ruta, { ...mapa.get(ruta), ...datos });
              } else {
                mapa.set(ruta, { ...datos });
              }
            },
            async delete() {
              mapa.delete(ruta);
            },
          };
        },
      };
    },
  };
}

function peticionApp(app, { metodo, url, token, body = null }) {
  return new Promise((resolve, reject) => {
    const urlObj = new URL(url, 'http://localhost');
    const query = Object.fromEntries(urlObj.searchParams.entries());
    const headers = token ? { authorization: `Bearer ${token}` } : {};
    const req = {
      method: metodo,
      url: urlObj.pathname + urlObj.search,
      originalUrl: urlObj.pathname + urlObj.search,
      path: urlObj.pathname,
      query,
      headers,
      body: body ?? {},
      get(h) {
        return this.headers[h.toLowerCase()];
      },
    };
    const res = {
      statusCode: 200,
      set() {
        return this;
      },
      vary() {
        return this;
      },
      status(c) {
        this.statusCode = c;
        return this;
      },
      json(d) {
        resolve({ status: this.statusCode, body: d });
        return this;
      },
    };
    app.handle(req, res, reject);
  });
}

test('Dispositivos FCM: registro Android y Web, múltiples dispositivos, renovación, cambio de cuenta y desvinculación', async () => {
  const almacen = new AlmacenEnMemoria();
  const terminos = {
    documentoId: 'terminos_condiciones_helpi',
    versionTerminos: 'v1.0',
    avisoPrivacidadId: 'aviso_privacidad_helpi',
    versionPrivacidad: 'v1.0',
    fechaAceptacion: '2026-12-01T10:00:00.000Z',
  };

  await almacen.set('usuarios/uid_a', {
    uid: 'uid_a',
    nombre: 'Usuario A',
    rol: 'prestador',
    perfilCompleto: true,
    suspendido: false,
    terminosAceptados: terminos,
  });
  await almacen.set('usuarios/uid_b', {
    uid: 'uid_b',
    nombre: 'Usuario B',
    rol: 'solicitante',
    perfilCompleto: true,
    suspendido: false,
    terminosAceptados: terminos,
  });

  const auth = {
    verifyIdToken: async (token) => {
      if (token === 'tok_a') return { uid: 'uid_a' };
      if (token === 'tok_b') return { uid: 'uid_b' };
      throw new Error('Token inválido');
    },
  };

  const app = crearAplicacion({ almacen, auth, db: {} });

  const tokenAndroidA = 'fcm_android_token_cuenta_a_000001';
  const tokenWebA = 'fcm_web_chrome_token_cuenta_a_000002';
  const tokenAndroidARenovado = 'fcm_android_token_cuenta_a_renovado_000003';

  // 1. Usuario A registra Android y Web -> coexisten ambos dispositivos
  const r1 = await peticionApp(app, {
    metodo: 'POST',
    url: '/api/dispositivos',
    token: 'tok_a',
    body: { token: tokenAndroidA, plataforma: 'android' },
  });
  assert.equal(r1.status, 200);
  assert.equal(r1.body.plataforma, 'android');

  const r2 = await peticionApp(app, {
    metodo: 'POST',
    url: '/api/dispositivos',
    token: 'tok_a',
    body: { token: tokenWebA, plataforma: 'web' },
  });
  assert.equal(r2.status, 200);
  assert.equal(r2.body.plataforma, 'web');

  let dispA = await almacen.list('dispositivos', 'uid', 'uid_a');
  assert.equal(dispA.datos.length, 2);

  // 2. Renovación de token Android retira el anterior y conserva el de Web
  const r3 = await peticionApp(app, {
    metodo: 'POST',
    url: '/api/dispositivos',
    token: 'tok_a',
    body: {
      token: tokenAndroidARenovado,
      plataforma: 'android',
      tokenAnterior: tokenAndroidA,
    },
  });
  assert.equal(r3.status, 200);

  dispA = await almacen.list('dispositivos', 'uid', 'uid_a');
  assert.equal(dispA.datos.length, 2);
  assert.deepEqual(
    new Set(dispA.datos.map((d) => d.token)),
    new Set([tokenWebA, tokenAndroidARenovado]),
  );

  // 3. Usuario B inicia sesión en el mismo navegador (mismo tokenWebA):
  // reasigna el token a uid_b y elimina la asociación anterior con uid_a.
  const r4 = await peticionApp(app, {
    metodo: 'POST',
    url: '/api/dispositivos',
    token: 'tok_b',
    body: { token: tokenWebA, plataforma: 'web' },
  });
  assert.equal(r4.status, 200);

  dispA = await almacen.list('dispositivos', 'uid', 'uid_a');
  const dispB = await almacen.list('dispositivos', 'uid', 'uid_b');
  assert.deepEqual(
    dispA.datos.map((d) => d.token),
    [tokenAndroidARenovado],
  );
  assert.deepEqual(
    dispB.datos.map((d) => d.token),
    [tokenWebA],
  );

  // 4. Usuario B no puede desvincular un dispositivo de Usuario A
  await peticionApp(app, {
    metodo: 'DELETE',
    url: '/api/dispositivos',
    token: 'tok_b',
    body: { token: tokenAndroidARenovado },
  });
  dispA = await almacen.list('dispositivos', 'uid', 'uid_a');
  assert.equal(dispA.datos.length, 1);

  // 5. Usuario A desvincula su Android al cerrar sesión
  const rDel = await peticionApp(app, {
    metodo: 'DELETE',
    url: '/api/dispositivos',
    token: 'tok_a',
    body: { token: tokenAndroidARenovado },
  });
  assert.equal(rDel.status, 200);
  dispA = await almacen.list('dispositivos', 'uid', 'uid_a');
  assert.equal(dispA.datos.length, 0);
});

test('enviarPush: payload Android/Web limpio, limpieza de tokens inválidos, reintento transitorio, duplicados y conservación ante fallo FCM', async () => {
  const notifBase = {
    id: 'notif_100',
    uid: 'uid_dest',
    tipo: 'nueva_solicitud_zona',
    titulo: 'Nueva solicitud cerca de ti',
    mensaje: 'Mantenimiento de PC · $25,00',
    solicitudId: 'sol_999',
    // Campos sensibles que jamás deben filtrarse al payload FCM:
    coordenadas: { latitud: -1.6636, longitud: -78.6546 },
    cedula: '0601234567',
    correo: 'privado@correo.ec',
  };

  // Verificar formato de payload limpio
  const payload = construirMensajeMulticast(notifBase, ['tok_12345678901234567890']);
  assert.equal(payload.android.notification.channelId, CANAL_ANDROID_HELPI);
  assert.equal(payload.android.notification.color, COLOR_ANDROID_HELPI);
  assert.equal(payload.webpush.notification.icon, '/icons/Icon-192.png');
  assert.deepEqual(Object.keys(payload.data).sort(), [
    'destinatarioUid',
    'notificacionId',
    'solicitudId',
    'tipo',
  ]);

  // 1. Múltiples dispositivos: 1 sano, 1 muerto (se elimina), 1 error transitorio que se recupera en reintento
  const db = crearDbSimulada([
    ['notificaciones/notif_100', { ...notifBase }],
    ['dispositivos/d1', { uid: 'uid_dest', token: 'token_android_sano_000001' }],
    ['dispositivos/d2', { uid: 'uid_dest', token: 'token_muerto_invalido_000002' }],
    ['dispositivos/d3', { uid: 'uid_dest', token: 'token_web_transitorio_000003' }],
  ]);

  let llamadas = 0;
  const messagingSimulado = {
    async sendEachForMulticast(msg) {
      llamadas += 1;
      if (llamadas === 1) {
        return {
          responses: [
            { success: true },
            {
              success: false,
              error: { code: 'messaging/registration-token-not-registered' },
            },
            {
              success: false,
              error: { code: 'messaging/server-unavailable' },
            },
          ],
        };
      }
      // Reintento solo para el token transitorio
      assert.deepEqual(msg.tokens, ['token_web_transitorio_000003']);
      return { responses: [{ success: true }] };
    },
  };

  const resultado = await enviarPush(db, notifBase, {
    messaging: messagingSimulado,
    esperaReintentoMs: 0,
  });

  assert.equal(resultado.estado, 'parcial');
  assert.equal(resultado.aceptadas, 2);
  assert.equal(resultado.fallidas, 1);
  assert.equal(resultado.eliminados, 1);
  assert.equal(db.mapa.has('dispositivos/d2'), false);
  assert.equal(db.mapa.has('dispositivos/d1'), true);
  assert.equal(db.mapa.has('dispositivos/d3'), true);

  // 2. Prevención de duplicados si ya fue aceptada por FCM
  const dup = await enviarPush(
    db,
    { ...notifBase, pushEstado: 'aceptada_fcm' },
    { messaging: messagingSimulado },
  );
  assert.equal(dup.estado, 'duplicada');

  // 3. Fallo total de FCM conserva intacta la notificación interna en Firestore
  const dbFallo = crearDbSimulada([
    ['notificaciones/notif_err', { ...notifBase, id: 'notif_err' }],
    ['dispositivos/d1', { uid: 'uid_dest', token: 'token_android_sano_000001' }],
  ]);

  await assert.rejects(async () =>
    enviarPush(
      dbFallo,
      { ...notifBase, id: 'notif_err' },
      {
        messaging: {
          async sendEachForMulticast() {
            throw new Error('FCM caído');
          },
        },
        esperaReintentoMs: 0,
      },
    ),
  );

  const notifGuardada = dbFallo.mapa.get('notificaciones/notif_err');
  assert.ok(notifGuardada, 'La notificación interna debe conservarse si falla FCM');
  assert.equal(notifGuardada.pushEstado, 'error');
});

test('enviarPush divide correctamente en lotes de hasta 500 tokens', async () => {
  const entradas = [['notificaciones/notif_lote', { id: 'notif_lote', uid: 'uid_masivo', titulo: 'Aviso', mensaje: 'Hola' }]];
  for (let i = 0; i < 505; i += 1) {
    entradas.push([
      `dispositivos/d_${i}`,
      { uid: 'uid_masivo', token: `token_valido_lote_${String(i).padStart(6, '0')}` },
    ]);
  }
  const db = crearDbSimulada(entradas);
  const tamanosLote = [];

  const res = await enviarPush(
    db,
    { id: 'notif_lote', uid: 'uid_masivo', titulo: 'Aviso', mensaje: 'Hola' },
    {
      messaging: {
        async sendEachForMulticast(msg) {
          tamanosLote.push(msg.tokens.length);
          return { responses: msg.tokens.map(() => ({ success: true })) };
        },
      },
      esperaReintentoMs: 0,
    },
  );

  assert.deepEqual(tamanosLote, [500, 5]);
  assert.equal(res.aceptadas, 505);
  assert.equal(res.estado, 'aceptada_fcm');
});

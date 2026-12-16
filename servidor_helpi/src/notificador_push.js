'use strict';

const { getMessaging } = require('firebase-admin/messaging');

const CANAL_ANDROID_HELPI = 'helpi_notificaciones';
const COLOR_ANDROID_HELPI = '#087F8C';
const MAX_TOKENS_POR_LOTE = 500;

const TOKENS_MUERTOS = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
  'messaging/mismatched-credential',
]);

const ERRORES_TRANSITORIOS = new Set([
  'messaging/internal-error',
  'messaging/server-unavailable',
  'messaging/unknown-error',
  'messaging/message-rate-exceeded',
]);

const ESTADOS_PUSH_FINALES = new Set(['aceptada_fcm', 'enviada', 'parcial']);

/**
 * Construye los campos `data` estrictamente permitidos para FCM.
 * Nunca incluye coordenadas, direcciones, contraseñas, cédulas, tokens ni datos financieros.
 */
function construirDatosPush(notificacion) {
  return {
    tipo: String(notificacion.tipo ?? ''),
    solicitudId: String(notificacion.solicitudId ?? ''),
    notificacionId: String(notificacion.id ?? ''),
    destinatarioUid: String(notificacion.uid ?? ''),
  };
}

/** Construye el enlace web relativo seguro para abrir la notificación en Chrome/Web. */
function construirEnlaceWeb(notificacion) {
  const params = new URLSearchParams();
  if (notificacion.tipo) params.set('notifTipo', String(notificacion.tipo));
  if (notificacion.solicitudId) {
    params.set('solicitudId', String(notificacion.solicitudId));
  }
  if (notificacion.id) params.set('notificacionId', String(notificacion.id));
  const query = params.toString();
  return query ? `/?${query}` : '/';
}

/**
 * Construye el payload compatible con Firebase Admin SDK para Android y Web.
 */
function construirMensajeMulticast(notificacion, tokens) {
  const titulo = String(notificacion.titulo ?? 'Helpi').trim() || 'Helpi';
  const cuerpo = String(notificacion.mensaje ?? '').trim();
  const data = construirDatosPush(notificacion);

  return {
    tokens,
    notification: {
      title: titulo,
      body: cuerpo,
    },
    data,
    android: {
      priority: 'high',
      notification: {
        channelId: CANAL_ANDROID_HELPI,
        color: COLOR_ANDROID_HELPI,
        sound: 'default',
        clickAction: 'FLUTTER_NOTIFICATION_CLICK',
        tag: notificacion.id ? `helpi_${notificacion.id}` : undefined,
      },
    },
    webpush: {
      headers: {
        Urgency: 'high',
      },
      notification: {
        title: titulo,
        body: cuerpo,
        icon: '/icons/Icon-192.png',
        badge: '/icons/Icon-192.png',
        tag: notificacion.id ? `helpi_${notificacion.id}` : undefined,
      },
      fcmOptions: {
        link: construirEnlaceWeb(notificacion),
      },
    },
  };
}

function esErrorTransitorio(error) {
  if (!error) return false;
  if (ERRORES_TRANSITORIOS.has(error.code)) return true;
  const msg = String(error.message ?? '').toLowerCase();
  return (
    msg.includes('timeout') ||
    msg.includes('temporarily') ||
    msg.includes('unavailable') ||
    msg.includes('econnreset') ||
    msg.includes('etimedout')
  );
}

async function enviarLoteConReintento(messaging, mensaje, { esperaMs = 150 } = {}) {
  try {
    return await messaging.sendEachForMulticast(mensaje);
  } catch (error) {
    if (!esErrorTransitorio(error)) throw error;
    if (esperaMs > 0) {
      await new Promise((resolve) => setTimeout(resolve, esperaMs));
    }
    return messaging.sendEachForMulticast(mensaje);
  }
}

/**
 * Envía una notificación push a todos los dispositivos registrados del destinatario.
 * Mantiene la separación entre:
 * - Notificación registrada en Firestore (nunca se elimina si falla FCM).
 * - Notificación aceptada por FCM (`aceptada_fcm` / `parcial`).
 * - Fallo de envío (`error`) o ausencia de dispositivos (`sin_dispositivos`).
 */
async function enviarPush(
  db,
  notificacion,
  { messaging = null, esperaReintentoMs = 150 } = {},
) {
  if (!notificacion || !notificacion.uid) {
    return { estado: 'omitida', aceptadas: 0, fallidas: 0, eliminados: 0 };
  }

  // Prevención de envíos duplicados si la notificación ya fue procesada.
  if (ESTADOS_PUSH_FINALES.has(notificacion.pushEstado)) {
    return { estado: 'duplicada', aceptadas: 0, fallidas: 0, eliminados: 0 };
  }

  const dispositivos = await db
    .collection('dispositivos')
    .where('uid', '==', notificacion.uid)
    .get();

  // Deduplica por token para evitar doble entrega al mismo dispositivo.
  const vistos = new Set();
  const docs = [];
  for (const d of dispositivos.docs) {
    const token = d.data()?.token;
    if (typeof token === 'string' && token.length >= 20 && !vistos.has(token)) {
      vistos.add(token);
      docs.push(d);
    }
  }

  if (docs.length === 0) {
    if (notificacion.id) {
      await db
        .collection('notificaciones')
        .doc(notificacion.id)
        .set({ pushEstado: 'sin_dispositivos' }, { merge: true })
        .catch(() => {});
    }
    return { estado: 'sin_dispositivos', aceptadas: 0, fallidas: 0, eliminados: 0 };
  }

  const clienteMessaging = messaging ?? getMessaging();
  let aceptadas = 0;
  let fallidas = 0;
  let eliminados = 0;

  try {
    for (let inicio = 0; inicio < docs.length; inicio += MAX_TOKENS_POR_LOTE) {
      const loteDocs = docs.slice(inicio, inicio + MAX_TOKENS_POR_LOTE);
      const tokens = loteDocs.map((d) => d.data().token);
      const mensaje = construirMensajeMulticast(notificacion, tokens);

      let respuesta = await enviarLoteConReintento(clienteMessaging, mensaje, {
        esperaMs: esperaReintentoMs,
      });

      const reintentables = [];
      const docsAEliminar = [];

      respuesta.responses.forEach((r, idx) => {
        if (r.success) {
          aceptadas += 1;
          return;
        }
        if (TOKENS_MUERTOS.has(r.error?.code)) {
          fallidas += 1;
          docsAEliminar.push(loteDocs[idx]);
          return;
        }
        if (esErrorTransitorio(r.error)) {
          reintentables.push(loteDocs[idx]);
          return;
        }
        fallidas += 1;
      });

      // Un solo reintento controlado para fallos transitorios individuales.
      if (reintentables.length > 0) {
        if (esperaReintentoMs > 0) {
          await new Promise((resolve) => setTimeout(resolve, esperaReintentoMs));
        }
        try {
          const retryMsg = construirMensajeMulticast(
            notificacion,
            reintentables.map((d) => d.data().token),
          );
          const retryResp = await clienteMessaging.sendEachForMulticast(retryMsg);
          retryResp.responses.forEach((r, idx) => {
            if (r.success) {
              aceptadas += 1;
            } else {
              fallidas += 1;
              if (TOKENS_MUERTOS.has(r.error?.code)) {
                docsAEliminar.push(reintentables[idx]);
              }
            }
          });
        } catch (_) {
          fallidas += reintentables.length;
        }
      }

      if (docsAEliminar.length > 0) {
        await Promise.all(
          docsAEliminar.map(async (doc) => {
            await doc.ref.delete().catch(() => {});
            eliminados += 1;
          }),
        );
      }
    }

    const estadoFinal =
      aceptadas > 0 && fallidas === 0
        ? 'aceptada_fcm'
        : aceptadas > 0
          ? 'parcial'
          : 'error';

    if (notificacion.id) {
      await db
        .collection('notificaciones')
        .doc(notificacion.id)
        .set(
          {
            pushEstado: estadoFinal,
            pushAceptadas: aceptadas,
            pushFallidas: fallidas,
            pushActualizadoEn: new Date().toISOString(),
          },
          { merge: true },
        )
        .catch(() => {});
    }

    return { estado: estadoFinal, aceptadas, fallidas, eliminados };
  } catch (error) {
    if (notificacion.id) {
      await db
        .collection('notificaciones')
        .doc(notificacion.id)
        .set(
          {
            pushEstado: 'error',
            pushError: String(error?.message ?? 'Error enviando push'),
            pushActualizadoEn: new Date().toISOString(),
          },
          { merge: true },
        )
        .catch(() => {});
    }
    throw error;
  }
}

/** Envía un push por cada notificación nueva que aparezca en Firestore. */
function iniciarEnvioPush(db, { messaging = null } = {}) {
  let primeraCarga = true;
  const enProceso = new Set();

  return db.collection('notificaciones').onSnapshot(
    (instantanea) => {
      // La primera carga trae las notificaciones antiguas: se ignoran.
      if (primeraCarga) {
        primeraCarga = false;
        return;
      }
      for (const cambio of instantanea.docChanges()) {
        if (cambio.type !== 'added') continue;
        const n = { ...cambio.doc.data(), id: cambio.doc.id };
        if (n.leida === true || !n.uid) continue;
        if (ESTADOS_PUSH_FINALES.has(n.pushEstado)) continue;
        if (enProceso.has(n.id)) continue;

        enProceso.add(n.id);
        enviarPush(db, n, { messaging })
          .catch((e) =>
            console.error('No se pudo enviar el push:', e.message),
          )
          .finally(() => {
            enProceso.delete(n.id);
          });
      }
    },
    (error) =>
      console.error('Escucha de notificaciones detenida:', error.message),
  );
}

/** Recordatorio: finalización pendiente de confirmar por más de 24 h. */
function iniciarRecordatorios(db) {
  const HORA = 60 * 60 * 1000;

  async function recordatorioFinalizacion() {
    const limite = new Date(Date.now() - 24 * HORA).toISOString();
    const pendientes = await db
      .collection('solicitudes')
      .where('estado', '==', 'En Proceso')
      .where('finalizacionSolicitada', '==', true)
      .get();

    for (const doc of pendientes.docs) {
      const s = doc.data();
      if (!s.solicitanteUid || String(s.actualizada ?? '') > limite) continue;

      const id = `notif_${doc.id}_recordatorio_finalizacion_${s.solicitanteUid}`;
      try {
        // create() falla si ya existe, así no se repite el recordatorio.
        await db.collection('notificaciones').doc(id).create({
          id,
          uid: s.solicitanteUid,
          destinatarioUid: s.solicitanteUid,
          solicitudId: doc.id,
          servicioTitulo: s.titulo ?? '',
          tipo: 'recordatorio_finalizacion',
          titulo: 'Confirma la finalización',
          mensaje: `Tienes pendiente confirmar "${s.titulo ?? 'el servicio'}".`,
          leida: false,
          fechaLectura: null,
          creada: new Date().toISOString(),
        });
      } catch (e) {
        if (e.code !== 6) console.error('Recordatorio falló:', e.message);
      }
    }
  }

  setInterval(
    () => recordatorioFinalizacion().catch((e) => console.error(e.message)),
    HORA,
  );
}

module.exports = {
  CANAL_ANDROID_HELPI,
  COLOR_ANDROID_HELPI,
  TOKENS_MUERTOS,
  construirDatosPush,
  construirEnlaceWeb,
  construirMensajeMulticast,
  enviarPush,
  iniciarEnvioPush,
  iniciarRecordatorios,
};

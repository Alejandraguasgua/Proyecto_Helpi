/* eslint-disable no-undef */
// Service Worker de Firebase Cloud Messaging para Helpi (Flutter Web).
// Reutiliza la configuración pública web del proyecto actual `helpi-95e83`.

importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-messaging-compat.js');

const configuracionFirebaseHelpi = {
  apiKey: 'AIzaSyCzSDFsv4Q5GEC3Ls20mGPOL_3CBFa0I6M',
  authDomain: 'helpi-95e83.firebaseapp.com',
  projectId: 'helpi-95e83',
  storageBucket: 'helpi-95e83.firebasestorage.app',
  messagingSenderId: '400034948021',
  appId: '1:400034948021:web:cf3d55ff8b9d5543226ffc',
  measurementId: 'G-K5392Y8B59',
};

if (!firebase.apps.length) {
  firebase.initializeApp(configuracionFirebaseHelpi);
}

const messaging = firebase.messaging();

function construirUrlDestino(datos) {
  const params = new URLSearchParams();
  if (datos && datos.tipo) params.set('notifTipo', String(datos.tipo));
  if (datos && datos.solicitudId) {
    params.set('solicitudId', String(datos.solicitudId));
  }
  if (datos && datos.notificacionId) {
    params.set('notificacionId', String(datos.notificacionId));
  }
  const query = params.toString();
  return query ? `/?${query}` : '/';
}

// Recepción de mensajes en segundo plano en navegador.
messaging.onBackgroundMessage((payload) => {
  // Cuando FCM ya trae `notification` + `webpush.notification`, el SDK la muestra
  // automáticamente; solo creamos una notificación manual si es un mensaje data-only
  // para evitar notificaciones duplicadas.
  if (payload && payload.notification) {
    return;
  }

  const datos = (payload && payload.data) || {};
  const titulo = datos.titulo || 'Helpi';
  const cuerpo = datos.mensaje || 'Tienes una nueva actualización en Helpi.';
  const tag = datos.notificacionId
    ? `helpi_${datos.notificacionId}`
    : 'helpi_aviso';

  self.registration.showNotification(titulo, {
    body: cuerpo,
    icon: '/icons/Icon-192.png',
    badge: '/icons/Icon-192.png',
    tag,
    data: {
      ...datos,
      url: construirUrlDestino(datos),
    },
  });
});

// Clic sobre notificación web: enfoca una pestaña abierta de Helpi o abre una nueva.
self.addEventListener('notificationclick', (event) => {
  event.notification.close();

  const rawData =
    (event.notification && event.notification.data) || {};
  const fcmData = rawData.FCM_MSG && rawData.FCM_MSG.data
    ? rawData.FCM_MSG.data
    : rawData;
  const urlDestino = rawData.url || construirUrlDestino(fcmData);

  event.waitUntil(
    clients
      .matchAll({ type: 'window', includeUncontrolled: true })
      .then((listaClientes) => {
        const origenActual = self.location.origin;

        for (const cliente of listaClientes) {
          if (cliente.url && cliente.url.startsWith(origenActual)) {
            if ('focus' in cliente) {
              cliente.focus();
            }
            cliente.postMessage({
              tipo: 'helpi_notificacion_click',
              data: fcmData,
            });
            return;
          }
        }

        if (clients.openWindow) {
          return clients.openWindow(urlDestino);
        }
        return undefined;
      }),
  );
});

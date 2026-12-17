'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { ServicioHelpi, ErrorHelpi } = require('../src/dominio');
const { AlmacenEnMemoria } = require('./almacen_memoria_prueba');

function usuario(uid, nombre, ahora, extra = {}) {
  return {
    uid,
    nombre,
    perfilCompleto: true,
    suspendido: false,
    terminosAceptados: {
      documentoId: 'terminos_condiciones_helpi',
      versionTerminos: 'v1.0',
      avisoPrivacidadId: 'aviso_privacidad_helpi',
      versionPrivacidad: 'v1.0',
      fechaAceptacion: ahora.toISOString(),
    },
    ...extra,
  };
}

function escenario() {
  let ahora = new Date('2026-12-16T15:00:00.000Z');
  const almacen = new AlmacenEnMemoria();
  almacen.datos.set('usuarios/sol_1', usuario('sol_1', 'Ana', ahora, { rol: 'solicitante' }));
  almacen.datos.set('usuarios/pres_1', usuario('pres_1', 'Pedro', ahora, { rol: 'prestador', estadoProveedor: 'aprobado' }));
  almacen.datos.set('usuarios/pres_2', usuario('pres_2', 'Luis', ahora, { rol: 'prestador', estadoProveedor: 'aprobado' }));
  almacen.datos.set('usuarios/otro_1', usuario('otro_1', 'Intruso', ahora));
  almacen.datos.set('solicitudes/s1', {
    id: 's1',
    titulo: 'Arreglar llave de agua',
    solicitanteUid: 'sol_1',
    prestadorUid: 'pres_1',
    estado: 'Aceptada',
  });
  const servicio = new ServicioHelpi(almacen, () => ahora);
  const avanzar = (segundos) => { ahora = new Date(ahora.getTime() + segundos * 1000); };
  const notificaciones = (uid) =>
    [...almacen.datos.entries()]
      .filter(([ruta, n]) => ruta.startsWith('notificaciones/') && n.uid === uid && n.tipo === 'mensaje_chat');
  return { almacen, servicio, avanzar, notificaciones };
}

test('Chat: solicitante y prestador conversan, con no leídos y avisos sin spam', async () => {
  const { servicio, avanzar, notificaciones } = escenario();

  const enviado = await servicio.enviarMensajeChat('sol_1', 's1', { texto: '  Hola, ¿a qué hora llegas?  ' });
  assert.equal(enviado.datos.texto, 'Hola, ¿a qué hora llegas?');

  avanzar(5);
  await servicio.enviarMensajeChat('sol_1', 's1', { texto: 'La dirección es en el centro.' });

  // Dos mensajes seguidos generan un solo aviso al prestador.
  assert.equal(notificaciones('pres_1').length, 1);
  assert.equal(notificaciones('pres_1')[0][1].solicitudId, 's1');

  const chatPrestador = await servicio.obtenerChat('pres_1', 's1');
  assert.equal(chatPrestador.datos.mensajes.length, 2);
  assert.equal(chatPrestador.datos.noLeidos, 2);
  assert.equal(chatPrestador.datos.otroNombre, 'Ana');
  assert.equal(chatPrestador.datos.puedeEscribir, true);

  const lista = await servicio.misChats('pres_1');
  assert.equal(lista.totalNoLeidos, 2);
  assert.equal(lista.datos[0].otroNombre, 'Ana');
  assert.equal(lista.datos[0].ultimoMensaje.texto, 'La dirección es en el centro.');

  await servicio.marcarChatLeido('pres_1', 's1');
  assert.equal((await servicio.misChats('pres_1')).totalNoLeidos, 0);

  // Consultar solo lo nuevo (para refrescar cada pocos segundos).
  const marca = chatPrestador.datos.mensajes.at(-1).creadoEn;
  avanzar(5);
  await servicio.enviarMensajeChat('pres_1', 's1', { texto: 'Llego a las 3 pm.' });
  const nuevos = await servicio.obtenerChat('sol_1', 's1', { desde: marca });
  assert.deepEqual(nuevos.datos.mensajes.map((m) => m.texto), ['Llego a las 3 pm.']);
  assert.equal(notificaciones('sol_1').length, 1);
});

test('Chat: solo participantes, solo con prestador y cerrado al terminar', async () => {
  const { almacen, servicio } = escenario();

  await assert.rejects(
    servicio.obtenerChat('otro_1', 's1'),
    (e) => e instanceof ErrorHelpi && e.estado === 403,
  );

  almacen.datos.set('solicitudes/s2', { id: 's2', titulo: 'Pintar', solicitanteUid: 'sol_1', prestadorUid: null, estado: 'Publicada' });
  await assert.rejects(
    servicio.enviarMensajeChat('sol_1', 's2', { texto: 'Hola' }),
    (e) => e instanceof ErrorHelpi && e.estado === 409,
  );

  await assert.rejects(
    servicio.enviarMensajeChat('sol_1', 's1', { texto: '   ' }),
    (e) => e instanceof ErrorHelpi && e.estado === 400,
  );

  await servicio.enviarMensajeChat('sol_1', 's1', { texto: 'Gracias por todo' });
  almacen.datos.set('solicitudes/s1', { ...almacen.datos.get('solicitudes/s1'), estado: 'Completada' });

  const chat = await servicio.obtenerChat('sol_1', 's1');
  assert.equal(chat.datos.puedeEscribir, false);
  assert.equal(chat.datos.mensajes.length, 1);
  await assert.rejects(
    servicio.enviarMensajeChat('sol_1', 's1', { texto: 'Otro mensaje' }),
    (e) => e instanceof ErrorHelpi && e.estado === 409 && /terminó/.test(e.message),
  );
});

test('Chat: bloqueos, antispam y chat nuevo si cambia el prestador', async () => {
  const { almacen, servicio, avanzar } = escenario();

  almacen.datos.set('bloqueos/pres_1_sol_1', { uid: 'pres_1', destino: 'sol_1' });
  await assert.rejects(
    servicio.enviarMensajeChat('sol_1', 's1', { texto: 'Hola' }),
    (e) => e instanceof ErrorHelpi && e.estado === 403,
  );
  almacen.datos.delete('bloqueos/pres_1_sol_1');

  for (let i = 0; i < 10; i += 1) {
    await servicio.enviarMensajeChat('sol_1', 's1', { texto: `Mensaje ${i}` });
  }
  await assert.rejects(
    servicio.enviarMensajeChat('sol_1', 's1', { texto: 'Uno más' }),
    (e) => e instanceof ErrorHelpi && e.estado === 429,
  );
  avanzar(30);
  await servicio.enviarMensajeChat('sol_1', 's1', { texto: 'Ya pasó el tiempo' });

  // El servicio se republica y lo acepta otro prestador: chat aparte.
  almacen.datos.set('solicitudes/s1', { ...almacen.datos.get('solicitudes/s1'), prestadorUid: 'pres_2' });
  const nuevo = await servicio.obtenerChat('pres_2', 's1');
  assert.equal(nuevo.datos.mensajes.length, 0);
  await assert.rejects(
    servicio.obtenerChat('pres_1', 's1'),
    (e) => e instanceof ErrorHelpi && e.estado === 403,
  );
});

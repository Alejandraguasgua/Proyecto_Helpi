'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { ServicioHelpi } = require('../src/dominio');
const { crearPasarelaPrueba, pasaLuhn, validarTarjeta } = require('../src/pagos_prueba');
const { AlmacenEnMemoria } = require('./almacen_memoria_prueba');

/** Simula Express para ejecutar las rutas de la página de pago sin servidor. */
function rutasFalsas(pasarela) {
  const rutas = {};
  const aplicacion = {
    get: (ruta, ...fns) => { rutas[`GET ${ruta}`] = fns.at(-1); },
    post: (ruta, ...fns) => { rutas[`POST ${ruta}`] = fns.at(-1); },
  };
  pasarela.registrarRutas(aplicacion, { urlencoded: () => () => {} });

  return async (metodo, id, body = {}) => {
    const resultado = { estado: 200, html: '', redirige: null };
    const res = {
      status(e) { resultado.estado = e; return this; },
      send(h) { resultado.html = h; return this; },
      redirect(u) { resultado.redirige = u; return this; },
    };
    await rutas[`${metodo} /api/pago-prueba/:id`]({ params: { id }, body }, res);
    return resultado;
  };
}

async function escenario() {
  const ahora = new Date('2026-12-11T15:00:00.000Z');
  const almacen = new AlmacenEnMemoria();
  almacen.datos.set('usuarios/pres_1', {
    uid: 'pres_1',
    nombre: 'Pedro',
    rol: 'prestador',
    estadoProveedor: 'aprobado',
    perfilCompleto: true,
    suspendido: false,
    terminosAceptados: {
      documentoId: 'terminos_condiciones_helpi',
      versionTerminos: 'v1.0',
      avisoPrivacidadId: 'aviso_privacidad_helpi',
      versionPrivacidad: 'v1.0',
      fechaAceptacion: ahora.toISOString(),
    },
  });
  const servicio = new ServicioHelpi(almacen, () => ahora);
  const pasarela = crearPasarelaPrueba({ reloj: () => ahora });
  return { almacen, servicio, pasarela, llamar: rutasFalsas(pasarela) };
}

test('Pago de prueba: valida las tarjetas como un banco', () => {
  const ahora = new Date('2026-12-11T15:00:00.000Z');
  assert.equal(pasaLuhn('4111111111111111'), true);
  assert.equal(pasaLuhn('4111111111111112'), false);
  assert.match(validarTarjeta({ titular: 'Ana', numero: '4111 1111 1111 1112', vencimiento: '12/28', cvv: '123' }, ahora).error, /no es válido/);
  assert.match(validarTarjeta({ titular: 'Ana', numero: '4111111111111111', vencimiento: '11/26', cvv: '123' }, ahora).error, /vencida/);
  assert.equal(validarTarjeta({ titular: 'Ana', numero: '5555 5555 5555 4444', vencimiento: '12/26', cvv: '123' }, ahora).marca, 'Mastercard');
});

test('Pago de prueba: recarga aprobada acredita el saldo una sola vez', async () => {
  const { almacen, servicio, pasarela, llamar } = await escenario();

  const recarga = await servicio.crearRecarga('pres_1', 1000, pasarela, {
    appUrl: 'http://localhost:5000', servidorUrl: 'http://localhost:3000',
  });
  assert.equal(recarga.url, `http://localhost:3000/api/pago-prueba/${recarga.id}`);

  const pagina = await llamar('GET', recarga.id);
  assert.match(pagina.html, /USD 10\.00/);

  // Datos mal escritos: vuelve a mostrar el formulario con el error.
  const malo = await llamar('POST', recarga.id, { titular: 'Pedro Pérez', numero: '1234', vencimiento: '12/28', cvv: '123' });
  assert.equal(malo.estado, 400);
  assert.match(malo.html, /no es válido/);

  const pago = await llamar('POST', recarga.id, {
    accion: 'pagar', titular: 'Pedro Pérez', numero: '4111 1111 1111 1111', vencimiento: '12/28', cvv: '123',
  });
  const destino = new URL(pago.redirige);
  assert.equal(destino.pathname, '/api/payphone/respuesta');

  const resultado = await servicio.confirmarRecargaPayphone(
    destino.searchParams.get('id'), destino.searchParams.get('clientTransactionId'), pasarela,
  );
  assert.equal(resultado.acreditada, true);

  const billetera = await servicio.obtenerBilletera('pres_1');
  assert.equal(billetera.disponibleCentavos, 1000);
  assert.match(billetera.movimientos[0].descripcion, /Pago de prueba \(Visa 1111\)/);
  assert.equal(almacen.datos.get(`recargas/${recarga.id}`).pasarela, 'prueba');

  // Volver a abrir el enlace de respuesta no suma dos veces.
  const repetido = await servicio.confirmarRecargaPayphone(
    destino.searchParams.get('id'), destino.searchParams.get('clientTransactionId'), pasarela,
  );
  assert.equal(repetido.acreditada, false);
  assert.equal((await servicio.obtenerBilletera('pres_1')).disponibleCentavos, 1000);
});

test('Pago de prueba: tarjeta rechazada y cancelación no acreditan saldo', async () => {
  const { servicio, pasarela, llamar } = await escenario();
  const opciones = { appUrl: 'http://localhost:5000', servidorUrl: 'http://localhost:3000' };

  const r1 = await servicio.crearRecarga('pres_1', 500, pasarela, opciones);
  const pago = await llamar('POST', r1.id, {
    accion: 'pagar', titular: 'Pedro', numero: '4000 0000 0000 0002', vencimiento: '12/28', cvv: '123',
  });
  const destino = new URL(pago.redirige);
  const resultado = await servicio.confirmarRecargaPayphone(
    destino.searchParams.get('id'), destino.searchParams.get('clientTransactionId'), pasarela,
  );
  assert.equal(resultado.acreditada, false);

  const r2 = await servicio.crearRecarga('pres_1', 500, pasarela, opciones);
  const cancelado = await llamar('POST', r2.id, { accion: 'cancelar' });
  assert.equal(cancelado.redirige, 'http://localhost:5000/?recarga=cancelada');

  assert.equal((await servicio.obtenerBilletera('pres_1')).disponibleCentavos, 0);
});

'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { ServicioHelpi } = require('../src/dominio');
const { crearPasarelaStripe } = require('../src/pagos_stripe');
const { AlmacenEnMemoria } = require('./almacen_memoria_prueba');

const ahora = new Date('2026-12-14T15:00:00.000Z');

function usuario(almacen) {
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
}

/** Stripe falso: guarda lo que se le envía y responde como la API real. */
function stripeFalso({ pagada = true } = {}) {
  const llamadas = [];
  let sesion = null;

  const fetchFn = async (url, opciones) => {
    llamadas.push({ url, opciones });

    if (opciones.method === 'POST' && url.endsWith('/checkout/sessions')) {
      const campos = new URLSearchParams(opciones.body);
      sesion = {
        id: 'cs_test_a1B2c3',
        url: 'https://checkout.stripe.com/c/pay/cs_test_a1B2c3',
        client_reference_id: campos.get('client_reference_id'),
        amount_total: Number(campos.get('line_items[0][price_data][unit_amount]')),
        campos,
      };
      return { ok: true, status: 200, json: async () => ({ id: sesion.id, url: sesion.url }) };
    }

    if (opciones.method === 'GET' && url.includes('/checkout/sessions/cs_test_a1B2c3')) {
      return {
        ok: true,
        status: 200,
        json: async () => ({
          id: sesion.id,
          status: pagada ? 'complete' : 'open',
          payment_status: pagada ? 'paid' : 'unpaid',
          client_reference_id: sesion.client_reference_id,
          amount_total: sesion.amount_total,
          payment_intent: {
            id: 'pi_test_123',
            latest_charge: {
              id: 'ch_test_456',
              payment_method_details: { card: { brand: 'visa', last4: '4242' } },
            },
          },
        }),
      };
    }

    return { ok: false, status: 404, json: async () => ({ error: { message: 'No such session' } }) };
  };

  return { fetchFn, llamadas, sesion: () => sesion };
}

test('Stripe: solo acepta claves de prueba', () => {
  assert.equal(crearPasarelaStripe({ clave: '' }), null);
  assert.equal(crearPasarelaStripe({ clave: 'sk_live_123' }), null);
  assert.equal(crearPasarelaStripe({ clave: 'sk_test_123' }).modo, 'stripe');
});

test('Stripe: recarga pagada acredita el saldo con la tarjeta del comprobante', async () => {
  const almacen = new AlmacenEnMemoria();
  usuario(almacen);
  const servicio = new ServicioHelpi(almacen, () => ahora);
  const falso = stripeFalso();
  const pasarela = crearPasarelaStripe({ clave: 'sk_test_123', fetchFn: falso.fetchFn });

  const recarga = await servicio.crearRecarga('pres_1', 1500, pasarela, {
    appUrl: 'http://localhost:5000',
    servidorUrl: 'http://localhost:3000',
  });
  assert.equal(recarga.url, 'https://checkout.stripe.com/c/pay/cs_test_a1B2c3');

  const campos = falso.sesion().campos;
  assert.equal(campos.get('line_items[0][price_data][unit_amount]'), '1500');
  assert.equal(campos.get('line_items[0][price_data][currency]'), 'usd');
  assert.equal(campos.get('client_reference_id'), recarga.id);
  assert.equal(
    campos.get('success_url'),
    `http://localhost:3000/api/payphone/respuesta?clientTransactionId=${recarga.id}&id={CHECKOUT_SESSION_ID}`,
  );
  assert.equal(falso.llamadas[0].opciones.headers.Authorization, 'Bearer sk_test_123');

  // Stripe vuelve con el id de la sesión (texto, no número).
  const resultado = await servicio.confirmarRecargaPayphone('cs_test_a1B2c3', recarga.id, pasarela);
  assert.equal(resultado.acreditada, true);

  const billetera = await servicio.obtenerBilletera('pres_1');
  assert.equal(billetera.disponibleCentavos, 1500);
  assert.match(billetera.movimientos[0].descripcion, /Stripe \(Visa 4242\)/);
  assert.equal(almacen.datos.get(`recargas/${recarga.id}`).pasarela, 'stripe');

  const repetido = await servicio.confirmarRecargaPayphone('cs_test_a1B2c3', recarga.id, pasarela);
  assert.equal(repetido.acreditada, false);
});

test('Stripe: sesión sin pagar o id inválido no acredita', async () => {
  const almacen = new AlmacenEnMemoria();
  usuario(almacen);
  const servicio = new ServicioHelpi(almacen, () => ahora);
  const falso = stripeFalso({ pagada: false });
  const pasarela = crearPasarelaStripe({ clave: 'sk_test_123', fetchFn: falso.fetchFn });

  const recarga = await servicio.crearRecarga('pres_1', 500, pasarela, {
    appUrl: 'http://localhost:5000',
    servidorUrl: 'http://localhost:3000',
  });

  assert.equal((await servicio.confirmarRecargaPayphone('cs_test_a1B2c3', recarga.id, pasarela)).acreditada, false);
  assert.equal((await servicio.confirmarRecargaPayphone('../../v1/balance', recarga.id, pasarela)).acreditada, false);
  assert.equal((await servicio.obtenerBilletera('pres_1')).disponibleCentavos, 0);
});

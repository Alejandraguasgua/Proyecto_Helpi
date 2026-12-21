'use strict';

const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const assert = require('node:assert/strict');
const Stripe = require('stripe');
const { ServicioHelpi, ErrorHelpi } = require('../src/dominio');
const { crearPasarelaStripe } = require('../src/pagos_stripe');
const { crearAplicacion } = require('../src/aplicacion');
const { AlmacenEnMemoria } = require('./almacen_memoria_prueba');

const ahora = new Date('2026-12-14T15:00:00.000Z');
const fechaFutura = '2026-12-20T15:00:00.000Z';

function crearUsuariosYSolicitud(almacen, { montoCentavos = 1000, saldoCentavos = 500 } = {}) {
  const terminos = {
    documentoId: 'terminos_condiciones_helpi',
    versionTerminos: 'v1.0',
    avisoPrivacidadId: 'aviso_privacidad_helpi',
    versionPrivacidad: 'v1.0',
    fechaAceptacion: ahora.toISOString(),
  };

  almacen.datos.set('usuarios/sol_1', {
    uid: 'sol_1',
    nombre: 'Ana Solicitante',
    correo: 'ana@helpi.ec',
    rol: 'solicitante',
    perfilCompleto: true,
    suspendido: false,
    terminosAceptados: terminos,
  });

  almacen.datos.set('usuarios/pres_1', {
    uid: 'pres_1',
    nombre: 'Pedro Prestador',
    correo: 'pedro@helpi.ec',
    rol: 'prestador',
    estadoProveedor: 'aprobado',
    perfilCompleto: true,
    suspendido: false,
    disponibleParaTrabajar: true,
    terminosAceptados: terminos,
  });

  if (saldoCentavos > 0) {
    almacen.datos.set('billeteras/pres_1', {
      uid: 'pres_1',
      disponibleCentavos: saldoCentavos,
      retenidoCentavos: 0,
      totalRecargadoCentavos: saldoCentavos,
      totalComisionesCentavos: 0,
      actualizadoEn: ahora.toISOString(),
    });
  }

  almacen.datos.set('solicitudes/sol_req_1', {
    id: 'sol_req_1',
    solicitanteUid: 'sol_1',
    solicitanteNombre: 'Ana Solicitante',
    titulo: 'Reparación eléctrica',
    descripcion: 'Revisar tomacorrientes de la cocina',
    categoria: 'Reparaciones',
    montoCentavos,
    direccion: 'Av. 11 de Noviembre',
    ciudad: 'Riobamba',
    sector: 'ESPOCH',
    fechaServicio: fechaFutura,
    estado: 'Publicada',
    creadoEn: ahora.toISOString(),
    actualizadoEn: ahora.toISOString(),
  });
}

function crearVerificador(uid = 'pres_1') {
  return {
    async verifyIdToken(token) {
      if (token === 'token_pres') return { uid, email: 'pedro@helpi.ec' };
      if (token === 'token_admin') return { uid: 'admin_1', email: 'admin@helpi.ec' };
      throw new Error('Token inválido');
    },
  };
}

async function conServidor(app, fn) {
  const server = await new Promise((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });
  try {
    const { port } = server.address();
    await fn(`http://127.0.0.1:${port}`);
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
}

/** Stripe falso: guarda lo que se le envía y responde como la API real. */
function stripeFalso({ pagada = true, status = null } = {}) {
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
          status: status ?? (pagada ? 'complete' : 'open'),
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

test('Stripe: solo acepta claves de prueba (sk_test_ / rk_test_) y bloquea producción', () => {
  assert.equal(crearPasarelaStripe({ clave: '' }), null);
  assert.equal(crearPasarelaStripe({ clave: 'sk_live_123' }), null);
  assert.equal(crearPasarelaStripe({ clave: 'rk_live_123' }), null);
  assert.equal(crearPasarelaStripe({ clave: 'sk_test_123' }).modo, 'stripe');
  assert.equal(crearPasarelaStripe({ clave: 'rk_test_123' }).modo, 'stripe');
});

test('Stripe: recarga pagada acredita saldo una sola vez y expone ultimaRecargaAcreditada', async () => {
  const almacen = new AlmacenEnMemoria();
  crearUsuariosYSolicitud(almacen, { saldoCentavos: 0 });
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
    `http://localhost:3000/api/stripe/respuesta?clientTransactionId=${recarga.id}&id={CHECKOUT_SESSION_ID}`,
  );
  assert.equal(falso.llamadas[0].opciones.headers.Authorization, 'Bearer sk_test_123');

  // Stripe vuelve con el id de la sesión (texto, no número).
  const resultado = await servicio.confirmarRecarga('cs_test_a1B2c3', recarga.id, pasarela);
  assert.equal(resultado.acreditada, true);
  assert.equal(resultado.recargaId, recarga.id);

  const billetera = await servicio.obtenerBilletera('pres_1');
  assert.equal(billetera.disponibleCentavos, 1500);
  assert.equal(billetera.ultimaRecargaAcreditada?.id, recarga.id);
  assert.equal(billetera.ultimaRecargaAcreditada?.montoCentavos, 1500);
  assert.match(billetera.movimientos[0].descripcion, /Stripe \(Visa 4242\)/);
  assert.equal(almacen.datos.get(`recargas/${recarga.id}`).pasarela, 'stripe');

  // Confirmación repetida: no acredita dos veces.
  const repetido = await servicio.confirmarRecarga('cs_test_a1B2c3', recarga.id, pasarela);
  assert.equal(repetido.acreditada, false);
  assert.equal(repetido.motivo, 'ya_acreditada');
  assert.equal((await servicio.obtenerBilletera('pres_1')).disponibleCentavos, 1500);
});

test('Stripe: sesión sin pagar, expirada o id inválido no acredita saldo', async () => {
  const almacen = new AlmacenEnMemoria();
  crearUsuariosYSolicitud(almacen, { saldoCentavos: 0 });
  const servicio = new ServicioHelpi(almacen, () => ahora);
  const falso = stripeFalso({ pagada: false, status: 'expired' });
  const pasarela = crearPasarelaStripe({ clave: 'sk_test_123', fetchFn: falso.fetchFn });

  const recarga = await servicio.crearRecarga('pres_1', 500, pasarela, {
    appUrl: 'http://localhost:5000',
    servidorUrl: 'http://localhost:3000',
  });

  assert.equal((await servicio.confirmarRecarga('cs_test_a1B2c3', recarga.id, pasarela)).acreditada, false);
  assert.equal((await servicio.confirmarRecarga('../../v1/balance', recarga.id, pasarela)).acreditada, false);
  assert.equal((await servicio.obtenerBilletera('pres_1')).disponibleCentavos, 0);
  assert.equal(almacen.datos.get(`recargas/${recarga.id}`).estado, 'vencida');
});

test('Comisiones dinámicas: 13%, 10%, personalizada (7.5%), 0% y redondeo', async () => {
  const admin = { uid: 'admin_1', correo: 'admin@helpi.ec' };
  const casos = [
    { porcentaje: null, monto: 1000, esperada: 130 }, // defecto 13%
    { porcentaje: 10, monto: 1000, esperada: 100 }, // 10%
    { porcentaje: 7.5, monto: 1333, esperada: 100 }, // 1333 * 7.5% = 99.975 -> 100
    { porcentaje: 13, monto: 777, esperada: 101 }, // 777 * 13% = 101.01 -> 101
    { porcentaje: 0, monto: 2500, esperada: 0 }, // 0%
  ];

  for (const caso of casos) {
    const almacen = new AlmacenEnMemoria();
    crearUsuariosYSolicitud(almacen, { montoCentavos: caso.monto, saldoCentavos: 500 });
    const servicio = new ServicioHelpi(almacen, () => ahora);

    if (caso.porcentaje !== null) {
      await servicio.actualizarConfiguracionAdmin(admin, {
        comisionPorcentaje: caso.porcentaje,
      });
    }

    const aceptada = await servicio.cambiarEstado('pres_1', 'sol_req_1', 'aceptar');
    assert.equal(aceptada.comisionRetenidaCentavos, caso.esperada);
    assert.equal(aceptada.comisionPorcentajeAplicada, caso.porcentaje ?? 13);

    const saldo = almacen.datos.get('billeteras/pres_1');
    assert.equal(saldo.retenidoCentavos, caso.esperada);
    assert.equal(saldo.disponibleCentavos, 500 - caso.esperada);
  }
});

test('Comisión: saldo insuficiente bloquea aceptación; saldo exacto permite aceptar', async () => {
  const almacen = new AlmacenEnMemoria();
  crearUsuariosYSolicitud(almacen, { montoCentavos: 1000, saldoCentavos: 129 });
  const servicio = new ServicioHelpi(almacen, () => ahora);

  await assert.rejects(
    servicio.cambiarEstado('pres_1', 'sol_req_1', 'aceptar'),
    (e) => e instanceof ErrorHelpi && e.estado === 402,
  );

  // Saldo exacto igual a la comisión ($1,30 = 130 centavos).
  almacen.datos.get('billeteras/pres_1').disponibleCentavos = 130;
  const aceptada = await servicio.cambiarEstado('pres_1', 'sol_req_1', 'aceptar');
  assert.equal(aceptada.estado, 'Aceptada');
  assert.equal(almacen.datos.get('billeteras/pres_1').disponibleCentavos, 0);
  assert.equal(almacen.datos.get('billeteras/pres_1').retenidoCentavos, 130);
});

test('Comisión: liberación al cancelar, cobro definitivo al completar sin duplicar y preservación histórica', async () => {
  const admin = { uid: 'admin_1', correo: 'admin@helpi.ec' };

  // 1) Cancelación devuelve comisión retenida.
  {
    const almacen = new AlmacenEnMemoria();
    crearUsuariosYSolicitud(almacen, { montoCentavos: 1000, saldoCentavos: 500 });
    const servicio = new ServicioHelpi(almacen, () => ahora);
    await servicio.actualizarConfiguracionAdmin(admin, { comisionPorcentaje: 10 });

    await servicio.cambiarEstado('pres_1', 'sol_req_1', 'aceptar');
    assert.equal(almacen.datos.get('billeteras/pres_1').disponibleCentavos, 400);
    assert.equal(almacen.datos.get('billeteras/pres_1').retenidoCentavos, 100);

    // Aunque el admin cambie la comisión luego, al cancelar se libera la retenida (100).
    await servicio.actualizarConfiguracionAdmin(admin, { comisionPorcentaje: 20 });
    await servicio.cambiarEstado('sol_1', 'sol_req_1', 'cancelar', 'Cambio de planes');
    assert.equal(almacen.datos.get('billeteras/pres_1').disponibleCentavos, 500);
    assert.equal(almacen.datos.get('billeteras/pres_1').retenidoCentavos, 0);
  }

  // 2) Completar conserva la comisión histórica con la que se aceptó y no cobra doble.
  {
    const almacen = new AlmacenEnMemoria();
    crearUsuariosYSolicitud(almacen, { montoCentavos: 1000, saldoCentavos: 500 });
    const servicio = new ServicioHelpi(almacen, () => ahora);
    await servicio.actualizarConfiguracionAdmin(admin, { comisionPorcentaje: 10 });

    await servicio.cambiarEstado('pres_1', 'sol_req_1', 'aceptar');
    await servicio.actualizarConfiguracionAdmin(admin, { comisionPorcentaje: 25 });

    await servicio.cambiarEstado('pres_1', 'sol_req_1', 'iniciar');
    await servicio.cambiarEstado('pres_1', 'sol_req_1', 'finalizar');
    const completada = await servicio.cambiarEstado('sol_1', 'sol_req_1', 'confirmar');

    assert.equal(completada.estado, 'Completada');
    assert.equal(completada.comisionRetenidaCentavos, 100);
    assert.equal(completada.comisionPorcentajeAplicada, 10);
    const saldo = almacen.datos.get('billeteras/pres_1');
    assert.equal(saldo.disponibleCentavos, 400);
    assert.equal(saldo.retenidoCentavos, 0);
    assert.equal(saldo.totalComisionesCentavos, 100);
  }
});

test('Comisión: detecta cambio de comisión entre confirmación y envío (409 COMISION_ACTUALIZADA)', async () => {
  const admin = { uid: 'admin_1', correo: 'admin@helpi.ec' };
  const almacen = new AlmacenEnMemoria();
  crearUsuariosYSolicitud(almacen, { montoCentavos: 1000, saldoCentavos: 500 });
  const servicio = new ServicioHelpi(almacen, () => ahora);

  await servicio.actualizarConfiguracionAdmin(admin, { comisionPorcentaje: 10 });

  // El cliente vio 13% antes de que el admin la cambiara a 10%.
  await assert.rejects(
    servicio.cambiarEstado('pres_1', 'sol_req_1', 'aceptar', '', {
      comisionPorcentajeEsperado: 13,
    }),
    (e) => e instanceof ErrorHelpi && e.estado === 409 && e.code === 'COMISION_ACTUALIZADA',
  );

  // Con el porcentaje actualizado (10%), se acepta correctamente.
  const aceptada = await servicio.cambiarEstado('pres_1', 'sol_req_1', 'aceptar', '', {
    comisionPorcentajeEsperado: 10,
  });
  assert.equal(aceptada.comisionRetenidaCentavos, 100);
});

test('HTTP /api/billetera y /api/stripe/respuesta: Stripe configurado vs no configurado y sin rutas PayPhone', async () => {
  const almacen = new AlmacenEnMemoria();
  crearUsuariosYSolicitud(almacen, { saldoCentavos: 200 });

  // 1) Sin Stripe configurado: recargasDisponibles=false, POST /recargas devuelve 503 limpio.
  const appSinStripe = crearAplicacion({
    almacen,
    auth: crearVerificador(),
    pasarela: null,
  });

  await conServidor(appSinStripe, async (base) => {
    const resBilletera = await fetch(`${base}/api/billetera`, {
      headers: { Authorization: 'Bearer token_pres' },
    });
    assert.equal(resBilletera.status, 200);
    const data = await resBilletera.json();
    assert.equal(data.recargasDisponibles, false);
    assert.equal(data.modoPago, null);
    assert.equal(data.esModoPrueba, false);

    const resRecarga = await fetch(`${base}/api/billetera/recargas`, {
      method: 'POST',
      headers: {
        Authorization: 'Bearer token_pres',
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ montoCentavos: 1000 }),
    });
    assert.equal(resRecarga.status, 503);
    const err = await resRecarga.json();
    assert.equal(err.mensaje, 'Las recargas no están disponibles en este momento.');
    assert.doesNotMatch(err.mensaje, /STRIPE_SECRET_KEY|PAYPHONE|PAGOS_MODO/i);

    // Rutas eliminadas no deben existir (ni públicas ni autenticadas).
    const resPayphone = await fetch(
      `${base}/api/payphone/respuesta?id=1&clientTransactionId=x`,
      { headers: { Authorization: 'Bearer token_pres' } },
    );
    assert.equal(resPayphone.status, 404);
    const resSimulador = await fetch(`${base}/api/pago-prueba/REC_1`, {
      headers: { Authorization: 'Bearer token_pres' },
    });
    assert.equal(resSimulador.status, 404);
  });

  // 2) Con Stripe configurado: recargasDisponibles=true y /api/stripe/respuesta redirige correctamente.
  const falso = stripeFalso({ pagada: true });
  const pasarela = crearPasarelaStripe({ clave: 'sk_test_123', fetchFn: falso.fetchFn });
  const appConStripe = crearAplicacion({
    almacen,
    auth: crearVerificador(),
    pasarela,
  });

  await conServidor(appConStripe, async (base) => {
    const resBilletera = await fetch(`${base}/api/billetera`, {
      headers: { Authorization: 'Bearer token_pres' },
    });
    const data = await resBilletera.json();
    assert.equal(data.recargasDisponibles, true);
    assert.equal(data.modoPago, 'stripe');
    assert.equal(data.esModoPrueba, true);

    const resCrear = await fetch(`${base}/api/billetera/recargas`, {
      method: 'POST',
      headers: {
        Authorization: 'Bearer token_pres',
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ montoCentavos: 1000 }),
    });
    assert.equal(resCrear.status, 200);
    const creada = await resCrear.json();

    const resResp = await fetch(
      `${base}/api/stripe/respuesta?clientTransactionId=${encodeURIComponent(creada.id)}&id=cs_test_a1B2c3`,
      { redirect: 'manual' },
    );
    assert.equal(resResp.status, 302);
    assert.match(
      resResp.headers.get('location') || '',
      new RegExp(`\\?recarga=exitosa&recargaId=${creada.id}$`),
    );
  });
});

test('PASO 15.2: Retorno diferenciado Android (Deep Link HTML) vs Web y cancelación limpia', async () => {
  const almacen = new AlmacenEnMemoria();
  crearUsuariosYSolicitud(almacen, { saldoCentavos: 0 });
  const falso = stripeFalso({ pagada: true });
  const pasarela = crearPasarelaStripe({ clave: 'sk_test_123', fetchFn: falso.fetchFn });
  const app = crearAplicacion({
    almacen,
    auth: crearVerificador(),
    pasarela,
  });

  await conServidor(app, async (base) => {
    // 1) Recarga desde Android: retorno devuelve página HTML con Deep Link helpi:// y botón "Volver a Helpi".
    const resCrearAndroid = await fetch(`${base}/api/billetera/recargas`, {
      method: 'POST',
      headers: {
        Authorization: 'Bearer token_pres',
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ montoCentavos: 1000, plataforma: 'android' }),
    });
    assert.equal(resCrearAndroid.status, 200);
    const recAndroid = await resCrearAndroid.json();
    assert.equal(recAndroid.plataforma, 'android');

    const resRetornoAndroid = await fetch(
      `${base}/api/stripe/respuesta?clientTransactionId=${recAndroid.id}&id=cs_test_a1B2c3`,
      { redirect: 'manual' },
    );
    assert.equal(resRetornoAndroid.status, 200);
    const html = await resRetornoAndroid.text();
    assert.match(html, new RegExp(`helpi://billetera/resultado\\?estado=exitosa&recargaId=${recAndroid.id}`));
    assert.match(html, /Volver a Helpi/);
    assert.doesNotMatch(html, /localhost:5000/);

    // 2) Cancelación desde Android: marca cancelada, no acredita y redirige con Deep Link.
    const falsoCancel = stripeFalso({ pagada: false, status: 'open' });
    const pasarelaCancel = crearPasarelaStripe({ clave: 'sk_test_123', fetchFn: falsoCancel.fetchFn });
    const appCancel = crearAplicacion({
      almacen,
      auth: crearVerificador(),
      pasarela: pasarelaCancel,
    });
    await conServidor(appCancel, async (baseCancel) => {
      const r2 = await fetch(`${baseCancel}/api/billetera/recargas`, {
        method: 'POST',
        headers: {
          Authorization: 'Bearer token_pres',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ montoCentavos: 500, plataforma: 'android' }),
      });
      const rec2 = await r2.json();
      const resCancel = await fetch(
        `${baseCancel}/api/stripe/cancelado?clientTransactionId=${rec2.id}`,
        { redirect: 'manual' },
      );
      assert.equal(resCancel.status, 200);
      const htmlCancel = await resCancel.text();
      assert.match(htmlCancel, new RegExp(`helpi://billetera/resultado\\?estado=cancelada&recargaId=${rec2.id}`));
      assert.equal(almacen.datos.get(`recargas/${rec2.id}`).estado, 'cancelada');
      const billetera = await (
        await fetch(`${baseCancel}/api/billetera`, {
          headers: { Authorization: 'Bearer token_pres' },
        })
      ).json();
      assert.equal(billetera.recargasPendientes, 0);
    });
  });
});

test('PASO 15.2: Integridad estricta rechaza monto incorrecto, moneda distinta de USD y livemode=true', async () => {
  const almacen = new AlmacenEnMemoria();
  crearUsuariosYSolicitud(almacen, { saldoCentavos: 0 });
  const servicio = new ServicioHelpi(almacen, () => ahora);
  const falso = stripeFalso({ pagada: true });
  const pasarela = crearPasarelaStripe({ clave: 'sk_test_123', fetchFn: falso.fetchFn });

  // Monto incorrecto (solicitó 1000, Stripe reporta 500)
  const rMonto = await servicio.crearRecarga('pres_1', 1000, pasarela);
  const resMonto = await servicio.procesarEstadoRecargaDesdeStripe(rMonto.id, {
    sessionId: 'cs_test_a1B2c3',
    clientTransactionId: rMonto.id,
    uidMetadata: 'pres_1',
    amount: 500,
    currency: 'usd',
    livemode: false,
    estadoNormalizado: 'acreditable',
  });
  assert.equal(resMonto.acreditada, false);
  assert.equal(resMonto.motivo, 'monto_no_coincide');
  assert.equal(almacen.datos.get(`recargas/${rMonto.id}`).estado, 'requiere_revision');

  // Moneda incorrecta (EUR en lugar de USD)
  const rMoneda = await servicio.crearRecarga('pres_1', 1000, pasarela);
  const resMoneda = await servicio.procesarEstadoRecargaDesdeStripe(rMoneda.id, {
    sessionId: 'cs_test_a1B2c3',
    clientTransactionId: rMoneda.id,
    uidMetadata: 'pres_1',
    amount: 1000,
    currency: 'eur',
    livemode: false,
    estadoNormalizado: 'acreditable',
  });
  assert.equal(resMoneda.acreditada, false);
  assert.equal(resMoneda.motivo, 'moneda_invalida');
  assert.equal(almacen.datos.get(`recargas/${rMoneda.id}`).estado, 'requiere_revision');

  // Entorno livemode=true bloqueado
  const rLive = await servicio.crearRecarga('pres_1', 1000, pasarela);
  const resLive = await servicio.procesarEstadoRecargaDesdeStripe(rLive.id, {
    sessionId: 'cs_test_a1B2c3',
    clientTransactionId: rLive.id,
    uidMetadata: 'pres_1',
    amount: 1000,
    currency: 'usd',
    livemode: true,
    estadoNormalizado: 'acreditable',
  });
  assert.equal(resLive.acreditada, false);
  assert.equal(resLive.motivo, 'entorno_no_permitido');
  assert.equal((await servicio.obtenerBilletera('pres_1')).disponibleCentavos, 0);
});

test('PASO 15.2: Webhook oficial (firma válida, firma inválida, duplicado, cierre de navegador, failed y expired)', async () => {
  const almacen = new AlmacenEnMemoria();
  crearUsuariosYSolicitud(almacen, { saldoCentavos: 0 });
  const webhookSecret = 'whsec_test_helpi_secret_123456';
  const falso = stripeFalso({ pagada: true });
  const pasarela = crearPasarelaStripe({
    clave: 'sk_test_123',
    webhookSecret,
    fetchFn: falso.fetchFn,
  });
  const app = crearAplicacion({
    almacen,
    auth: crearVerificador(),
    pasarela,
  });

  const stripeTest = new Stripe('sk_test_123');
  const enviarWebhook = async (base, payloadObj, firmaPersonalizada = null) => {
    const payload = JSON.stringify(payloadObj);
    const header =
      firmaPersonalizada ??
      stripeTest.webhooks.generateTestHeaderString({
        payload,
        secret: webhookSecret,
      });
    return fetch(`${base}/api/stripe/webhook`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'stripe-signature': header,
      },
      body: payload,
    });
  };

  await conServidor(app, async (base) => {
    // 1) Firma inválida -> HTTP 400, no acredita
    const resInvalida = await enviarWebhook(
      base,
      { id: 'evt_bad', type: 'checkout.session.completed', data: { object: {} } },
      't=12345,v1=firma_falsa',
    );
    assert.equal(resInvalida.status, 400);

    // 2) Cierre de navegador antes del retorno: webhook checkout.session.completed acredita
    const rec1 = await (
      await fetch(`${base}/api/billetera/recargas`, {
        method: 'POST',
        headers: {
          Authorization: 'Bearer token_pres',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ montoCentavos: 1200, plataforma: 'android' }),
      })
    ).json();

    const eventoOk = {
      id: 'evt_ok_1',
      type: 'checkout.session.completed',
      data: {
        object: {
          id: 'cs_test_a1B2c3',
          status: 'complete',
          payment_status: 'paid',
          client_reference_id: rec1.id,
          metadata: { clientTransactionId: rec1.id, uid: 'pres_1', plataforma: 'android' },
          amount_total: 1200,
          currency: 'usd',
          livemode: false,
          payment_intent: 'pi_test_wh_1',
        },
      },
    };
    const rWh1 = await enviarWebhook(base, eventoOk);
    assert.equal(rWh1.status, 200);
    const b1 = await rWh1.json();
    assert.equal(b1.acreditada, true);

    // 3) Webhook duplicado -> idempotente, no vuelve a acreditar
    const rWhDup = await enviarWebhook(base, eventoOk);
    assert.equal(rWhDup.status, 200);
    const bDup = await rWhDup.json();
    assert.equal(bDup.acreditada, false);
    assert.equal(bDup.motivo, 'ya_acreditada');
    assert.equal(almacen.datos.get('billeteras/pres_1').disponibleCentavos, 1200);

    // 4) checkout.session.async_payment_failed -> rechazada y sin aviso pendiente
    const recFail = await (
      await fetch(`${base}/api/billetera/recargas`, {
        method: 'POST',
        headers: {
          Authorization: 'Bearer token_pres',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ montoCentavos: 500, plataforma: 'web' }),
      })
    ).json();
    const rFail = await enviarWebhook(base, {
      id: 'evt_fail_1',
      type: 'checkout.session.async_payment_failed',
      data: {
        object: {
          id: 'cs_test_a1B2c3',
          client_reference_id: recFail.id,
          metadata: { clientTransactionId: recFail.id, uid: 'pres_1' },
          livemode: false,
        },
      },
    });
    assert.equal(rFail.status, 200);
    assert.equal(almacen.datos.get(`recargas/${recFail.id}`).estado, 'rechazada');

    // 5) checkout.session.expired -> vencida y sin aviso pendiente
    const recExp = await (
      await fetch(`${base}/api/billetera/recargas`, {
        method: 'POST',
        headers: {
          Authorization: 'Bearer token_pres',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ montoCentavos: 500, plataforma: 'web' }),
      })
    ).json();
    const rExp = await enviarWebhook(base, {
      id: 'evt_exp_1',
      type: 'checkout.session.expired',
      data: {
        object: {
          id: 'cs_test_a1B2c3',
          client_reference_id: recExp.id,
          metadata: { clientTransactionId: recExp.id, uid: 'pres_1' },
          livemode: false,
        },
      },
    });
    assert.equal(rExp.status, 200);
    assert.equal(almacen.datos.get(`recargas/${recExp.id}`).estado, 'vencida');
    const bilFinal = await (
      await fetch(`${base}/api/billetera`, {
        headers: { Authorization: 'Bearer token_pres' },
      })
    ).json();
    assert.equal(bilFinal.recargasPendientes, 0);
    assert.equal(bilFinal.disponibleCentavos, 1200);
  });
});

test('PASO 15.2: Sincronización manual consulta Stripe y acreditación concurrente (webhook + retorno + sync) no duplica', async () => {
  const almacen = new AlmacenEnMemoria();
  crearUsuariosYSolicitud(almacen, { saldoCentavos: 0 });
  const servicio = new ServicioHelpi(almacen, () => ahora);

  // 1) Pago todavía abierto en Stripe: sincronizar NO lo vence ni lo falla aunque pasen 30 min.
  const falsoAbierto = stripeFalso({ pagada: false, status: 'open' });
  const pasarelaAbierto = crearPasarelaStripe({
    clave: 'sk_test_123',
    fetchFn: falsoAbierto.fetchFn,
  });
  const recPend = await servicio.crearRecarga('pres_1', 700, pasarelaAbierto);
  // Simular que pasaron 45 minutos: sin confirmar expiración en Stripe debe seguir pendiente.
  const recDoc = almacen.datos.get(`recargas/${recPend.id}`);
  recDoc.creada = new Date(ahora.getTime() - 45 * 60 * 1000).toISOString();

  const syncPend = await servicio.sincronizarRecargas('pres_1', pasarelaAbierto);
  assert.equal(syncPend.recargasPendientes, 1);
  assert.equal(syncPend.resumenSincronizacion.enProceso, 1);
  assert.equal(almacen.datos.get(`recargas/${recPend.id}`).estado, 'pendiente');

  // 2) Cuando Stripe marca pagada y concurren retorno + webhook + sincronizar -> acredita UNA sola vez.
  const falsoPagado = stripeFalso({ pagada: true, status: 'complete' });
  // Inicializar la sesión interna con el mismo monto/referencia
  const pasarelaPagado = crearPasarelaStripe({
    clave: 'sk_test_123',
    fetchFn: async (url, opciones) => {
      if (opciones.method === 'GET' && url.includes('/checkout/sessions/cs_test_a1B2c3')) {
        return {
          ok: true,
          status: 200,
          json: async () => ({
            id: 'cs_test_a1B2c3',
            status: 'complete',
            payment_status: 'paid',
            client_reference_id: recPend.id,
            metadata: { clientTransactionId: recPend.id, uid: 'pres_1' },
            amount_total: 700,
            currency: 'usd',
            livemode: false,
            payment_intent: {
              id: 'pi_test_conc',
              status: 'succeeded',
              latest_charge: {
                id: 'ch_test_conc',
                payment_method_details: { card: { brand: 'visa', last4: '4242' } },
              },
            },
          }),
        };
      }
      return falsoPagado.fetchFn(url, opciones);
    },
  });

  const eventoConc = {
    id: 'evt_conc_1',
    type: 'checkout.session.completed',
    data: {
      object: {
        id: 'cs_test_a1B2c3',
        status: 'complete',
        payment_status: 'paid',
        client_reference_id: recPend.id,
        metadata: { clientTransactionId: recPend.id, uid: 'pres_1' },
        amount_total: 700,
        currency: 'usd',
        livemode: false,
        payment_intent: 'pi_test_conc',
      },
    },
  };

  const [r1, r2, r3] = await Promise.all([
    servicio.confirmarRecarga('cs_test_a1B2c3', recPend.id, pasarelaPagado, { origen: 'retorno' }),
    servicio.procesarEventoWebhookStripe(eventoConc, pasarelaPagado),
    servicio.sincronizarRecargas('pres_1', pasarelaPagado),
  ]);

  const billeteraFinal = await servicio.obtenerBilletera('pres_1');
  assert.equal(billeteraFinal.disponibleCentavos, 700);
  assert.equal(billeteraFinal.recargasPendientes, 0);
  assert.equal(billeteraFinal.movimientos.length, 1);
  // Al menos uno acreditó (los demás vieron ya_acreditada).
  assert.ok(r1.acreditada || r2.acreditada || r3.resumenSincronizacion.acreditadasAhora === 1);
});

test('Compatibilidad histórica: lee movimientos y recargas antiguas de PayPhone/prueba sin errores', async () => {
  const almacen = new AlmacenEnMemoria();
  crearUsuariosYSolicitud(almacen, { saldoCentavos: 1500 });
  almacen.datos.set('movimientos_billetera/mov_hist_1', {
    id: 'mov_hist_1',
    uid: 'pres_1',
    tipo: 'recarga',
    montoCentavos: 1000,
    disponibleDespues: 1000,
    retenidoDespues: 0,
    referencia: 'REC_OLD_1',
    descripcion: 'Recarga con Payphone (Visa 1234)',
    creada: '2026-10-01T10:00:00.000Z',
  });
  almacen.datos.set('recargas/REC_OLD_1', {
    id: 'REC_OLD_1',
    uid: 'pres_1',
    montoCentavos: 1000,
    estado: 'acreditada',
    transaccionPayphone: 98765,
    creadoEn: '2026-10-01T10:00:00.000Z',
    acreditadaEn: '2026-10-01T10:01:00.000Z',
  });

  const servicio = new ServicioHelpi(almacen, () => ahora);
  const billetera = await servicio.obtenerBilletera('pres_1');
  assert.equal(billetera.disponibleCentavos, 1500);
  assert.equal(billetera.movimientos.length, 1);
  assert.equal(billetera.movimientos[0].descripcion, 'Recarga con Payphone (Visa 1234)');
  assert.equal(billetera.ultimaRecargaAcreditada?.id, 'REC_OLD_1');
});

test('Higiene de código: no existen archivos ni referencias operativas de PayPhone o simulador en backend', () => {
  const srcDir = path.join(__dirname, '..', 'src');
  assert.equal(fs.existsSync(path.join(srcDir, 'pagos_payphone.js')), false);
  assert.equal(fs.existsSync(path.join(srcDir, 'pagos_prueba.js')), false);

  const archivos = fs.readdirSync(srcDir).filter((f) => f.endsWith('.js'));
  for (const archivo of archivos) {
    const contenido = fs.readFileSync(path.join(srcDir, archivo), 'utf8');
    assert.doesNotMatch(contenido, /payphone/i, `Referencia operativa a PayPhone en ${archivo}`);
    assert.doesNotMatch(contenido, /pagos_prueba/i, `Referencia a pagos_prueba en ${archivo}`);
  }
});

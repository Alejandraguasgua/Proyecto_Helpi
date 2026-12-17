'use strict';

// Recargas de saldo con STRIPE en MODO DE PRUEBA (sandbox). No se cobra dinero real.
//
// Usa Stripe Checkout: la página de pago segura de Stripe. El flujo es igual
// al de Payphone y al de los pagos de prueba:
//   1. preparar(): crea una "Checkout Session" y devuelve su enlace.
//   2. El usuario paga en la página de Stripe.
//   3. Stripe redirige a responseUrl con ?id={CHECKOUT_SESSION_ID}&clientTransactionId=...
//   4. confirmar(): consulta la sesión en Stripe y devuelve el resultado con el
//      mismo formato que Payphone (statusCode 3 = aprobado).
//
// Variables en el .env de servidor_helpi:
//   PAGOS_MODO=stripe
//   STRIPE_SECRET_KEY=sk_test_...   (Stripe Dashboard > Developers > API keys)
//
// Solo se aceptan claves de PRUEBA (sk_test_ / rk_test_). Con una clave real
// (sk_live_) el servidor se niega a usar Stripe, para no cobrar dinero de verdad.
//
// Tarjetas de prueba de Stripe (cualquier fecha futura, cualquier CVC):
//   4242 4242 4242 4242 → aprobada
//   4000 0000 0000 0002 → rechazada
//   4000 0025 0000 3155 → pide autenticación 3D Secure

const { ErrorHelpi } = require('./dominio');

const API = 'https://api.stripe.com/v1';

const MARCAS = {
  visa: 'Visa',
  mastercard: 'Mastercard',
  amex: 'American Express',
  diners: 'Diners Club',
  discover: 'Discover',
  jcb: 'JCB',
  unionpay: 'UnionPay',
};

function crearPasarelaStripe({
  clave = process.env.STRIPE_SECRET_KEY,
  fetchFn = globalThis.fetch,
} = {}) {
  const secreta = String(clave || '').trim();

  if (!secreta) {
    console.warn('Stripe no configurado: falta STRIPE_SECRET_KEY en el .env. Las recargas quedan desactivadas.');
    return null;
  }

  if (!/^(sk|rk)_test_/.test(secreta)) {
    console.error(
      'STRIPE_SECRET_KEY no es una clave de PRUEBA (debe empezar con sk_test_). ' +
        'Por seguridad no se usará Stripe: este proyecto solo permite pagos de prueba.',
    );
    return null;
  }

  console.warn('Pagos con STRIPE en modo de prueba: usa la tarjeta 4242 4242 4242 4242. No se cobra dinero real.');

  async function llamar(metodo, ruta, campos) {
    const opciones = {
      method: metodo,
      headers: { Authorization: `Bearer ${secreta}` },
      signal: AbortSignal.timeout(15000),
    };

    if (campos) {
      opciones.headers['Content-Type'] = 'application/x-www-form-urlencoded';
      opciones.body = new URLSearchParams(campos).toString();
    }

    const respuesta = await fetchFn(`${API}${ruta}`, opciones);
    const datos = await respuesta.json().catch(() => ({}));

    if (!respuesta.ok) {
      throw new ErrorHelpi(
        502,
        `Stripe: ${datos?.error?.message || `respondió ${respuesta.status}`}`,
      );
    }
    return datos;
  }

  return {
    nombre: 'Stripe',
    modo: 'stripe',

    /** Stripe devuelve el id de la Checkout Session, no un número. */
    idTransaccionValido: (id) => /^cs_test_[A-Za-z0-9]+$/.test(String(id)),

    async preparar({ clientTransactionId, montoCentavos, responseUrl, cancellationUrl, referencia }) {
      // Stripe reemplaza {CHECKOUT_SESSION_ID} por el id de la sesión al volver.
      const exito = new URL(responseUrl);
      exito.searchParams.set('clientTransactionId', clientTransactionId);
      const urlExito = `${exito.toString()}&id={CHECKOUT_SESSION_ID}`;

      const sesion = await llamar('POST', '/checkout/sessions', {
        mode: 'payment',
        locale: 'es',
        // Sin payment_method_types: Stripe ya no lo acepta (API 2026-09-30).
        // Los métodos de pago (tarjeta incluida) se activan en el panel de Stripe.
        client_reference_id: clientTransactionId,
        'metadata[clientTransactionId]': clientTransactionId,
        'line_items[0][quantity]': '1',
        'line_items[0][price_data][currency]': 'usd',
        'line_items[0][price_data][unit_amount]': String(montoCentavos),
        'line_items[0][price_data][product_data][name]': referencia || 'Recarga de saldo',
        success_url: urlExito,
        cancel_url: cancellationUrl,
      });

      return { paymentId: sesion.id, url: sesion.url, urlApp: null };
    },

    async confirmar(id, clientTxId) {
      const idSesion = String(id || '');
      if (!/^cs_test_[A-Za-z0-9]+$/.test(idSesion)) {
        return { statusCode: 2, transactionStatus: 'Canceled', message: 'Sesión de pago no válida.' };
      }

      const sesion = await llamar(
        'GET',
        `/checkout/sessions/${encodeURIComponent(idSesion)}?expand[]=payment_intent.latest_charge`,
      );

      const pagada = sesion.status === 'complete' && sesion.payment_status === 'paid';
      const cargo = sesion.payment_intent?.latest_charge;
      const tarjeta = cargo?.payment_method_details?.card;

      return {
        statusCode: pagada ? 3 : 2,
        transactionStatus: pagada ? 'Approved' : 'Canceled',
        message: pagada ? null : 'El pago no se completó en Stripe.',
        clientTransactionId: sesion.client_reference_id ?? clientTxId,
        amount: sesion.amount_total,
        transactionId: sesion.payment_intent?.id ?? idSesion,
        authorizationCode: cargo?.id ?? null,
        cardBrand: tarjeta ? (MARCAS[tarjeta.brand] ?? tarjeta.brand) : null,
        lastDigits: tarjeta?.last4 ?? null,
      };
    },
  };
}

module.exports = { crearPasarelaStripe };

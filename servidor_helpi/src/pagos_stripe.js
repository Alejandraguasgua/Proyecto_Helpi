'use strict';

// Recargas de saldo con STRIPE en MODO DE PRUEBA (sandbox). No se cobra dinero real.
//
// Usa Stripe Checkout (página segura de Stripe) + Webhooks oficiales (SDK `stripe`):
//   1. preparar(): crea una Checkout Session con metadata (uid, plataforma, clientTransactionId).
//   2. El usuario completa o cancela el pago en Stripe Checkout.
//   3. Confirmación por triple vía idempotente:
//      - Webhook oficial: POST /api/stripe/webhook (firma validada con STRIPE_WEBHOOK_SECRET)
//      - Retorno del navegador / Deep Link: GET /api/stripe/respuesta y /api/stripe/cancelado
//      - Sincronización manual / al reanudar la app: POST /api/billetera/recargas/sincronizar
//
// Variables en el .env de servidor_helpi:
//   PAGOS_MODO=stripe
//   STRIPE_SECRET_KEY=sk_test_...
//   STRIPE_WEBHOOK_SECRET=whsec_... (opcional en desarrollo local sin Stripe CLI)
//
// Solo se aceptan claves de PRUEBA (sk_test_ / rk_test_). Con una clave real
// (sk_live_) el servidor se niega a usar Stripe, para no cobrar dinero de verdad.

const Stripe = require('stripe');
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

const REGEX_SESSION_TEST = /^cs_test_[A-Za-z0-9_]+$/;

/** Normaliza un objeto Checkout Session de Stripe (de API o de Webhook). */
function normalizarSesionStripe(sesion, clientTxIdFallback = null) {
  const idSesion = String(sesion?.id || '');
  const sessionStatus = String(sesion?.status || '').toLowerCase();
  const paymentStatus = String(sesion?.payment_status || '').toLowerCase();
  const paymentIntent =
    sesion?.payment_intent && typeof sesion.payment_intent === 'object'
      ? sesion.payment_intent
      : null;
  const paymentIntentStatus = String(paymentIntent?.status || '').toLowerCase() || null;
  const cargo = paymentIntent?.latest_charge && typeof paymentIntent.latest_charge === 'object'
    ? paymentIntent.latest_charge
    : null;
  const tarjeta = cargo?.payment_method_details?.card ?? null;

  let estadoNormalizado = 'pendiente';
  if (sessionStatus === 'complete' && paymentStatus === 'paid') {
    estadoNormalizado = 'acreditable';
  } else if (
    paymentIntentStatus === 'processing' ||
    (sessionStatus === 'complete' && paymentStatus === 'unpaid')
  ) {
    estadoNormalizado = 'en_procesamiento';
  } else if (sessionStatus === 'expired') {
    estadoNormalizado = 'vencida';
  } else if (paymentIntentStatus === 'canceled') {
    estadoNormalizado = 'rechazada';
  }

  const pagada = estadoNormalizado === 'acreditable';

  return {
    sessionId: idSesion,
    sessionStatus,
    paymentStatus,
    paymentIntentStatus,
    estadoNormalizado,
    livemode: Boolean(sesion?.livemode),
    currency: String(sesion?.currency || 'usd').toLowerCase(),
    uidMetadata: sesion?.metadata?.uid ? String(sesion.metadata.uid) : null,
    plataformaMetadata: sesion?.metadata?.plataforma
      ? String(sesion.metadata.plataforma)
      : null,
    statusCode: pagada ? 3 : 2,
    transactionStatus: pagada
      ? 'Approved'
      : estadoNormalizado === 'en_procesamiento'
      ? 'Pending'
      : estadoNormalizado === 'vencida'
      ? 'Expired'
      : 'Canceled',
    message: pagada
      ? null
      : estadoNormalizado === 'en_procesamiento'
      ? 'Tu pago todavía está en proceso.'
      : estadoNormalizado === 'vencida'
      ? 'La sesión de pago venció.'
      : 'El pago no se completó en Stripe.',
    clientTransactionId:
      sesion?.client_reference_id ??
      sesion?.metadata?.clientTransactionId ??
      clientTxIdFallback,
    amount: sesion?.amount_total,
    transactionId:
      paymentIntent?.id ??
      (typeof sesion?.payment_intent === 'string' ? sesion.payment_intent : null) ??
      idSesion,
    authorizationCode: cargo?.id ?? null,
    cardBrand: tarjeta ? (MARCAS[tarjeta.brand] ?? tarjeta.brand) : null,
    lastDigits: tarjeta?.last4 ?? null,
  };
}

function crearPasarelaStripe({
  clave = process.env.STRIPE_SECRET_KEY,
  webhookSecret = process.env.STRIPE_WEBHOOK_SECRET,
  fetchFn = globalThis.fetch,
} = {}) {
  const secreta = String(clave || '').trim();
  const secretoWebhook = String(webhookSecret || '').trim();

  if (!secreta) {
    console.warn(
      'Stripe no configurado: falta STRIPE_SECRET_KEY en el .env. Las recargas quedan desactivadas.',
    );
    return null;
  }

  if (!/^(sk|rk)_test_/.test(secreta)) {
    console.error(
      'STRIPE_SECRET_KEY no es una clave de PRUEBA (debe empezar con sk_test_). ' +
        'Por seguridad no se usará Stripe: este proyecto solo permite pagos de prueba.',
    );
    return null;
  }

  const clienteStripe = new Stripe(secreta);

  console.warn(
    'Pagos con STRIPE en modo de prueba: usa la tarjeta 4242 4242 4242 4242. No se cobra dinero real.',
  );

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
    webhookConfigurado: Boolean(secretoWebhook),

    /** Stripe devuelve el id de la Checkout Session (cs_test_...). */
    idTransaccionValido: (id) => REGEX_SESSION_TEST.test(String(id || '')),

    /**
     * Valida la firma criptográfica oficial de Stripe usando el cuerpo crudo (Buffer/string).
     * Lanza ErrorHelpi(400) si la firma es inválida o falta.
     */
    construirEventoWebhook(rawBody, firma) {
      if (!secretoWebhook) {
        throw new ErrorHelpi(
          503,
          'Webhook de Stripe no configurado en el servidor.',
          'WEBHOOK_NO_CONFIGURADO',
        );
      }
      const encabezado = String(firma || '').trim();
      if (!encabezado) {
        throw new ErrorHelpi(400, 'Falta la firma de Stripe.', 'FIRMA_INVALIDA');
      }
      try {
        return clienteStripe.webhooks.constructEvent(
          rawBody,
          encabezado,
          secretoWebhook,
        );
      } catch (error) {
        throw new ErrorHelpi(
          400,
          'Firma de webhook de Stripe inválida.',
          'FIRMA_INVALIDA',
        );
      }
    },

    normalizarSesion: normalizarSesionStripe,

    async preparar({
      clientTransactionId,
      montoCentavos,
      responseUrl,
      cancellationUrl,
      referencia,
      uid = null,
      plataforma = 'web',
    }) {
      // Stripe reemplaza {CHECKOUT_SESSION_ID} por el id de la sesión al volver.
      const exito = new URL(responseUrl);
      exito.searchParams.set('clientTransactionId', clientTransactionId);
      const urlExito = `${exito.toString()}&id={CHECKOUT_SESSION_ID}`;

      const campos = {
        mode: 'payment',
        locale: 'es',
        client_reference_id: clientTransactionId,
        'metadata[clientTransactionId]': clientTransactionId,
        'metadata[plataforma]': plataforma === 'android' ? 'android' : 'web',
        'line_items[0][quantity]': '1',
        'line_items[0][price_data][currency]': 'usd',
        'line_items[0][price_data][unit_amount]': String(montoCentavos),
        'line_items[0][price_data][product_data][name]':
          referencia || 'Recarga de saldo',
        success_url: urlExito,
        cancel_url: cancellationUrl,
      };
      if (uid) {
        campos['metadata[uid]'] = String(uid);
      }

      const sesion = await llamar('POST', '/checkout/sessions', campos);

      return { paymentId: sesion.id, url: sesion.url, urlApp: null };
    },

    async confirmar(id, clientTxId) {
      const idSesion = String(id || '');
      if (!REGEX_SESSION_TEST.test(idSesion)) {
        return {
          sessionId: idSesion,
          estadoNormalizado: 'rechazada',
          statusCode: 2,
          transactionStatus: 'Canceled',
          message: 'Sesión de pago no válida.',
        };
      }

      const sesion = await llamar(
        'GET',
        `/checkout/sessions/${encodeURIComponent(idSesion)}?expand[]=payment_intent.latest_charge`,
      );

      return normalizarSesionStripe(sesion, clientTxId);
    },
  };
}

module.exports = { crearPasarelaStripe, normalizarSesionStripe };

'use strict';

// Conexión con Payphone (Ecuador) para recargar saldo con tarjeta,
// usando el "botón de pago por redirección":
//   1. Prepare: el servidor crea el cobro y Payphone devuelve el enlace del formulario.
//   2. El usuario paga en la página de Payphone.
//   3. Payphone redirige a responseUrl con ?id=...&clientTransactionId=...
//   4. Confirm: el servidor confirma el pago (obligatorio antes de 5 minutos,
//      si no Payphone lo revierte) y recién ahí se acredita el saldo.
//
// Variables de entorno (archivo .env de servidor_helpi):
//   PAYPHONE_TOKEN=...        Token de la aplicación en Payphone Developer
//   PAYPHONE_STORE_ID=...     StoreID de la tienda
//   APP_URL=http://localhost:5000      a dónde vuelve el usuario al final
//   SERVER_URL=http://localhost:3000   dirección pública de este servidor
//
// Si faltan PAYPHONE_TOKEN o PAYPHONE_STORE_ID, las recargas quedan
// desactivadas y el resto del servidor funciona normal.

const { ErrorHelpi } = require('./dominio');

const URL_API =
  process.env.PAYPHONE_API_URL || 'https://pay.payphonetodoesposible.com';

function crearPasarelaPayphone() {
  const token = process.env.PAYPHONE_TOKEN;
  const storeId = process.env.PAYPHONE_STORE_ID;

  if (!token || !storeId) {
    console.warn(
      'Payphone no configurado: faltan PAYPHONE_TOKEN o PAYPHONE_STORE_ID. Las recargas están desactivadas.',
    );
    return null;
  }

  async function llamar(ruta, cuerpo) {
    let respuesta;

    try {
      respuesta = await fetch(`${URL_API}${ruta}`, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${token}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify(cuerpo),
      });
    } catch (error) {
      throw new ErrorHelpi(502, 'No se pudo conectar con Payphone. Intenta de nuevo.');
    }

    const datos = await respuesta.json().catch(() => ({}));

    if (!respuesta.ok) {
      console.error('Payphone respondió con error:', respuesta.status, datos);
      throw new ErrorHelpi(
        502,
        `Payphone: ${datos.message || `error ${respuesta.status}`}`,
      );
    }

    return datos;
  }

  return {
    async preparar({
      clientTransactionId,
      montoCentavos,
      responseUrl,
      cancellationUrl,
      referencia,
      correo,
    }) {
      const datos = await llamar('/api/button/Prepare', {
        // Montos en centavos. amount = amountWithoutTax (la recarga no lleva IVA aparte).
        amount: montoCentavos,
        amountWithoutTax: montoCentavos,
        currency: 'USD',
        storeId,
        clientTransactionId,
        reference: referencia,
        responseUrl,
        cancellationUrl,
        lang: 'es',
        timeZone: -5,
        ...(correo ? { email: correo } : {}),
      });

      return {
        paymentId: datos.paymentId ?? null,
        url: datos.payWithCard ?? datos.payWithPayPhone ?? null,
        urlApp: datos.payWithPayPhone ?? null,
      };
    },

    // Devuelve transactionStatus ('Approved' | 'Canceled'), statusCode (3 | 2),
    // amount, clientTransactionId, cardBrand, lastDigits, authorizationCode...
    confirmar(id, clientTxId) {
      // Payphone usa ids numéricos.
      return llamar('/api/button/V2/Confirm', { id: Number(id), clientTxId });
    },
  };
}

module.exports = { crearPasarelaPayphone };

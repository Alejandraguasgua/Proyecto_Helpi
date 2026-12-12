'use strict';

// Pasarela de PAGOS DE PRUEBA (no se cobra dinero real).
//
// Sirve para probar y presentar las recargas de saldo sin una cuenta de
// Payphone Business (que exige RUC). Funciona exactamente igual que Payphone:
//   1. preparar(): crea el cobro y devuelve el enlace del formulario de pago.
//   2. El usuario llena los datos de la tarjeta en una página de este servidor.
//   3. La página redirige a responseUrl con ?id=...&clientTransactionId=...
//   4. confirmar(): devuelve el resultado con el mismo formato que Payphone.
//
// Se activa en el .env de servidor_helpi con:
//   PAGOS_MODO=prueba
//
// Tarjetas de prueba:
//   4111 1111 1111 1111  (Visa)        → aprobada
//   5555 5555 5555 4444  (Mastercard)  → aprobada
//   4000 0000 0000 0002  (Visa)        → rechazada (fondos insuficientes)
// Cualquier otra tarjeta válida (que pase la verificación de Luhn) se aprueba.

const { randomInt } = require('node:crypto');

const VIGENCIA_PAGO_MS = 20 * 60 * 1000;
const TARJETA_RECHAZADA = '4000000000000002';

function escapar(valor) {
  return String(valor ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function dolares(centavos) {
  return `USD ${(centavos / 100).toFixed(2)}`;
}

/** Verificación de Luhn: la que usan los bancos para validar el número. */
function pasaLuhn(numero) {
  let suma = 0;
  let doble = false;
  for (let i = numero.length - 1; i >= 0; i--) {
    let digito = Number(numero[i]);
    if (doble) {
      digito *= 2;
      if (digito > 9) digito -= 9;
    }
    suma += digito;
    doble = !doble;
  }
  return suma % 10 === 0;
}

function marcaTarjeta(numero) {
  if (/^4/.test(numero)) return 'Visa';
  if (/^(5[1-5]|2[2-7])/.test(numero)) return 'Mastercard';
  if (/^3[47]/.test(numero)) return 'American Express';
  if (/^3(0|6|8)/.test(numero)) return 'Diners Club';
  return 'Tarjeta';
}

function validarTarjeta({ titular, numero, vencimiento, cvv }, ahora) {
  const limpio = String(numero ?? '').replace(/[\s-]/g, '');
  const nombre = String(titular ?? '').trim();

  if (nombre.length < 3) return { error: 'Escribe el nombre del titular.' };
  if (!/^[0-9]{13,19}$/.test(limpio) || !pasaLuhn(limpio)) {
    return { error: 'El número de tarjeta no es válido.' };
  }

  const fecha = /^(0[1-9]|1[0-2])\s*\/\s*([0-9]{2})$/.exec(String(vencimiento ?? '').trim());
  if (!fecha) return { error: 'La fecha de vencimiento debe tener el formato MM/AA.' };

  const finDeMes = new Date(2000 + Number(fecha[2]), Number(fecha[1]), 1);
  if (finDeMes <= ahora) return { error: 'La tarjeta está vencida.' };

  const marca = marcaTarjeta(limpio);
  const largoCvv = marca === 'American Express' ? 4 : 3;
  if (!new RegExp(`^[0-9]{${largoCvv}}$`).test(String(cvv ?? '').trim())) {
    return { error: `El código de seguridad debe tener ${largoCvv} dígitos.` };
  }

  return { numero: limpio, marca, titular: nombre };
}

function crearPasarelaPrueba({ reloj = () => new Date() } = {}) {
  console.warn(
    'PAGOS EN MODO DE PRUEBA: las recargas usan tarjetas de prueba y NO cobran dinero real.',
  );

  const pagos = new Map(); // clientTransactionId -> datos del cobro
  const transacciones = new Map(); // id de transacción -> resultado

  function limpiarVencidos() {
    const limite = reloj().getTime() - VIGENCIA_PAGO_MS;
    for (const [id, pago] of pagos) {
      if (pago.creado < limite) pagos.delete(id);
    }
  }

  function pagina({ pago, error = '', datos = {} }) {
    const accion = `/api/pago-prueba/${encodeURIComponent(pago.clientTransactionId)}`;

    return `<!doctype html>
<html lang="es"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Pago de prueba</title>
<style>
  *{box-sizing:border-box} body{margin:0;background:#eef2f6;font-family:Arial,Helvetica,sans-serif;color:#15324F}
  .caja{max-width:420px;margin:32px auto;background:#fff;border-radius:18px;box-shadow:0 10px 30px rgba(21,50,79,.12);overflow:hidden}
  .cabecera{background:#087F8C;color:#fff;padding:20px 24px}
  .cabecera h1{margin:0;font-size:20px} .cabecera p{margin:6px 0 0;opacity:.9;font-size:14px}
  .monto{font-size:30px;font-weight:bold;margin-top:10px}
  .aviso{background:#FFF7E6;color:#8a5a00;font-size:13px;padding:10px 24px;border-bottom:1px solid #f3e3c0}
  form{padding:20px 24px 24px} label{display:block;font-size:13px;font-weight:bold;margin:12px 0 6px}
  input{width:100%;padding:12px;border:1px solid #cbd5e1;border-radius:10px;font-size:16px}
  input:focus{outline:2px solid #087F8C;border-color:#087F8C}
  .fila{display:flex;gap:12px} .fila>div{flex:1}
  .error{background:#fdecea;color:#b42318;padding:10px 12px;border-radius:10px;font-size:14px;margin-bottom:4px}
  .pagar{width:100%;margin-top:20px;padding:14px;border:0;border-radius:12px;background:#087F8C;color:#fff;font-size:16px;font-weight:bold;cursor:pointer}
  .cancelar{display:block;width:100%;margin-top:10px;padding:12px;border:0;background:none;color:#64748b;font-size:14px;cursor:pointer}
  .ayuda{font-size:12px;color:#64748b;margin-top:16px;line-height:1.5}
</style></head>
<body><div class="caja">
  <div class="cabecera">
    <h1>Helpi · Recarga de saldo</h1>
    <p>${escapar(pago.referencia || 'Recarga de saldo')}</p>
    <div class="monto">${dolares(pago.montoCentavos)}</div>
  </div>
  <div class="aviso">Modo de prueba: no se cobra dinero real.</div>
  <form method="post" action="${accion}" autocomplete="off">
    ${error ? `<div class="error">${escapar(error)}</div>` : ''}
    <label for="titular">Nombre del titular</label>
    <input id="titular" name="titular" required value="${escapar(datos.titular)}" placeholder="Como aparece en la tarjeta">
    <label for="numero">Número de tarjeta</label>
    <input id="numero" name="numero" required inputmode="numeric" value="${escapar(datos.numero)}" placeholder="4111 1111 1111 1111">
    <div class="fila">
      <div><label for="vencimiento">Vence (MM/AA)</label>
        <input id="vencimiento" name="vencimiento" required value="${escapar(datos.vencimiento)}" placeholder="12/28"></div>
      <div><label for="cvv">CVV</label>
        <input id="cvv" name="cvv" required inputmode="numeric" maxlength="4" placeholder="123"></div>
    </div>
    <button class="pagar" type="submit" name="accion" value="pagar">Pagar ${dolares(pago.montoCentavos)}</button>
    <button class="cancelar" type="submit" name="accion" value="cancelar" formnovalidate>Cancelar y volver</button>
    <div class="ayuda">Tarjetas de prueba: 4111 1111 1111 1111 (aprobada),
      5555 5555 5555 4444 (aprobada), 4000 0000 0000 0002 (rechazada).
      Usa cualquier fecha futura y cualquier CVV.</div>
  </form>
</div></body></html>`;
  }

  function paginaMensaje(titulo, mensaje) {
    return `<!doctype html><html lang="es"><head><meta charset="utf-8"><title>${escapar(titulo)}</title></head>
<body style="font-family:Arial,sans-serif;background:#eef2f6;color:#15324F">
<div style="max-width:420px;margin:60px auto;background:#fff;border-radius:18px;padding:28px;text-align:center">
<h2>${escapar(titulo)}</h2><p>${escapar(mensaje)}</p></div></body></html>`;
  }

  return {
    nombre: 'Pago de prueba',
    modo: 'prueba',

    async preparar({ clientTransactionId, montoCentavos, responseUrl, cancellationUrl, referencia, servidorUrl }) {
      limpiarVencidos();
      pagos.set(clientTransactionId, {
        clientTransactionId,
        montoCentavos,
        responseUrl,
        cancellationUrl,
        referencia,
        creado: reloj().getTime(),
      });

      const base = String(servidorUrl || new URL(responseUrl).origin).replace(/\/+$/, '');
      return {
        paymentId: null,
        url: `${base}/api/pago-prueba/${encodeURIComponent(clientTransactionId)}`,
        urlApp: null,
      };
    },

    async confirmar(id, clientTxId) {
      const transaccion = transacciones.get(Number(id));

      if (!transaccion || transaccion.clientTransactionId !== clientTxId) {
        return { statusCode: 2, transactionStatus: 'Canceled', message: 'Transacción no encontrada.' };
      }
      return transaccion;
    },

    /** Rutas de la página de pago (no requieren iniciar sesión). */
    registrarRutas(aplicacion, express) {
      aplicacion.get('/api/pago-prueba/:id', (solicitud, respuesta) => {
        const pago = pagos.get(solicitud.params.id);
        if (!pago) {
          return respuesta
            .status(404)
            .send(paginaMensaje('Pago no disponible', 'Este pago ya venció o no existe. Vuelve a la app e inicia la recarga otra vez.'));
        }
        respuesta.send(pagina({ pago }));
      });

      aplicacion.post(
        '/api/pago-prueba/:id',
        express.urlencoded({ extended: false, limit: '10kb' }),
        (solicitud, respuesta) => {
          const pago = pagos.get(solicitud.params.id);
          if (!pago) {
            return respuesta
              .status(404)
              .send(paginaMensaje('Pago no disponible', 'Este pago ya venció o no existe. Vuelve a la app e inicia la recarga otra vez.'));
          }

          const datos = solicitud.body ?? {};

          if (datos.accion === 'cancelar') {
            pagos.delete(pago.clientTransactionId);
            return respuesta.redirect(pago.cancellationUrl);
          }

          const tarjeta = validarTarjeta(datos, reloj());
          if (tarjeta.error) {
            return respuesta.status(400).send(pagina({ pago, error: tarjeta.error, datos }));
          }

          const aprobada = tarjeta.numero !== TARJETA_RECHAZADA;
          const id = randomInt(100000000, 999999999);

          transacciones.set(id, {
            statusCode: aprobada ? 3 : 2,
            transactionStatus: aprobada ? 'Approved' : 'Canceled',
            message: aprobada ? null : 'Fondos insuficientes (tarjeta de prueba rechazada).',
            clientTransactionId: pago.clientTransactionId,
            amount: pago.montoCentavos,
            transactionId: id,
            authorizationCode: aprobada ? `PRB${randomInt(100000, 999999)}` : null,
            cardBrand: tarjeta.marca,
            lastDigits: tarjeta.numero.slice(-4),
            optionalParameter4: tarjeta.titular,
          });
          pagos.delete(pago.clientTransactionId);

          const destino = new URL(pago.responseUrl);
          destino.searchParams.set('id', String(id));
          destino.searchParams.set('clientTransactionId', pago.clientTransactionId);
          return respuesta.redirect(destino.toString());
        },
      );
    },
  };
}

module.exports = { crearPasarelaPrueba, pasaLuhn, validarTarjeta };

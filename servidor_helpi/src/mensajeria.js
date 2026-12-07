'use strict';

// Correos (SendGrid) y verificación de teléfono por SMS (Twilio Verify).
//
// Variables de entorno (archivo .env de servidor_helpi):
//   SENDGRID_API_KEY=SG....            clave de SendGrid
//   SENDGRID_FROM=helpi@tu-dominio.com remitente verificado en SendGrid
//   SOPORTE_CORREO=soporte@...         (opcional) recibe los mensajes de soporte
//   TWILIO_ACCOUNT_SID=AC...
//   TWILIO_AUTH_TOKEN=...
//   TWILIO_VERIFY_SERVICE_SID=VA...    servicio de Twilio Verify
//
// Sin esas claves todo funciona en MODO DE PRUEBA:
//   - los correos no se envían, se muestran en la terminal del servidor;
//   - el código SMS se muestra en la terminal del servidor en lugar de enviarse.

function crearCorreo() {
  const clave = process.env.SENDGRID_API_KEY;
  const remitente = process.env.SENDGRID_FROM;

  if (!clave || !remitente) {
    console.warn('SendGrid no configurado: los correos se mostrarán en la terminal (modo de prueba).');

    return {
      modoPrueba: true,
      async enviar({ para, asunto }) {
        console.log(`[Correo de prueba] Para: ${para} | Asunto: ${asunto}`);
        return true;
      },
    };
  }

  return {
    modoPrueba: false,
    async enviar({ para, asunto, html }) {
      const respuesta = await fetch('https://api.sendgrid.com/v3/mail/send', {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${clave}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          personalizations: [{ to: [{ email: para }] }],
          from: { email: remitente, name: 'Helpi' },
          subject: asunto,
          content: [{ type: 'text/html', value: html }],
        }),
      });

      if (!respuesta.ok) {
        const detalle = await respuesta.text().catch(() => '');
        throw new Error(`SendGrid respondió ${respuesta.status}: ${detalle.slice(0, 200)}`);
      }
      return true;
    },
  };
}

function crearSms() {
  const sid = process.env.TWILIO_ACCOUNT_SID;
  const token = process.env.TWILIO_AUTH_TOKEN;
  const servicio = process.env.TWILIO_VERIFY_SERVICE_SID;

  if (!sid || !token || !servicio) {
    console.warn('Twilio no configurado: los códigos SMS se mostrarán en la terminal (modo de prueba).');

    const codigos = new Map(); // telefono -> { codigo, expira }

    return {
      modoPrueba: true,
      async iniciar(telefono) {
        const codigo = String(Math.floor(100000 + Math.random() * 900000));
        codigos.set(telefono, { codigo, expira: Date.now() + 10 * 60 * 1000 });
        console.log(`[SMS de prueba] Código para ${telefono}: ${codigo}`);
        return true;
      },
      async comprobar(telefono, codigo) {
        const guardado = codigos.get(telefono);
        const valido =
          Boolean(guardado) && guardado.expira > Date.now() && guardado.codigo === codigo;
        if (valido) codigos.delete(telefono);
        return valido;
      },
    };
  }

  const autorizacion = `Basic ${Buffer.from(`${sid}:${token}`).toString('base64')}`;

  async function llamar(ruta, campos) {
    const respuesta = await fetch(
      `https://verify.twilio.com/v2/Services/${servicio}/${ruta}`,
      {
        method: 'POST',
        headers: {
          Authorization: autorizacion,
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: new URLSearchParams(campos).toString(),
      },
    );
    const datos = await respuesta.json().catch(() => ({}));
    return { ok: respuesta.ok, estado: respuesta.status, datos };
  }

  return {
    modoPrueba: false,
    async iniciar(telefono) {
      const { ok, datos } = await llamar('Verifications', { To: telefono, Channel: 'sms' });
      if (!ok) throw new Error(datos.message || 'Twilio no pudo enviar el SMS.');
      return true;
    },
    async comprobar(telefono, codigo) {
      const { ok, estado, datos } = await llamar('VerificationCheck', {
        To: telefono,
        Code: codigo,
      });
      // 404: el código ya venció o se usó.
      if (!ok && estado !== 404) {
        throw new Error(datos.message || 'Twilio no pudo comprobar el código.');
      }
      return ok && datos.status === 'approved';
    },
  };
}

module.exports = { crearCorreo, crearSms };

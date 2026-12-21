'use strict';

const express = require('express');
const { createHash } = require('node:crypto');

const {
  ServicioHelpi,
  ErrorHelpi,
  exigir,
  texto,
  categorias,
  tieneAceptacionVigente,
  estaSuspendido,
} = require('./dominio');

const integraciones = require('./integraciones');
const { crearPasarelaStripe } = require('./pagos_stripe');

/**
 * Stripe en modo de prueba es la única pasarela operativa de Helpi.
 * Requiere STRIPE_SECRET_KEY=sk_test_... y PAGOS_MODO=stripe (o vacío).
 */
function elegirPasarela() {
  const modo = String(process.env.PAGOS_MODO || 'stripe').trim().toLowerCase();
  if (modo !== 'stripe') {
    console.warn(
      `PAGOS_MODO="${modo}" no es compatible; solo se permite Stripe en modo de prueba. Las recargas quedan desactivadas.`,
    );
    return null;
  }
  return crearPasarelaStripe();
}
const { crearCorreo, crearSms } = require('./mensajeria');
const { crearRuteador } = require('./rutas');
const { ServicioGeoapify } = require('./geoapify');

function crearAplicacion({
  almacen,
  auth,
  db,
  pasarela = elegirPasarela(),
  correo = crearCorreo(),
  geoapify = new ServicioGeoapify(),
  sms = crearSms(),
  ruteador = crearRuteador(),
}) {
  const aplicacion = express();
  const servicio = new ServicioHelpi(almacen, undefined, { correo, sms });

  aplicacion.disable('x-powered-by');

  const origenes = (
    process.env.CORS_ORIGINS || 'http://localhost:5000'
  )
    .split(',')
    .map((origen) => origen.trim())
    .filter(Boolean);

  const permiteLocalhostDesarrollo =
    process.env.CORS_ALLOW_LOCALHOST === 'true' ||
    (process.env.CORS_ALLOW_LOCALHOST !== 'false' &&
      process.env.NODE_ENV !== 'production') ||
    origenes.includes('http://localhost:*') ||
    origenes.includes('http://127.0.0.1:*');

  const esOrigenLocal = (origen) =>
    /^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/i.test(origen);

  // Permite conexiones desde los orígenes configurados (y puertos locales en desarrollo).
  aplicacion.use((solicitud, respuesta, siguiente) => {
    const origen = solicitud.get('origin');
    const autorizado =
      !origen ||
      origenes.includes(origen) ||
      (permiteLocalhostDesarrollo && esOrigenLocal(origen));

    respuesta.vary('Origin');

    if (!autorizado) {
      return respuesta.status(403).json({
        mensaje: 'Origen no autorizado.',
      });
    }

    if (origen) {
      respuesta.set('Access-Control-Allow-Origin', origen);
    }

    respuesta.set(
      'Access-Control-Allow-Headers',
      'Authorization,Content-Type,Accept',
    );

    respuesta.set(
      'Access-Control-Allow-Methods',
      'GET,POST,PATCH,DELETE,OPTIONS',
    );

    respuesta.set('Access-Control-Max-Age', '600');

    if (solicitud.method === 'OPTIONS') {
      return respuesta.sendStatus(204);
    }

    siguiente();
  });

  // Página HTML intermedia mínima para regresar a la app instalada en Android
  // vía Deep Link (helpi://billetera/resultado) con respaldo manual "Volver a Helpi".
  const responderRetornoPlataforma = (respuesta, { plataforma, estado, recargaId }) => {
    const app = (process.env.APP_URL || 'http://localhost:5000').replace(/\/+$/, '');
    const estadoLimpio = encodeURIComponent(String(estado || 'error'));
    const recargaParam = recargaId
      ? `&recargaId=${encodeURIComponent(String(recargaId))}`
      : '';

    if (plataforma === 'android') {
      const deepLink = `helpi://billetera/resultado?estado=${estadoLimpio}${recargaParam}`;
      const titulo =
        estado === 'exitosa'
          ? 'Pago procesado'
          : estado === 'cancelada'
          ? 'Pago cancelado'
          : estado === 'en_proceso'
          ? 'Pago en proceso'
          : 'Regresando a Helpi';
      const descripcion =
        estado === 'exitosa'
          ? 'Tu recarga fue recibida. Vuelve a Helpi para ver tu saldo actualizado.'
          : estado === 'cancelada'
          ? 'El pago fue cancelado. No se realizó ningún cobro.'
          : 'Toca el botón para volver a tu billetera en Helpi.';

      respuesta.status(200).type('html').send(`<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>Helpi · ${titulo}</title>
  <style>
    body { margin: 0; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; background: #F5F7FA; color: #102847; display: flex; min-height: 100vh; align-items: center; justify-content: center; padding: 24px; }
    .card { background: #FFFFFF; border-radius: 18px; padding: 28px 24px; max-width: 380px; width: 100%; text-align: center; box-shadow: 0 8px 24px rgba(16, 40, 71, 0.08); }
    h1 { margin: 0 0 10px; font-size: 20px; color: #102847; }
    p { margin: 0 0 22px; font-size: 14px; line-height: 1.5; color: #596579; }
    a.btn { display: inline-block; background: #008577; color: #FFFFFF; text-decoration: none; font-weight: 700; padding: 13px 24px; border-radius: 12px; font-size: 15px; }
  </style>
</head>
<body>
  <div class="card">
    <h1>${titulo}</h1>
    <p>${descripcion}</p>
    <a class="btn" id="volver" href="${deepLink}">Volver a Helpi</a>
  </div>
  <script>
    setTimeout(function () { window.location.href = ${JSON.stringify(deepLink)}; }, 120);
  </script>
</body>
</html>`);
      return;
    }

    return respuesta.redirect(`${app}/?recarga=${estadoLimpio}${recargaParam}`);
  };

  // Webhook oficial de Stripe: debe recibir el cuerpo crudo ANTES de express.json()
  // para validar la firma criptográfica con STRIPE_WEBHOOK_SECRET.
  aplicacion.post(
    '/api/stripe/webhook',
    express.raw({ type: 'application/json', limit: '1mb' }),
    async (solicitud, respuesta) => {
      try {
        if (!pasarela) {
          return respuesta.status(503).json({
            correcto: false,
            mensaje: 'Stripe no está configurado en el servidor.',
          });
        }
        const firma = solicitud.get('stripe-signature');
        const evento = pasarela.construirEventoWebhook(solicitud.body, firma);
        const resultado = await servicio.procesarEventoWebhookStripe(
          evento,
          pasarela,
        );
        return respuesta.status(200).json({ recibido: true, ...resultado });
      } catch (error) {
        const estado = error instanceof ErrorHelpi ? error.estado : 400;
        return respuesta.status(estado).json({
          correcto: false,
          mensaje: error.message || 'No se pudo procesar el webhook de Stripe.',
          ...(error?.code ? { codigo: error.code } : {}),
        });
      }
    },
  );

  // Stripe redirige aquí después de completar Checkout (sin iniciar sesión).
  // Se verifica la sesión directamente con Stripe y se redirige según la plataforma.
  aplicacion.get('/api/stripe/respuesta', async (solicitud, respuesta) => {
    const recargaId = String(solicitud.query.clientTransactionId || '').trim();
    let plataforma = 'web';

    try {
      const resultado = await servicio.confirmarRecarga(
        solicitud.query.id,
        recargaId,
        pasarela,
        { origen: 'retorno' },
      );
      plataforma = resultado.plataforma ?? 'web';

      const estado =
        resultado.acreditada || resultado.motivo === 'ya_acreditada'
          ? 'exitosa'
          : resultado.estado === 'en_procesamiento' || resultado.estado === 'pendiente'
          ? 'en_proceso'
          : 'rechazada';

      return responderRetornoPlataforma(respuesta, {
        plataforma,
        estado,
        recargaId,
      });
    } catch (error) {
      console.error('Error confirmando el pago con Stripe:', error.message);
      if (recargaId) {
        const rec = await almacen.get(`recargas/${recargaId}`).catch(() => null);
        if (rec?.plataforma) plataforma = rec.plataforma;
      }
      return responderRetornoPlataforma(respuesta, {
        plataforma,
        estado: 'error',
        recargaId,
      });
    }
  });

  // Stripe redirige aquí cuando el usuario cancela en Checkout.
  aplicacion.get('/api/stripe/cancelado', async (solicitud, respuesta) => {
    const recargaId = String(solicitud.query.clientTransactionId || '').trim();
    try {
      const resultado = await servicio.marcarRecargaCancelada(recargaId, pasarela);
      const estado = resultado.estado === 'acreditada' ? 'exitosa' : 'cancelada';
      return responderRetornoPlataforma(respuesta, {
        plataforma: resultado.plataforma ?? 'web',
        estado,
        recargaId,
      });
    } catch (error) {
      console.error('Error registrando cancelación de Stripe:', error.message);
      return responderRetornoPlataforma(respuesta, {
        plataforma: 'web',
        estado: 'cancelada',
        recargaId,
      });
    }
  });

  aplicacion.use(express.json({ limit: '750kb' }));

  aplicacion.use((solicitud, respuesta, siguiente) => {
    solicitud.body ??= {};
    siguiente();
  });

  // Estas rutas no necesitan iniciar sesión.
  aplicacion.get('/api/estado', (solicitud, respuesta) => {
    respuesta.json({
      correcto: true,
      servicio: 'API de Helpi',
      baseDeDatos:
        'Firestore configurado; conectividad no comprobada',
    });
  });

  aplicacion.get(
    '/api/terminos/vigentes',
    (solicitud, respuesta) => {
      respuesta.json({
        datos: servicio.terminosVigentes(),
      });
    },
  );

  // Valida la sesión de Firebase antes de acceder a las rutas.
  aplicacion.use(
    '/api',
    async (solicitud, respuesta, siguiente) => {
      try {
        const token = solicitud
          .get('authorization')
          ?.match(/^Bearer (.+)$/)?.[1];

        exigir(
          token,
          'Inicia sesión para continuar.',
          401,
        );

        try {
          solicitud.usuario = await auth.verifyIdToken(
            token,
            true,
          );
        } catch (error) {
          // No imprime tokens ni credenciales.
          console.error(
            'Error al validar la sesión de Firebase:',
            {
              codigo: error.code,
              mensaje: error.message,
            },
          );

          throw new ErrorHelpi(
            401,
            'No se pudo validar la sesión.',
          );
        }

        let perfil = await almacen.get(
          `usuarios/${solicitud.usuario.uid}`,
        );

        // Si una suspensión temporal ya venció, se quita automáticamente.
        if (perfil?.suspendido === true && !estaSuspendido(perfil)) {
          try {
            await servicio.levantarSuspensionVencida(
              solicitud.usuario.uid,
            );
            perfil = {
              ...perfil,
              suspendido: false,
              suspendidoHasta: null,
              motivoSuspension: null,
            };
          } catch (error) {
            console.error(
              'No se pudo levantar la suspensión vencida:',
              error.message,
            );
          }
        }

        exigir(
          !estaSuspendido(perfil),
          perfil?.suspendidoHasta
            ? `La cuenta está suspendida hasta el ${new Date(
                perfil.suspendidoHasta,
              ).toLocaleString('es-EC', { timeZone: 'America/Guayaquil' })}.`
            : 'La cuenta está suspendida.',
          403,
        );

        const rutasExentasTerminos = new Set([
          '/terminos/vigentes',
          '/terminos/aceptar',
          '/perfil',
        ]);

        const rutaRelativa =
          solicitud.path.replace(/^\/api(?=\/|$)/, '') || '/';

        if (
          !rutasExentasTerminos.has(rutaRelativa) &&
          solicitud.usuario.admin !== true
        ) {
          exigir(
            tieneAceptacionVigente(
              perfil,
              solicitud.usuario.uid,
            ),
            'Debes aceptar los Términos y condiciones vigentes para continuar.',
            403,
          );
        }

        siguiente();
      } catch (error) {
        siguiente(error);
      }
    },
  );

  // Límite de desarrollo por usuario y proceso.
  const contadores = new Map();

  aplicacion.use('/api', (solicitud, respuesta, siguiente) => {
    const ahora = Date.now();
    const uid = solicitud.usuario.uid;

    if (contadores.size > 10000) {
      for (const [clave, contador] of contadores) {
        if (contador.fin < ahora) {
          contadores.delete(clave);
        }
      }
    }

    let contador = contadores.get(uid);

    if (!contador || contador.fin < ahora) {
      contador = {
        cantidad: 0,
        fin: ahora + 60000,
      };
    }

    contador.cantidad += 1;
    contadores.set(uid, contador);

    if (contador.cantidad > 120) {
      return respuesta.status(429).json({
        mensaje: 'Demasiadas solicitudes. Espera un minuto.',
      });
    }

    siguiente();
  });

  function registrarRuta(metodo, ruta, operacion, codigo = 200) {
    aplicacion[metodo](
      `/api${ruta}`,
      async (solicitud, respuesta, siguiente) => {
        try {
          const resultado = await operacion(solicitud);
          respuesta.status(codigo).json(resultado);
        } catch (error) {
          siguiente(error);
        }
      },
    );
  }

  function verificarAdministrador(solicitud) {
    exigir(
      solicitud.usuario.admin === true,
      'Acceso exclusivo de administrador.',
      403,
    );

    return {
      uid: solicitud.usuario.uid,
      correo: solicitud.usuario.email ?? null,
    };
  }

  async function nombresDeUsuarios(uids) {
    const unicos = [...new Set(uids.filter(Boolean))];
    const perfiles = await Promise.all(
      unicos.map((uid) => almacen.get(`usuarios/${uid}`)),
    );

    return new Map(
      unicos.map((uid, i) => [uid, perfiles[i]?.nombre ?? null]),
    );
  }

  function identificador(solicitud) {
    const valor = texto(
      solicitud.params.id,
      'Identificador',
      1,
      150,
    );

    exigir(
      /^[A-Za-z0-9_-]+$/.test(valor),
      'El identificador no es válido.',
    );

    return valor;
  }

  registrarRuta('get', '/categorias', async () => ({
    // Las edita el administrador desde el panel (Configuración).
    datos: (await servicio.configuracion()).categorias,
  }));

  registrarRuta('get', '/terminos/vigentes', async () => ({
    datos: servicio.terminosVigentes(),
  }));

  registrarRuta('post', '/terminos/aceptar', async (solicitud) =>
    servicio.aceptarTerminos(solicitud.usuario.uid, solicitud.body, {
      correo: solicitud.usuario.email ?? null,
    }),
  );

  registrarRuta('get', '/perfil', async (solicitud) => ({
    datos: await servicio.perfil(solicitud.usuario.uid, {
      exigirTerminos: false,
    }),
  }));

  registrarRuta('patch', '/perfil', async (solicitud) => ({
    datos: await servicio.actualizarPerfil(
      solicitud.usuario.uid,
      solicitud.body,
      // Los administradores pueden usar el rol de prestador sin verificarse.
      { esAdmin: solicitud.usuario.admin === true },
    ),
  }));

  registrarRuta('delete', '/perfil', async (solicitud) =>
    servicio.eliminarCuenta(solicitud.usuario.uid, {
      eliminarUsuarioAuth: async (uid) => {
        if (auth && typeof auth.deleteUser === 'function') {
          await auth.deleteUser(uid);
        }
      },
    }),
  );

  registrarRuta('get', '/perfiles/:id', async (solicitud) => ({
    datos: await servicio.obtenerPerfilPublico(
      solicitud.usuario.uid,
      identificador(solicitud),
      { rol: solicitud.query.rol },
    ),
  }));

  registrarRuta(
    'get',
    '/perfiles/:id/calificaciones',
    async (solicitud) =>
      servicio.listarCalificacionesPerfil(
        solicitud.usuario.uid,
        identificador(solicitud),
        solicitud.query,
      ),
  );

  // Estas rutas requieren configurar Cloudinary para usarlas.
  registrarRuta('post', '/perfil/foto', async (solicitud) => {
    const uid = solicitud.usuario.uid;

    await servicio.perfil(uid);

    const foto = await integraciones.subirFoto(
      uid,
      solicitud.body,
    );

    try {
      await db.doc(`usuarios/${uid}`).update(foto);
    } catch (error) {
      await integraciones
        .eliminarFoto(foto.fotoPublicId)
        .catch(() => {});

      throw error;
    }

    return { datos: foto };
  });

  registrarRuta('delete', '/perfil/foto', async (solicitud) => {
    const uid = solicitud.usuario.uid;
    const perfil = await servicio.perfil(uid);

    await integraciones.eliminarFoto(perfil.fotoPublicId);

    await db.doc(`usuarios/${uid}`).update({
      fotoUrl: '',
      fotoPublicId: '',
    });

    return { correcto: true };
  });

  registrarRuta('post', '/solicitudes', (solicitud) =>
    servicio.crear(
      solicitud.usuario.uid,
      solicitud.body,
    ),
  );

  registrarRuta('get', '/solicitudes', (solicitud) =>
    servicio.listar(
      solicitud.usuario.uid,
      solicitud.query,
    ),
  );

  registrarRuta('get', '/solicitudes/:id', (solicitud) =>
    servicio.obtener(
      solicitud.usuario.uid,
      identificador(solicitud),
    ),
  );

  registrarRuta('patch', '/solicitudes/:id', (solicitud) =>
    servicio.editar(
      solicitud.usuario.uid,
      identificador(solicitud),
      solicitud.body,
    ),
  );

  registrarRuta(
    'post',
    '/solicitudes/:id/duplicar',
    (solicitud) =>
      servicio.duplicar(
        solicitud.usuario.uid,
        identificador(solicitud),
        solicitud.body,
      ),
  );

  for (const accion of [
    'aceptar',
    'iniciar',
    'finalizar',
    'confirmar',
    'cancelar',
  ]) {
    registrarRuta(
      'post',
      `/solicitudes/:id/${accion}`,
      (solicitud) =>
        servicio.cambiarEstado(
          solicitud.usuario.uid,
          identificador(solicitud),
          accion,
          solicitud.body.motivo,
          {
            esAdmin: solicitud.usuario.admin === true,
            comisionPorcentajeEsperado:
              solicitud.body?.comisionPorcentajeEsperado,
          },
        ),
    );
  }

  registrarRuta(
    'post',
    '/solicitudes/:id/ocultar',
    async (solicitud) => {
      const uid = solicitud.usuario.uid;
      const idSolicitud = identificador(solicitud);

      await servicio.obtener(uid, idSolicitud);

      await almacen.set(
        `ocultas/${uid}_${idSolicitud}`,
        {
          uid,
          solicitudId: idSolicitud,
        },
      );

      return { correcto: true };
    },
  );

  registrarRuta(
    'post',
    '/solicitudes/:id/calificaciones',
    (solicitud) =>
      servicio.calificar(
        solicitud.usuario.uid,
        identificador(solicitud),
        solicitud.body,
      ),
  );

  registrarRuta('get', '/lugares', (solicitud) =>
    integraciones.autocompletar(solicitud.query.texto),
  );

  registrarRuta('get', '/lugares/:id', (solicitud) =>
    integraciones.detalleLugar(identificador(solicitud)),
  );

  registrarRuta('post', '/rutas', (solicitud) =>
    integraciones.ruta(solicitud.body),
  );

  registrarRuta('get', '/notificaciones', (solicitud) =>
    servicio.listarNotificaciones(
      solicitud.usuario.uid,
      solicitud.query.cursor,
    ),
  );

  // --- Billetera: saldo, recargas con Stripe (modo prueba) y movimientos ---

  const enriquecerBilletera = (datos) => ({
    ...datos,
    modoPago: pasarela ? 'stripe' : null,
    recargasDisponibles: Boolean(pasarela),
    esModoPrueba: Boolean(pasarela),
    webhookStripeConfigurado: Boolean(pasarela?.webhookConfigurado),
  });

  registrarRuta('get', '/billetera', async (solicitud) =>
    enriquecerBilletera(await servicio.obtenerBilletera(solicitud.usuario.uid)),
  );

  registrarRuta('post', '/billetera/recargas', (solicitud) =>
    servicio.crearRecarga(
      solicitud.usuario.uid,
      solicitud.body.montoCentavos,
      pasarela,
      {
        appUrl: process.env.APP_URL || 'http://localhost:5000',
        // Dirección pública del servidor a donde Stripe redirige al finalizar el pago.
        servidorUrl:
          process.env.SERVER_URL ||
          `${solicitud.get('x-forwarded-proto') || solicitud.protocol}://${solicitud.get('host')}`,
        correo: solicitud.usuario.email ?? null,
        plataforma: solicitud.body.plataforma || 'web',
      },
    ),
  );

  // Consulta en Stripe las sesiones pendientes del usuario y devuelve el saldo al día.
  registrarRuta('post', '/billetera/recargas/sincronizar', async (solicitud) =>
    enriquecerBilletera(
      await servicio.sincronizarRecargas(solicitud.usuario.uid, pasarela),
    ),
  );

  // --- Solicitud para ser proveedor (verificación con cédula) ---

  registrarRuta('get', '/proveedor/solicitud', (solicitud) =>
    servicio.miSolicitudProveedor(solicitud.usuario.uid),
  );

  // Sube una foto: cedula_frente, cedula_reverso o selfie.
  registrarRuta('post', '/proveedor/documentos/:tipo', (solicitud) =>
    servicio.subirDocumentoProveedor(
      solicitud.usuario.uid,
      solicitud.params.tipo,
      solicitud.body,
    ),
  );

  registrarRuta('post', '/proveedor/solicitud', (solicitud) =>
    servicio.enviarSolicitudProveedor(solicitud.usuario.uid, solicitud.body),
  );

  // --- Búsqueda y geocodificación de ubicaciones (Geoapify) ---

  registrarRuta('get', '/ubicaciones/autocompletar', (solicitud) =>
    geoapify.autocompletar(solicitud.usuario.uid, solicitud.query),
  );

  registrarRuta('get', '/ubicaciones/buscar', (solicitud) =>
    geoapify.buscar(solicitud.usuario.uid, solicitud.query),
  );

  registrarRuta('get', '/ubicaciones/inversa', (solicitud) =>
    geoapify.inversa(solicitud.usuario.uid, solicitud.query),
  );

  // --- Ruta por calles (se dibuja dentro de la app) ---

  registrarRuta('get', '/ruta', async (solicitud) => {
    const numero = (nombre, minimo, maximo) => {
      const valor = Number(solicitud.query[nombre]);
      if (!Number.isFinite(valor) || valor < minimo || valor > maximo) {
        throw new ErrorHelpi(400, `El parámetro ${nombre} no es válido.`);
      }
      return valor;
    };

    const origen = {
      latitud: numero('origenLat', -90, 90),
      longitud: numero('origenLng', -180, 180),
    };
    const destino = {
      latitud: numero('destinoLat', -90, 90),
      longitud: numero('destinoLng', -180, 180),
    };

    return { datos: await ruteador.calcular(origen, destino) };
  });

  // --- Verificación del teléfono por SMS ---

  registrarRuta('post', '/telefono/enviar-codigo', (solicitud) =>
    servicio.enviarCodigoTelefono(solicitud.usuario.uid),
  );

  registrarRuta('post', '/telefono/verificar', (solicitud) =>
    servicio.verificarCodigoTelefono(solicitud.usuario.uid, solicitud.body),
  );

  // --- Ayuda y soporte ---

  registrarRuta('get', '/soporte', (solicitud) =>
    servicio.misTicketsSoporte(solicitud.usuario.uid),
  );

  registrarRuta('post', '/soporte', (solicitud) =>
    servicio.crearTicketSoporte(solicitud.usuario.uid, solicitud.body),
  );

  registrarRuta('get', '/admin/soporte', async (solicitud) => {
    verificarAdministrador(solicitud);
    return servicio.listarTicketsSoporteAdmin(solicitud.query.estado || 'abierto');
  });

  registrarRuta('patch', '/admin/soporte/:id', async (solicitud) => {
    const admin = verificarAdministrador(solicitud);
    return servicio.responderTicketSoporteAdmin(
      admin,
      identificador(solicitud),
      solicitud.body,
    );
  });

  // Número que se muestra en la campanita de notificaciones.
  registrarRuta('get', '/notificaciones/sin-leer', (solicitud) =>
    servicio.contarNotificacionesSinLeer(solicitud.usuario.uid),
  );

  // Alertas del administrador sin leer (ventana flotante al abrir la app).
  registrarRuta('get', '/notificaciones/avisos-pendientes', (solicitud) =>
    servicio.avisosAdminPendientes(solicitud.usuario.uid),
  );

  // Preferencias privadas de avisos de solicitudes cercanas (solo del UID autenticado).
  registrarRuta('get', '/notificaciones/preferencias', (solicitud) =>
    servicio.obtenerPreferenciasNotificaciones(solicitud.usuario.uid),
  );

  registrarRuta('patch', '/notificaciones/preferencias', (solicitud) =>
    servicio.actualizarPreferenciasNotificaciones(
      solicitud.usuario.uid,
      solicitud.body,
    ),
  );

  registrarRuta(
    'patch',
    '/notificaciones/:id',
    (solicitud) =>
      servicio.marcarNotificacionLeida(
        solicitud.usuario.uid,
        identificador(solicitud),
      ),
  );

  registrarRuta('post', '/dispositivos', async (solicitud) => {
    const token = texto(
      solicitud.body.token,
      'Token',
      20,
      4096,
    );

    const plataformasValidas = new Set(['android', 'web', 'ios', 'desconocida']);
    const plataformaRaw = String(solicitud.body.plataforma || 'desconocida')
      .trim()
      .toLowerCase();
    const plataforma = plataformasValidas.has(plataformaRaw)
      ? plataformaRaw
      : 'desconocida';

    const clave = createHash('sha256')
      .update(token)
      .digest('hex');

    // Si el token rotó, retira el token anterior solo si pertenecía al mismo usuario.
    const tokenAnterior = solicitud.body.tokenAnterior;
    if (
      typeof tokenAnterior === 'string' &&
      tokenAnterior.trim().length >= 20 &&
      tokenAnterior.trim() !== token
    ) {
      const claveAnterior = createHash('sha256')
        .update(tokenAnterior.trim())
        .digest('hex');
      const docAnterior = await almacen.get(`dispositivos/${claveAnterior}`);
      if (docAnterior && docAnterior.uid === solicitud.usuario.uid) {
        if (typeof almacen.delete === 'function') {
          await almacen.delete(`dispositivos/${claveAnterior}`);
        } else if (db) {
          await db.doc(`dispositivos/${claveAnterior}`).delete();
        }
      }
    }

    const ahoraIso = new Date().toISOString();
    await almacen.set(`dispositivos/${clave}`, {
      id: clave,
      uid: solicitud.usuario.uid,
      token,
      plataforma,
      actualizadoEn: ahoraIso,
    });

    return { correcto: true, plataforma, actualizadoEn: ahoraIso };
  });

  registrarRuta('delete', '/dispositivos', async (solicitud) => {
    const tokenCrudo = solicitud.body?.token ?? solicitud.query?.token;
    const token = texto(tokenCrudo, 'Token', 20, 4096);

    const clave = createHash('sha256')
      .update(token)
      .digest('hex');

    const existente = await almacen.get(`dispositivos/${clave}`);
    if (existente && existente.uid === solicitud.usuario.uid) {
      if (typeof almacen.delete === 'function') {
        await almacen.delete(`dispositivos/${clave}`);
      } else if (db) {
        await db.doc(`dispositivos/${clave}`).delete();
      }
    }

    return { correcto: true };
  });

  registrarRuta('post', '/bloqueos/:id', async (solicitud) => {
    const uid = solicitud.usuario.uid;
    const destino = identificador(solicitud);

    exigir(
      destino !== uid,
      'No puedes bloquearte a ti mismo.',
    );

    await almacen.set(`bloqueos/${uid}_${destino}`, {
      uid,
      destino,
    });

    return { correcto: true };
  });

  registrarRuta('delete', '/bloqueos/:id', async (solicitud) => {
    const uid = solicitud.usuario.uid;
    const destino = identificador(solicitud);

    if (typeof almacen.delete === 'function') {
      await almacen.delete(`bloqueos/${uid}_${destino}`);
    } else {
      await db.doc(`bloqueos/${uid}_${destino}`).delete();
    }

    return { correcto: true };
  });

  registrarRuta('post', '/reportes', async (solicitud) => {
    const uid = solicitud.usuario.uid;

    const destino = texto(
      solicitud.body.destinoUid,
      'Usuario',
      1,
      150,
    );

    const motivo = texto(
      solicitud.body.motivo,
      'Motivo',
      10,
      500,
    );

    exigir(
      destino !== uid,
      'No puedes reportarte a ti mismo.',
    );

    const servicios = await db
      .collection('solicitudes')
      .where('solicitanteUid', 'in', [uid, destino])
      .limit(100)
      .get();

    const existeRelacion = servicios.docs.some((documento) => {
      const servicioActual = documento.data();

      const participantes = [
        servicioActual.solicitanteUid,
        servicioActual.prestadorUid,
      ];

      return (
        participantes.includes(uid) &&
        participantes.includes(destino)
      );
    });

    exigir(
      existeRelacion,
      'Solo puedes reportar a una contraparte de tus servicios.',
      403,
    );

    await almacen.atomic(async (transaccion) => {
      const clave = `reportes/${uid}_${destino}`;

      const anterior = await transaccion.get(clave);

      const perfil = await transaccion.get(
        `usuarios/${destino}`,
      );

      exigir(perfil, 'El usuario no existe.', 404);

      exigir(
        !anterior,
        'Ya reportaste a este usuario.',
        409,
      );

      const cantidad = (perfil.reportesActivos ?? 0) + 1;
      const suspenderAhora = cantidad >= 3 && !estaSuspendido(perfil);

      transaccion.set(clave, {
        autorUid: uid,
        destinoUid: destino,
        motivo,
        estado: 'abierto',
        creada: new Date().toISOString(),
      });

      transaccion.set(`usuarios/${destino}`, {
        ...perfil,
        reportesActivos: cantidad,
        ...(suspenderAhora
          ? {
              suspendido: true,
              suspendidoHasta: null,
              motivoSuspension:
                'Suspensión automática por acumular 3 reportes.',
              suspendidoEn: new Date().toISOString(),
            }
          : {}),
      });
    });

    return { correcto: true };
  });

  registrarRuta('get', '/admin/reportes', async (solicitud) => {
    verificarAdministrador(solicitud);

    const estado = ['abierto', 'resuelto', 'descartado'].includes(
      solicitud.query.estado,
    )
      ? solicitud.query.estado
      : 'abierto';

    const pagina = await almacen.list(
      'reportes',
      'estado',
      estado,
      solicitud.query.cursor,
    );

    const nombres = await nombresDeUsuarios(
      pagina.datos.flatMap((r) => [r.autorUid, r.destinoUid]),
    );

    return {
      ...pagina,
      datos: pagina.datos.map((r) => ({
        ...r,
        autorNombre: nombres.get(r.autorUid) ?? null,
        destinoNombre: nombres.get(r.destinoUid) ?? null,
      })),
    };
  });

  registrarRuta(
    'patch',
    '/admin/reportes/:id',
    async (solicitud) => {
      const admin = verificarAdministrador(solicitud);

      return servicio.atenderReporteAdmin(
        admin,
        identificador(solicitud),
        solicitud.body,
      );
    },
  );

  // --- Reclamos de servicios ---

  registrarRuta(
    'post',
    '/solicitudes/:id/reclamos',
    (solicitud) =>
      servicio.crearReclamo(
        solicitud.usuario.uid,
        identificador(solicitud),
        solicitud.body,
      ),
    201,
  );

  // --- Chat entre solicitante y prestador ---

  registrarRuta('get', '/chats', (solicitud) =>
    servicio.misChats(solicitud.usuario.uid),
  );

  registrarRuta('get', '/solicitudes/:id/chat', (solicitud) =>
    servicio.obtenerChat(
      solicitud.usuario.uid,
      identificador(solicitud),
      solicitud.query,
    ),
  );

  registrarRuta(
    'post',
    '/solicitudes/:id/chat',
    (solicitud) =>
      servicio.enviarMensajeChat(
        solicitud.usuario.uid,
        identificador(solicitud),
        solicitud.body,
      ),
    201,
  );

  registrarRuta('post', '/solicitudes/:id/chat/leido', (solicitud) =>
    servicio.marcarChatLeido(
      solicitud.usuario.uid,
      identificador(solicitud),
    ),
  );

  registrarRuta('get', '/solicitudes/:id/reclamos', (solicitud) =>
    servicio.listarMisReclamosDeServicio(
      solicitud.usuario.uid,
      identificador(solicitud),
    ),
  );

  registrarRuta('get', '/reclamos/:id', (solicitud) =>
    servicio.obtenerReclamo(
      solicitud.usuario.uid,
      identificador(solicitud),
      { esAdmin: solicitud.usuario.admin === true },
    ),
  );

  registrarRuta('get', '/admin/reclamos', async (solicitud) => {
    verificarAdministrador(solicitud);

    return servicio.listarReclamosAdmin({
      estado: solicitud.query.estado,
      cursor: solicitud.query.cursor,
      limite: solicitud.query.limite,
    });
  });

  registrarRuta(
    'patch',
    '/admin/reclamos/:id',
    async (solicitud) => {
      const admin = verificarAdministrador(solicitud);

      return servicio.atenderReclamoAdmin(
        admin,
        identificador(solicitud),
        solicitud.body,
      );
    },
  );

  registrarRuta(
    'patch',
    '/admin/usuarios/:id',
    async (solicitud) => {
      const admin = verificarAdministrador(solicitud);

      exigir(
        typeof solicitud.body.suspendido === 'boolean',
        'Indica si la cuenta estará suspendida.',
      );

      const uid = identificador(solicitud);

      // { suspendido: true, dias: 7, motivo: '...' } -> temporal
      // { suspendido: true } -> indefinida
      // { suspendido: false } -> reactivar
      return solicitud.body.suspendido
        ? servicio.suspenderUsuarioAdmin(admin, uid, solicitud.body)
        : servicio.reactivarUsuarioAdmin(admin, uid);
    },
  );

  // Elimina al usuario y TODO lo relacionado (también su cuenta de acceso).
  registrarRuta(
    'delete',
    '/admin/usuarios/:id',
    async (solicitud) => {
      const admin = verificarAdministrador(solicitud);

      return servicio.eliminarUsuarioAdmin(
        admin,
        identificador(solicitud),
        solicitud.body || {},
        {
          eliminarUsuarioAuth: async (uid) => {
            try {
              await auth.deleteUser(uid);
              return true;
            } catch (error) {
              if (error?.code === 'auth/user-not-found') return false;
              throw error;
            }
          },
        },
      );
    },
  );

  registrarRuta(
    'get',
    '/admin/usuarios/:id/billetera',
    async (solicitud) => {
      verificarAdministrador(solicitud);
      return servicio.obtenerBilletera(identificador(solicitud));
    },
  );

  registrarRuta(
    'post',
    '/admin/usuarios/:id/saldo',
    async (solicitud) => {
      const admin = verificarAdministrador(solicitud);
      return servicio.ajustarSaldoAdmin(
        admin,
        identificador(solicitud),
        solicitud.body,
      );
    },
  );

  registrarRuta(
    'post',
    '/admin/usuarios/:id/aviso',
    async (solicitud) => {
      const admin = verificarAdministrador(solicitud);

      return servicio.enviarAvisoAdmin(
        admin,
        identificador(solicitud),
        solicitud.body,
      );
    },
  );

  registrarRuta(
    'patch',
    '/admin/usuarios/:id/administrador',
    async (solicitud) => {
      const admin = verificarAdministrador(solicitud);
      const uid = identificador(solicitud);
      const darPermiso = solicitud.body.admin;

      exigir(
        typeof darPermiso === 'boolean',
        'Indica si tendrá permiso de administrador.',
      );

      exigir(
        darPermiso || uid !== admin.uid,
        'No puedes quitarte tu propio permiso de administrador.',
        409,
      );

      let usuarioAuth;
      try {
        usuarioAuth = await auth.getUser(uid);
      } catch (error) {
        throw new ErrorHelpi(404, 'El usuario no existe.');
      }

      const claims = { ...(usuarioAuth.customClaims || {}) };

      if (darPermiso) {
        claims.admin = true;
      } else {
        delete claims.admin;
      }

      await auth.setCustomUserClaims(uid, claims);

      // Marca visible en el perfil (el permiso real es la claim del token).
      const perfil = await almacen.get(`usuarios/${uid}`);
      if (perfil) {
        await db.doc(`usuarios/${uid}`).update({ esAdmin: darPermiso });
      }

      await servicio.registrarAccionAdmin(
        admin,
        darPermiso ? 'admin_otorgado' : 'admin_retirado',
        'usuario',
        uid,
        { nombre: perfil?.nombre ?? null },
      );

      return { correcto: true, admin: darPermiso };
    },
  );

  registrarRuta(
    'get',
    '/admin/proveedores/solicitudes',
    async (solicitud) => {
      verificarAdministrador(solicitud);

      return servicio.listarSolicitudesProveedorAdmin(
        solicitud.query.estado || 'pendiente',
      );
    },
  );

  registrarRuta(
    'get',
    '/admin/proveedores/solicitudes/:id',
    async (solicitud) => {
      verificarAdministrador(solicitud);

      return servicio.obtenerSolicitudProveedorAdmin(identificador(solicitud));
    },
  );

  registrarRuta(
    'patch',
    '/admin/proveedores/solicitudes/:id',
    async (solicitud) => {
      const admin = verificarAdministrador(solicitud);

      return servicio.revisarSolicitudProveedorAdmin(
        admin,
        identificador(solicitud),
        solicitud.body,
      );
    },
  );

  registrarRuta(
    'post',
    '/admin/usuarios/:id/revocar-proveedor',
    async (solicitud) => {
      const admin = verificarAdministrador(solicitud);

      return servicio.revocarProveedorAdmin(
        admin,
        identificador(solicitud),
        solicitud.body,
      );
    },
  );

  registrarRuta(
    'get',
    '/admin/configuracion',
    async (solicitud) => {
      verificarAdministrador(solicitud);
      return servicio.configuracion();
    },
  );

  registrarRuta(
    'patch',
    '/admin/configuracion',
    async (solicitud) => {
      const admin = verificarAdministrador(solicitud);
      return servicio.actualizarConfiguracionAdmin(admin, solicitud.body);
    },
  );

  // Estadísticas de dinero y servicios para el Resumen del panel.
  registrarRuta(
    'get',
    '/admin/estadisticas',
    async (solicitud) => {
      verificarAdministrador(solicitud);

      const [movimientos, billeteras, solicitudes] = await Promise.all([
        db.collection('movimientos_billetera').get(),
        db.collection('billeteras').get(),
        db.collection('solicitudes').get(),
      ]);

      // Últimos 6 meses (incluido el actual), en hora de Ecuador.
      const meses = [];
      const hoy = new Date();
      for (let i = 5; i >= 0; i -= 1) {
        const fecha = new Date(Date.UTC(hoy.getUTCFullYear(), hoy.getUTCMonth() - i, 1));
        meses.push(fecha.toISOString().slice(0, 7));
      }
      const porMes = Object.fromEntries(
        meses.map((mes) => [
          mes,
          { comisionesCentavos: 0, recargasCentavos: 0, serviciosCompletados: 0 },
        ]),
      );
      const mesDe = (valor) => {
        if (!valor) return null;
        const fecha = typeof valor.toDate === 'function' ? valor.toDate() : new Date(valor);
        if (Number.isNaN(fecha.getTime())) return null;
        // UTC-5
        return new Date(fecha.getTime() - 5 * 60 * 60 * 1000).toISOString().slice(0, 7);
      };

      const totales = {
        comisionesCobradasCentavos: 0,
        recargasCentavos: 0,
        cantidadRecargas: 0,
        ajustesAdminCentavos: 0,
        saldoDisponibleCentavos: 0,
        saldoRetenidoCentavos: 0,
        billeteras: billeteras.size,
        valorServiciosCompletadosCentavos: 0,
      };

      for (const doc of movimientos.docs) {
        const m = doc.data();
        const monto = Number(m.montoCentavos) || 0;
        const mes = mesDe(m.creada);

        if (m.tipo === 'comision_cobrada') {
          totales.comisionesCobradasCentavos += monto;
          if (porMes[mes]) porMes[mes].comisionesCentavos += monto;
        } else if (m.tipo === 'recarga') {
          totales.recargasCentavos += monto;
          totales.cantidadRecargas += 1;
          if (porMes[mes]) porMes[mes].recargasCentavos += monto;
        } else if (m.tipo === 'ajuste_admin') {
          totales.ajustesAdminCentavos += monto;
        }
      }

      for (const doc of billeteras.docs) {
        const b = doc.data();
        totales.saldoDisponibleCentavos += Number(b.disponibleCentavos) || 0;
        totales.saldoRetenidoCentavos += Number(b.retenidoCentavos) || 0;
      }

      const porEstado = {};
      const porCategoria = {};
      for (const doc of solicitudes.docs) {
        const s = doc.data();
        const estado = s.estado || 'Publicada';
        porEstado[estado] = (porEstado[estado] || 0) + 1;
        if (s.categoria) {
          porCategoria[s.categoria] = (porCategoria[s.categoria] || 0) + 1;
        }
        if (estado === 'Completada') {
          totales.valorServiciosCompletadosCentavos += Number(s.montoCentavos) || 0;
          const mes = mesDe(s.actualizada || s.creada);
          if (porMes[mes]) porMes[mes].serviciosCompletados += 1;
        }
      }

      return {
        totales,
        porEstado,
        porCategoria,
        porMes: meses.map((mes) => ({ mes, ...porMes[mes] })),
        comisionPorcentaje: (await servicio.configuracion()).comisionPorcentaje,
      };
    },
  );

  registrarRuta(
    'get',
    '/admin/historial',
    async (solicitud) => {
      verificarAdministrador(solicitud);

      const instantanea = await db
        .collection('acciones_admin')
        .orderBy('creada', 'desc')
        .limit(100)
        .get();

      return {
        datos: instantanea.docs.map((documento) => ({
          ...documento.data(),
          id: documento.id,
        })),
      };
    },
  );

  registrarRuta(
    'get',
    '/admin/estadisticas',
    async (solicitud) => {
      verificarAdministrador(solicitud);

      const [usuarios, solicitudes] = await Promise.all([
        db.collection('usuarios').count().get(),
        db.collection('solicitudes').count().get(),
      ]);

      return {
        usuarios: usuarios.data().count,
        solicitudes: solicitudes.data().count,
      };
    },
  );

  registrarRuta(
    'delete',
    '/admin/solicitudes/:id',
    async (solicitud) => {
      const admin = verificarAdministrador(solicitud);

      // Queda Cancelada y se devuelve la comisión retenida al prestador.
      return servicio.retirarSolicitudAdmin(admin, identificador(solicitud));
    },
  );

  // Elimina la solicitud de la base de datos (no la deja como Cancelada).
  registrarRuta(
    'delete',
    '/admin/solicitudes/:id/definitivo',
    async (solicitud) => {
      const admin = verificarAdministrador(solicitud);

      return servicio.eliminarSolicitudAdmin(
        admin,
        identificador(solicitud),
        solicitud.body,
      );
    },
  );

  // Reservadas hasta definir el modelo financiero.
  const rutasFinancieras = [
    '/pagos',
    '/saldo/recargas',
    '/pagos/:id/capturar',
    '/pagos/:id/cancelar',
  ];

  for (const ruta of rutasFinancieras) {
    registrarRuta('post', ruta, async () => {
      throw new ErrorHelpi(
        501,
        'La integración financiera todavía no está implementada.',
      );
    });
  }

  registrarRuta('get', '/saldo', async () => {
    throw new ErrorHelpi(
      501,
      'La consulta del saldo financiero todavía no está implementada.',
    );
  });

  // Respuesta para rutas inexistentes.
  aplicacion.use((solicitud, respuesta) => {
    respuesta.status(404).json({
      correcto: false,
      mensaje: 'La ruta solicitada no existe.',
    });
  });

  // Manejo centralizado de errores.
  aplicacion.use(
    (error, solicitud, respuesta, siguiente) => {
      let estado = error.estado;
      let mensajePersonalizado = null;
      const textoError = String(error?.message || '');
      const codigoGrpc = error?.code;

      if (estado == null) {
        if (error.type === 'entity.too.large') {
          estado = 413;
          mensajePersonalizado =
            'El contenido enviado supera el tamaño máximo permitido.';
        } else if (error instanceof SyntaxError) {
          estado = 400;
          mensajePersonalizado =
            'El formato JSON enviado al servidor no es válido.';
        } else if (
          codigoGrpc === 9 ||
          /FAILED_PRECONDITION|requires an index/i.test(
            textoError,
          )
        ) {
          estado = 503;
          mensajePersonalizado =
            'La consulta en Firestore requiere un índice compuesto o ajuste de consulta. Pulsa Reintentar.';
        } else if (
          codigoGrpc === 7 ||
          /PERMISSION_DENIED/i.test(textoError)
        ) {
          estado = 503;
          mensajePersonalizado =
            'El servidor no tiene permisos suficientes en Firestore para realizar esta operación.';
        } else if (
          codigoGrpc === 14 ||
          codigoGrpc === 4 ||
          /UNAVAILABLE|DEADLINE_EXCEEDED|ETIMEDOUT|ECONNRESET/i.test(
            textoError,
          )
        ) {
          estado = 503;
          mensajePersonalizado =
            'No se pudo conectar temporalmente con la base de datos Firestore. Pulsa Reintentar.';
        } else if (
          codigoGrpc === 16 ||
          /UNAUTHENTICATED|invalid_grant/i.test(textoError)
        ) {
          estado = 503;
          mensajePersonalizado =
            'El servidor no pudo autenticarse con Firebase Admin / Firestore. Verifica la configuración del servidor.';
        } else {
          estado = 500;
        }
      }

      if (estado >= 500) {
        // Registro diagnóstico seguro: sin tokens, contraseñas ni datos personales
        console.error('Operación fallida en el servidor:', {
          metodo: solicitud.method,
          ruta: solicitud.originalUrl || solicitud.path,
          estado,
          codigo: error.code ?? error.name,
          detalle: textoError.slice(0, 300),
        });
      }

      let mensajeRespuesta =
        mensajePersonalizado ?? error.message;

      if (estado === 500 && !mensajePersonalizado) {
        const ruta = solicitud.path || '';
        if (ruta.includes('/solicitudes')) {
          mensajeRespuesta =
            'Ocurrió un error en el servidor al consultar los servicios. Pulsa Reintentar.';
        } else if (ruta.includes('/notificaciones')) {
          mensajeRespuesta =
            'Ocurrió un error en el servidor al consultar las notificaciones. Pulsa Reintentar.';
        } else if (ruta.includes('/terminos')) {
          mensajeRespuesta =
            'Ocurrió un error en el servidor al procesar los Términos y condiciones. Pulsa Reintentar.';
        } else {
          mensajeRespuesta =
            'Ocurrió un error interno en el servidor. Pulsa Reintentar.';
        }
      }

      respuesta.status(estado).json({
        correcto: false,
        codigo: error.code ?? undefined,
        mensaje: mensajeRespuesta,
      });
    },
  );

  return aplicacion;
}

module.exports = {
  crearAplicacion,
};
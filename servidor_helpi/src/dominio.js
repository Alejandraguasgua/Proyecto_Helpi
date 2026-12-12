'use strict';

const { randomUUID } = require('node:crypto');

class ErrorHelpi extends Error {
  constructor(estado, mensaje) {
    super(mensaje);
    this.estado = estado;
  }
}

function exigir(condicion, mensaje, estado = 400) {
  if (!condicion) {
    throw new ErrorHelpi(estado, mensaje);
  }
}

function texto(valor, nombre, minimo = 1, maximo = 500) {
  exigir(
    typeof valor === 'string',
    `${nombre} debe ser texto.`,
  );

  const limpio = valor.trim();

  exigir(
    limpio.length >= minimo && limpio.length <= maximo,
    `${nombre}: escribe entre ${minimo} y ${maximo} caracteres.`,
  );

  return limpio;
}

const categorias = [
  'Soporte técnico',
  'Tutorías',
  'Reparaciones',
  'Hogar',
  'Mascotas',
  'Mudanzas',
];

const estadosSolicitud = [
  'Publicada',
  'Aceptada',
  'En Proceso',
  'Completada',
  'Cancelada',
];

function normalizarTextoBusqueda(valor) {
  return String(valor || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .replace(/\s+/g, ' ')
    .trim();
}

const VERSION_TERMINOS_VIGENTE = 'v1.0';
const VERSION_PRIVACIDAD_VIGENTE = 'v1.0';
const FECHA_VIGENCIA_DOCUMENTOS = '2026-11-11';
const DOCUMENTO_TERMINOS_ID = 'terminos_condiciones_helpi';
const DOCUMENTO_PRIVACIDAD_ID = 'aviso_privacidad_helpi';
const IDS_DOCUMENTO_TERMINOS_VALIDOS = new Set([
  DOCUMENTO_TERMINOS_ID,
  'terminos_y_privacidad_helpi',
]);

function tieneAceptacionVigente(perfil, uidEsperado = null) {
  if (!perfil || typeof perfil !== 'object') {
    return false;
  }

  const aceptacion = perfil.terminosAceptados;

  if (!aceptacion || typeof aceptacion !== 'object') {
    return false;
  }

  const uidObjetivo = uidEsperado || perfil.uid || null;

  if (
    uidObjetivo &&
    typeof aceptacion.uid === 'string' &&
    aceptacion.uid.trim() !== '' &&
    aceptacion.uid !== uidObjetivo
  ) {
    return false;
  }

  const documentoValido =
    aceptacion.documentoId == null ||
    IDS_DOCUMENTO_TERMINOS_VALIDOS.has(aceptacion.documentoId);

  const fechaValida =
    (typeof aceptacion.fechaAceptacion === 'string' &&
      aceptacion.fechaAceptacion.trim().length > 0) ||
    typeof aceptacion.fechaAceptacion?.toDate === 'function';

  return Boolean(
    documentoValido &&
      aceptacion.versionTerminos ===
        VERSION_TERMINOS_VIGENTE &&
      aceptacion.versionPrivacidad ===
        VERSION_PRIVACIDAD_VIGENTE &&
      fechaValida,
  );
}

/**
 * Indica si una cuenta está suspendida en este momento.
 * La suspensión puede ser indefinida (sin `suspendidoHasta`) o temporal
 * (con `suspendidoHasta` en formato ISO); al vencer la fecha deja de contar.
 */
function estaSuspendido(perfil, ahora = new Date()) {
  if (!perfil || perfil.suspendido !== true) return false;

  const hasta = perfil.suspendidoHasta;
  if (!hasta) return true;

  const fin = new Date(hasta);
  if (Number.isNaN(fin.getTime())) return true;

  return fin.getTime() > ahora.getTime();
}

const MILISEGUNDOS_POR_DIA = 24 * 60 * 60 * 1000;

/**
 * Un usuario puede actuar como prestador (proveedor) solo si un
 * administrador aprobó su solicitud de verificación.
 */
function esProveedorAprobado(perfil) {
  return perfil?.estadoProveedor === 'aprobado';
}

/**
 * Puede usar el rol de prestador: proveedor aprobado o administrador.
 * `esAdmin` viene del token (claim `admin`), no del documento del usuario,
 * para que nadie pueda dárselo escribiendo en su propio perfil.
 */
function puedeSerPrestador(perfil, esAdmin = false) {
  return esAdmin === true || esProveedorAprobado(perfil);
}

/** Valida una cédula ecuatoriana (10 dígitos, provincia y dígito verificador). */
function cedulaEcuatorianaValida(cedula) {
  if (!/^[0-9]{10}$/.test(cedula)) return false;

  const provincia = Number(cedula.slice(0, 2));
  if (!((provincia >= 1 && provincia <= 24) || provincia === 30)) return false;
  if (Number(cedula[2]) >= 6) return false;

  const coeficientes = [2, 1, 2, 1, 2, 1, 2, 1, 2];
  let suma = 0;

  for (let i = 0; i < 9; i += 1) {
    let valor = Number(cedula[i]) * coeficientes[i];
    if (valor > 9) valor -= 9;
    suma += valor;
  }

  return (10 - (suma % 10)) % 10 === Number(cedula[9]);
}

// --- Billetera (saldo de los prestadores) ---------------------------------
// Al aceptar una solicitud se retiene un % del valor del servicio del saldo
// del prestador. Al completarse, lo retenido se cobra; si se cancela, se
// devuelve al saldo disponible.
const COMISION_PORCENTAJE = Number(process.env.HELPI_COMISION_PORCENTAJE ?? 13);
const RECARGA_MINIMA_CENTAVOS = 100; // USD 1.00
const RECARGA_MAXIMA_CENTAVOS = 50000; // USD 500.00

function calcularComision(montoCentavos, porcentaje = COMISION_PORCENTAJE) {
  const monto = Number(montoCentavos) || 0;
  return Math.max(0, Math.round((monto * porcentaje) / 100));
}

function dolares(centavos) {
  return `USD ${((Number(centavos) || 0) / 100).toFixed(2)}`;
}

/**
 * Línea de tiempo de una solicitud: cada cambio de estado queda registrado
 * con quién lo hizo y cuándo. Se guardan como máximo 50 eventos.
 */
function conHistorial(solicitud, entrada) {
  const anterior = Array.isArray(solicitud.historial) ? solicitud.historial : [];
  const evento = {
    estado: entrada.estado,
    accion: entrada.accion,
    por: entrada.por,
    fecha: entrada.fecha,
    ...(entrada.motivo ? { motivo: entrada.motivo } : {}),
  };
  return [...anterior, evento].slice(-50);
}

/** Evita que el texto escrito por usuarios se interprete como HTML en los correos. */
function escaparHtml(valor) {
  return String(valor ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

/** Diseño común de los correos de Helpi. */
function plantillaCorreo(titulo, contenido) {
  return `<!doctype html><html><body style="margin:0;background:#f1f5f9;font-family:Arial,sans-serif">
<div style="max-width:560px;margin:24px auto;background:#ffffff;border-radius:16px;overflow:hidden">
<div style="background:#087F8C;color:#ffffff;padding:18px 24px;font-size:20px;font-weight:bold">Helpi</div>
<div style="padding:24px;color:#15324F;font-size:15px;line-height:1.5">
<h2 style="margin-top:0;font-size:18px">${escaparHtml(titulo)}</h2>${contenido}
</div>
<div style="padding:14px 24px;color:#64748b;font-size:12px;border-top:1px solid #e2e8f0">
Recibes este correo porque tienes una cuenta en Helpi.</div></div></body></html>`;
}

/** Oculta el teléfono para mostrarlo: +593 •••• 4567 */
function telefonoOculto(telefono) {
  const limpio = String(telefono || '');
  return limpio.length > 4 ? `${limpio.slice(0, 4)} •••• ${limpio.slice(-4)}` : limpio;
}

function billeteraVacia(uid) {
  return {
    uid,
    disponibleCentavos: 0,
    retenidoCentavos: 0,
    totalRecargadoCentavos: 0,
    totalComisionesCentavos: 0,
  };
}

const TIPOS_DOCUMENTO_PROVEEDOR = ['cedula_frente', 'cedula_reverso', 'selfie'];
const DOCUMENTOS_PROVEEDOR_OBLIGATORIOS = ['cedula_frente', 'cedula_reverso'];
const BYTES_MAXIMOS_DOCUMENTO = 450 * 1024;

/** Revisa que el texto base64 sea una imagen JPG, PNG o WEBP de tamaño razonable. */
function imagenDocumento(base64) {
  exigir(
    typeof base64 === 'string' && base64.length > 0,
    'Adjunta la foto del documento.',
  );

  const limpio = base64.replace(/^data:image\/[a-z]+;base64,/, '');

  exigir(
    /^[A-Za-z0-9+/=\s]+$/.test(limpio),
    'La foto no tiene un formato válido.',
  );

  const bytes = Buffer.from(limpio, 'base64');

  exigir(bytes.length >= 2 * 1024, 'La foto es demasiado pequeña o está dañada.');
  exigir(
    bytes.length <= BYTES_MAXIMOS_DOCUMENTO,
    'La foto pesa demasiado. Usa una imagen de menos de 450 KB.',
    413,
  );

  let contentType = null;

  if (bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
    contentType = 'image/jpeg';
  } else if (
    bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47
  ) {
    contentType = 'image/png';
  } else if (
    bytes.subarray(0, 4).toString('ascii') === 'RIFF' &&
    bytes.subarray(8, 12).toString('ascii') === 'WEBP'
  ) {
    contentType = 'image/webp';
  }

  exigir(contentType, 'La foto debe ser JPG, PNG o WEBP.');

  return {
    contentType,
    bytes: bytes.length,
    imagenBase64: bytes.toString('base64'),
  };
}
const ESTADOS_REPORTE_ATENDIDO = new Set(['resuelto', 'descartado']);

function coordenadas(valor) {
  exigir(
    valor &&
      Number.isFinite(valor.latitud) &&
      Number.isFinite(valor.longitud),
    'Coordenadas inválidas.',
  );

  exigir(
    Math.abs(valor.latitud) <= 90 &&
      Math.abs(valor.longitud) <= 180,
    'Coordenadas fuera de rango.',
  );

  return {
    latitud: valor.latitud,
    longitud: valor.longitud,
  };
}

function validarSolicitud(datos, ahora = new Date(), listaCategorias = categorias) {
  exigir(
    datos && typeof datos === 'object',
    'Faltan los datos de la solicitud.',
  );

  exigir(
    listaCategorias.includes(datos.categoria),
    'Selecciona una categoría válida.',
  );

  exigir(
    Number.isSafeInteger(datos.montoCentavos) &&
      datos.montoCentavos >= 100 &&
      datos.montoCentavos <= 1000000,
    'El monto debe estar entre USD 1 y USD 10.000.',
  );

  const fecha = new Date(datos.fechaServicio);

  exigir(
    Number.isFinite(fecha.getTime()) && fecha > ahora,
    'Selecciona una fecha futura.',
  );

  const tituloLimpio = texto(datos.titulo, 'Título', 5, 100);
  const ciudadLimpia = texto(datos.ciudad, 'Ciudad', 2, 80);

  return {
    titulo: tituloLimpio,
    tituloNormalizado: normalizarTextoBusqueda(tituloLimpio),

    descripcion: texto(
      datos.descripcion,
      'Descripción',
      15,
      1000,
    ),

    categoria: datos.categoria,
    ciudad: ciudadLimpia,
    ciudadNormalizada: normalizarTextoBusqueda(ciudadLimpia),
    sector: texto(datos.sector, 'Sector', 2, 100),
    horario: texto(datos.horario, 'Horario', 3, 100),

    fechaServicio: fecha.toISOString(),
    montoCentavos: datos.montoCentavos,
    ubicacion: coordenadas(datos.ubicacion),
  };
}

function distanciaKm(origen, destino) {
  const radianes = (valor) => (valor * Math.PI) / 180;

  const diferenciaLatitud = radianes(
    destino.latitud - origen.latitud,
  );

  const diferenciaLongitud = radianes(
    destino.longitud - origen.longitud,
  );

  const valor =
    Math.sin(diferenciaLatitud / 2) ** 2 +
    Math.cos(radianes(origen.latitud)) *
      Math.cos(radianes(destino.latitud)) *
      Math.sin(diferenciaLongitud / 2) ** 2;

  return (
    6371 *
    2 *
    Math.asin(Math.sqrt(Math.min(1, valor)))
  );
}

class ServicioHelpi {
  /**
   * `opciones.correo` (SendGrid) y `opciones.sms` (Twilio) son opcionales;
   * sin ellos no se envían correos ni se puede verificar el teléfono.
   */
  constructor(almacen, reloj = () => new Date(), opciones = {}) {
    this.almacen = almacen;
    this.reloj = reloj;
    this.correo = opciones.correo ?? null;
    this.sms = opciones.sms ?? null;
  }

  /** Envía un correo sin bloquear ni romper la operación si falla. */
  avisarPorCorreo(destino, asunto, html) {
    if (!destino || !this.correo) return;

    Promise.resolve()
      .then(() =>
        this.correo.enviar({
          para: destino,
          asunto,
          html: plantillaCorreo(asunto, html),
        }),
      )
      .catch((error) => console.error('No se pudo enviar el correo:', error.message));
  }

  /** Busca el correo del usuario y le envía el mensaje (en segundo plano). */
  correoAUsuario(uid, asunto, html) {
    if (!uid || !this.correo) return;

    this.almacen
      .get(`usuarios/${uid}`)
      .then((perfil) => this.avisarPorCorreo(perfil?.correo, asunto, html))
      .catch(() => {});
  }

  async perfil(uid, { exigirTerminos = true } = {}) {
    const perfil = await this.almacen.get(`usuarios/${uid}`);

    exigir(
      perfil && perfil.perfilCompleto,
      'Completa tu perfil antes de continuar.',
      409,
    );

    exigir(
      !estaSuspendido(perfil, this.reloj()),
      'Esta cuenta está suspendida.',
      403,
    );

    if (exigirTerminos) {
      exigir(
        tieneAceptacionVigente(perfil, uid),
        'Debes aceptar los Términos y condiciones vigentes para continuar.',
        403,
      );
    }

    return perfil;
  }

  async actualizarPerfil(uid, datos = {}, { esAdmin = false } = {}) {
    const configuracion = await this.configuracion();

    exigir(
      datos && typeof datos === 'object',
      'Faltan los datos del perfil.',
      400,
    );

    const fechaServidor = this.reloj().toISOString();

    return this.almacen.atomic(async (transaccion) => {
      const usuarioExistente =
        (await transaccion.get(`usuarios/${uid}`)) || {};

      exigir(
        !estaSuspendido(usuarioExistente, this.reloj()),
        'Esta cuenta está suspendida.',
        403,
      );

      const camposPermitidos = {};

      if (datos.rol !== undefined) {
        exigir(
          ['solicitante', 'prestador'].includes(datos.rol),
          'Selecciona un rol válido.',
          400,
        );
        exigir(
          datos.rol !== 'prestador' ||
            puedeSerPrestador(usuarioExistente, esAdmin),
          'Para ser prestador primero envía tu solicitud de proveedor y espera la aprobación del administrador.',
          403,
        );
        camposPermitidos.rol = datos.rol;
      }

      if (datos.nombre !== undefined) {
        camposPermitidos.nombre = texto(
          datos.nombre,
          'Nombre',
          3,
          80,
        );
      }

      if (datos.telefono !== undefined) {
        const telLimpio = texto(
          datos.telefono,
          'Teléfono',
          8,
          20,
        );
        exigir(
          /^\+5939[0-9]{8}$/.test(telLimpio),
          'El teléfono debe tener formato +593 seguido de 9 dígitos que inicien en 9.',
          400,
        );
        camposPermitidos.telefono = telLimpio;
        // Si cambia el número, hay que verificarlo de nuevo.
        if (telLimpio !== usuarioExistente?.telefonoVerificadoNumero) {
          camposPermitidos.telefonoVerificado = false;
        }
      }

      if (datos.ciudad !== undefined) {
        camposPermitidos.ciudad = texto(
          datos.ciudad,
          'Ciudad',
          2,
          80,
        );
      }

      if (datos.sector !== undefined) {
        camposPermitidos.sector = texto(
          datos.sector,
          'Sector',
          3,
          100,
        );
      }

      if (datos.presentacion !== undefined) {
        camposPermitidos.presentacion = texto(
          String(datos.presentacion ?? ''),
          'Presentación',
          0,
          300,
        );
      }

      if (datos.disponibilidad !== undefined) {
        camposPermitidos.disponibilidad = texto(
          String(datos.disponibilidad ?? ''),
          'Disponibilidad',
          0,
          150,
        );
      }

      if (datos.habilidades !== undefined) {
        camposPermitidos.habilidades = texto(
          String(datos.habilidades ?? ''),
          'Habilidades',
          0,
          500,
        );
      }

      if (Array.isArray(datos.categorias)) {
        camposPermitidos.categorias = datos.categorias.filter(
          (cat) => configuracion.categorias.includes(cat),
        );
      }

      const actualizado = {
        ...usuarioExistente,
        ...camposPermitidos,
        uid,
        correo: usuarioExistente.correo ?? '',
        perfilCompleto:
          usuarioExistente.perfilCompleto ?? true,
        fechaActualizacion: fechaServidor,
      };

      if (usuarioExistente.terminosAceptados) {
        actualizado.terminosAceptados =
          usuarioExistente.terminosAceptados;
      }

      if (usuarioExistente.historialAceptacionesTerminos) {
        actualizado.historialAceptacionesTerminos =
          usuarioExistente.historialAceptacionesTerminos;
      }

      if (usuarioExistente.promedio !== undefined) {
        actualizado.promedio = usuarioExistente.promedio;
      }

      if (usuarioExistente.totalCalificaciones !== undefined) {
        actualizado.totalCalificaciones =
          usuarioExistente.totalCalificaciones;
      }

      if (usuarioExistente.sumaCalificaciones !== undefined) {
        actualizado.sumaCalificaciones =
          usuarioExistente.sumaCalificaciones;
      }

      transaccion.set(`usuarios/${uid}`, actualizado);

      return actualizado;
    });
  }

  terminosVigentes() {
    return {
      documentoId: DOCUMENTO_TERMINOS_ID,
      versionTerminos: VERSION_TERMINOS_VIGENTE,
      avisoPrivacidadId: DOCUMENTO_PRIVACIDAD_ID,
      versionPrivacidad: VERSION_PRIVACIDAD_VIGENTE,
      fechaVigencia: FECHA_VIGENCIA_DOCUMENTOS,
    };
  }

  async aceptarTerminos(uid, datos, { correo } = {}) {
    exigir(
      datos && typeof datos === 'object',
      'Faltan los datos de aceptación.',
    );

    exigir(
      datos.versionTerminos === VERSION_TERMINOS_VIGENTE,
      `La versión de Términos debe ser la vigente (${VERSION_TERMINOS_VIGENTE}).`,
      400,
    );

    exigir(
      datos.versionPrivacidad === VERSION_PRIVACIDAD_VIGENTE,
      `La versión del Aviso de privacidad debe ser la vigente (${VERSION_PRIVACIDAD_VIGENTE}).`,
      400,
    );

    const fechaServidor = this.reloj().toISOString();
    const idRegistro = randomUUID();

    const aceptacion = {
      id: idRegistro,
      uid,
      documentoId: DOCUMENTO_TERMINOS_ID,
      versionTerminos: datos.versionTerminos,
      avisoPrivacidadId: DOCUMENTO_PRIVACIDAD_ID,
      versionPrivacidad: datos.versionPrivacidad,
      fechaAceptacion: fechaServidor,
    };

    let primeraVez = false;

    const resultado = await this.almacen.atomic(async (transaccion) => {
      const usuarioExistente =
        (await transaccion.get(`usuarios/${uid}`)) || {};

      exigir(
        !estaSuspendido(usuarioExistente, this.reloj()),
        'Esta cuenta está suspendida.',
        403,
      );

      const versionDoc = await transaccion.get(
        `documentos_legales/${DOCUMENTO_TERMINOS_ID}_${VERSION_TERMINOS_VIGENTE}`,
      );

      if (!versionDoc) {
        transaccion.set(
          `documentos_legales/${DOCUMENTO_TERMINOS_ID}_${VERSION_TERMINOS_VIGENTE}`,
          {
            documentoId: DOCUMENTO_TERMINOS_ID,
            versionTerminos: VERSION_TERMINOS_VIGENTE,
            avisoPrivacidadId: DOCUMENTO_PRIVACIDAD_ID,
            versionPrivacidad: VERSION_PRIVACIDAD_VIGENTE,
            fechaVigencia: FECHA_VIGENCIA_DOCUMENTOS,
          },
        );
      }

      // Registra en el historial inmutable de aceptaciones de Firestore
      transaccion.set(
        `aceptaciones_terminos/${idRegistro}`,
        aceptacion,
      );

      const resumenAceptacion = {
        id: aceptacion.id,
        uid,
        documentoId: aceptacion.documentoId,
        versionTerminos: aceptacion.versionTerminos,
        avisoPrivacidadId: aceptacion.avisoPrivacidadId,
        versionPrivacidad: aceptacion.versionPrivacidad,
        fechaAceptacion: aceptacion.fechaAceptacion,
      };

      const historialPrevio = Array.isArray(
        usuarioExistente.historialAceptacionesTerminos,
      )
        ? usuarioExistente.historialAceptacionesTerminos
        : [];
      primeraVez = historialPrevio.length === 0;

      // Actualiza la aceptación vigente y su historial en el perfil del usuario
      transaccion.set(`usuarios/${uid}`, {
        ...usuarioExistente,
        uid,
        terminosAceptados: resumenAceptacion,
        historialAceptacionesTerminos: [
          ...historialPrevio,
          resumenAceptacion,
        ],
        fechaActualizacion: fechaServidor,
      });

      return {
        correcto: true,
        datos: aceptacion,
      };
    });

    if (primeraVez) {
      this.avisarPorCorreo(
        correo,
        '¡Bienvenido a Helpi!',
        '<p>Tu cuenta está lista. En Helpi puedes pedir ayuda a personas de tu ' +
          'zona o, si quieres ofrecer tus servicios, solicitar ser proveedor ' +
          'desde <b>Mi perfil</b>.</p>',
      );
    }

    return resultado;
  }

  async crear(uid, datos) {
    await this.perfil(uid);
    const configuracion = await this.configuracion();

    const campos = validarSolicitud(datos, this.reloj(), configuracion.categorias);
    let claveIdempotencia = null;

    if (
      datos.claveIdempotencia != null &&
      String(datos.claveIdempotencia).trim() !== ''
    ) {
      claveIdempotencia = String(datos.claveIdempotencia).trim();
      exigir(
        /^[A-Za-z0-9_-]{8,120}$/.test(claveIdempotencia),
        'La clave de idempotencia no es válida.',
        400,
      );
    }

    const ahoraIso = this.reloj().toISOString();

    if (claveIdempotencia) {
      const resultado = await this.almacen.atomic(async (transaccion) => {
        const rutaIdemp = `idempotencia_solicitudes/${uid}_crear_${claveIdempotencia}`;
        const previo = await transaccion.get(rutaIdemp);

        if (previo && previo.solicitudId) {
          const existente = await transaccion.get(
            `solicitudes/${previo.solicitudId}`,
          );
          if (existente) {
            return existente;
          }
        }

        const identificador = randomUUID();
        const solicitud = {
          ...campos,
          id: identificador,
          solicitanteUid: uid,
          prestadorUid: null,
          estado: 'Publicada',
          creada: ahoraIso,
          version: 1,
          historial: conHistorial({}, {
            estado: 'Publicada',
            accion: 'publicar',
            por: 'solicitante',
            fecha: ahoraIso,
          }),
        };

        transaccion.set(`solicitudes/${identificador}`, solicitud);
        transaccion.set(rutaIdemp, {
          uid,
          operacion: 'crear',
          claveIdempotencia,
          solicitudId: identificador,
          creada: ahoraIso,
        });

        return solicitud;
      });
            if (resultado.creada === ahoraIso) {
              this.notificarPrestadoresZona(resultado).catch(() => {});
            }

            return resultado;
    }

    const identificador = randomUUID();

    const solicitud = {
      ...campos,
      id: identificador,
      solicitanteUid: uid,
      prestadorUid: null,
      estado: 'Publicada',
      creada: ahoraIso,
      version: 1,
      historial: conHistorial({}, {
        estado: 'Publicada',
        accion: 'publicar',
        por: 'solicitante',
        fecha: ahoraIso,
      }),
    };

    await this.almacen.set(
      `solicitudes/${identificador}`,
      solicitud,
    );

    this.notificarPrestadoresZona(solicitud).catch(() => {});
    return solicitud;
  }

  async obtener(uid, identificador) {
    await this.perfil(uid);

    const solicitud = await this.almacen.get(
      `solicitudes/${identificador}`,
    );

    exigir(
      solicitud,
      'La solicitud no existe.',
      404,
    );

    exigir(
      solicitud.estado === 'Publicada' ||
        [
          solicitud.solicitanteUid,
          solicitud.prestadorUid,
        ].includes(uid),
      'No tienes acceso a esta solicitud.',
      403,
    );

    return solicitud;
  }

  async listar(uid, filtros = {}) {
    await this.perfil(uid);
    const configuracion = await this.configuracion();

    exigir(
      !(filtros.mias === 'true' && filtros.aceptadas === 'true'),
      'No puedes filtrar simultáneamente por solicitudes propias y aceptadas.',
      400,
    );

    let campo = 'estado';
    let valor = 'Publicada';

    if (filtros.mias === 'true') {
      campo = 'solicitanteUid';
      valor = uid;
    }

    if (filtros.aceptadas === 'true') {
      campo = 'prestadorUid';
      valor = uid;
    }

    let estadoFiltro = null;
    if (filtros.estado != null && String(filtros.estado).trim() !== '') {
      estadoFiltro = String(filtros.estado).trim();
      exigir(
        estadosSolicitud.includes(estadoFiltro),
        'Selecciona un estado válido.',
        400,
      );
    }

    let categoriaFiltro = null;
    if (filtros.categoria != null && String(filtros.categoria).trim() !== '') {
      categoriaFiltro = String(filtros.categoria).trim();
      exigir(
        configuracion.categorias.includes(categoriaFiltro),
        'Selecciona una categoría válida.',
        400,
      );
    }

    let ciudadFiltro = null;
    if (filtros.ciudad != null && String(filtros.ciudad).trim() !== '') {
      ciudadFiltro = normalizarTextoBusqueda(
        texto(String(filtros.ciudad), 'Ciudad', 2, 80),
      );
    }

    let prefijoTitulo = '';
    if (filtros.busqueda != null && String(filtros.busqueda).trim() !== '') {
      const busquedaLimpia = texto(
        String(filtros.busqueda),
        'Búsqueda',
        1,
        100,
      );
      prefijoTitulo = normalizarTextoBusqueda(busquedaLimpia);
    }

    const orden =
      filtros.orden != null && String(filtros.orden).trim() !== ''
        ? String(filtros.orden).trim()
        : 'recientes';

    exigir(
      ['recientes', 'fecha_servicio'].includes(orden),
      'Selecciona un criterio de ordenamiento válido.',
      400,
    );

    const limite =
      filtros.limite != null ? Number(filtros.limite) : 20;

    exigir(
      Number.isInteger(limite) && limite >= 1 && limite <= 50,
      'El límite de paginación debe estar entre 1 y 50.',
      400,
    );

    let cursorOrden = null;
    let cursorId = null;

    if (filtros.cursor != null && String(filtros.cursor).trim() !== '') {
      const partes = String(filtros.cursor).split('|');
      exigir(
        partes.length === 2,
        'El cursor de paginación no es válido.',
        400,
      );

      [cursorOrden, cursorId] = partes;
      const fechaCursor = new Date(cursorOrden);

      exigir(
        Number.isFinite(fechaCursor.getTime()) &&
          /^[A-Za-z0-9_-]{1,150}$/.test(cursorId),
        'El cursor de paginación no es válido.',
        400,
      );
    }

    const punto =
      filtros.latitud != null
        ? coordenadas({
            latitud: Number(filtros.latitud),
            longitud: Number(filtros.longitud),
          })
        : null;

    const radio = Number(filtros.radio ?? 25);

    exigir(
      Number.isFinite(radio) && radio > 0 && radio <= 100,
      'El radio debe ser mayor de 0 y de hasta 100 km.',
    );

    const esMisServicios =
      campo === 'solicitanteUid' || campo === 'prestadorUid';

    if (
      esMisServicios &&
      !punto &&
      typeof this.almacen.listSolicitudes === 'function'
    ) {
      return this.almacen.listSolicitudes({
        campoPropietario: campo,
        uid,
        estado: estadoFiltro,
        categoria: categoriaFiltro,
        ciudadNormalizada: ciudadFiltro,
        prefijoTitulo,
        orden,
        cursorOrden,
        cursorId,
        limite,
      });
    }

    const pagina = await this.almacen.list(
      'solicitudes',
      campo,
      valor,
    );

    const ocultas =
      campo === 'estado'
        ? await this.almacen.list('ocultas', 'uid', uid)
        : { datos: [] };

    const identificadoresOcultos = new Set(
      ocultas.datos.map((elemento) => elemento.solicitudId),
    );

    // 1. Filtrar primero por todos los criterios combinados antes de ordenar y paginar
    const filtrados = pagina.datos
      .filter(
        (solicitud) =>
          campo !== 'estado' || solicitud.solicitanteUid !== uid,
      )
      .filter(
        (solicitud) =>
          !identificadoresOcultos.has(solicitud.id),
      )
      .filter(
        (solicitud) =>
          !estadoFiltro ||
          solicitud.estado === estadoFiltro,
      )
      .filter(
        (solicitud) =>
          !ciudadFiltro ||
          normalizarTextoBusqueda(
            solicitud.ciudadNormalizada || solicitud.ciudad,
          ) === ciudadFiltro,
      )
      .filter(
        (solicitud) =>
          !categoriaFiltro ||
          solicitud.categoria === categoriaFiltro,
      )
      .filter(
        (solicitud) =>
          !prefijoTitulo ||
          normalizarTextoBusqueda(
            solicitud.tituloNormalizado || solicitud.titulo,
          ).startsWith(prefijoTitulo),
      )
      .filter(
        (solicitud) =>
          campo !== 'estado' ||
          new Date(solicitud.fechaServicio) > this.reloj(),
      )
      .map((solicitud) => ({
        ...solicitud,
        distanciaKm: punto
          ? distanciaKm(punto, solicitud.ubicacion)
          : null,
      }))
      .filter(
        (solicitud) =>
          !punto || solicitud.distanciaKm <= radio,
      );

    // 2. Ordenar de forma determinística (fecha + id)
    filtrados.sort((primera, segunda) => {
      if (punto && !filtros.orden) {
        const difDistancia = primera.distanciaKm - segunda.distanciaKm;
        if (difDistancia !== 0) return difDistancia;
      }

      if (orden === 'fecha_servicio') {
        const cmpFecha = String(primera.fechaServicio || '').localeCompare(
          String(segunda.fechaServicio || ''),
        );
        if (cmpFecha !== 0) return cmpFecha;
        return String(primera.id || '').localeCompare(
          String(segunda.id || ''),
        );
      }

      const cmpCreada = String(segunda.creada || '').localeCompare(
        String(primera.creada || ''),
      );
      if (cmpCreada !== 0) return cmpCreada;
      return String(segunda.id || '').localeCompare(
        String(primera.id || ''),
      );
    });

    // 3. Aplicar cursor estable después de filtrar y ordenar
    const trasCursor = cursorOrden
      ? filtrados.filter((solicitud) => {
          if (orden === 'fecha_servicio') {
            return (
              solicitud.fechaServicio > cursorOrden ||
              (solicitud.fechaServicio === cursorOrden &&
                solicitud.id > cursorId)
            );
          }
          return (
            solicitud.creada < cursorOrden ||
            (solicitud.creada === cursorOrden &&
              solicitud.id < cursorId)
          );
        })
      : filtrados;

    const datos = trasCursor.slice(0, limite);
    const ultimo = datos.at(-1);
    const campoCursor =
      ultimo &&
      (orden === 'fecha_servicio'
        ? ultimo.fechaServicio
        : ultimo.creada);

    return {
      datos,
      siguienteCursor:
         datos.length === limite && ultimo
          ? `${campoCursor}|${ultimo.id}`
          : null,
    };
  }

  async editar(uid, identificador, datos) {
    await this.perfil(uid);

    exigir(
      datos && typeof datos === 'object',
      'Faltan los datos de la solicitud.',
      400,
    );

    exigir(
      Number.isInteger(datos.version) && datos.version >= 1,
      'Indica la versión actual de la solicitud.',
      400,
    );

    const configuracion = await this.configuracion();
    const existente = await this.almacen.get(`solicitudes/${identificador}`);
    const campos = validarSolicitud(
      datos,
      this.reloj(),
      // Al editar se acepta también la categoría que ya tenía, aunque el
      // administrador la haya quitado de la lista.
      [...configuracion.categorias, existente?.categoria].filter(Boolean),
    );

    const ahoraIso = this.reloj().toISOString();

    return this.almacen.atomic(async (transaccion) => {
      const solicitud = await transaccion.get(
        `solicitudes/${identificador}`,
      );

      exigir(
        solicitud,
        'La solicitud no existe.',
        404,
      );

      exigir(
        solicitud.solicitanteUid === uid,
        'Solo el solicitante puede editar.',
        403,
      );

      exigir(
        solicitud.estado === 'Publicada',
        'Solo puedes editar solicitudes publicadas. Es posible que ya haya sido aceptada.',
        409,
      );

      exigir(
        datos.version === solicitud.version,
        'La solicitud cambió. Actualiza antes de editar.',
        409,
      );

      // Conserva estrictamente los campos internos controlados por el servidor
      const actualizada = {
        id: solicitud.id,
        solicitanteUid: solicitud.solicitanteUid,
        prestadorUid: null,
        estado: 'Publicada',
        creada: solicitud.creada,
        ...campos,
        actualizada: ahoraIso,
        version: solicitud.version + 1,
        historial: conHistorial(solicitud, {
          estado: 'Publicada',
          accion: 'editar',
          por: 'solicitante',
          fecha: ahoraIso,
        }),
      };

      transaccion.set(
        `solicitudes/${identificador}`,
        actualizada,
      );

      return actualizada;
    });
  }

  async cambiarEstado(
    uid,
    identificador,
    accion,
    motivo = '',
    { esAdmin = false } = {},
  ) {
    const resultado = await this.cambiarEstadoTransaccion(
      uid,
      identificador,
      accion,
      motivo,
      { esAdmin },
    );

    this.correosPorCambioDeEstado(accion, resultado, uid);
    return resultado;
  }

  /** Correos a la contraparte cuando un servicio se acepta, completa o cancela. */
  correosPorCambioDeEstado(accion, solicitud, uidActor) {
    if (!this.correo || !solicitud) return;

    const titulo = escaparHtml(solicitud.titulo || 'tu servicio');

    if (accion === 'aceptar') {
      this.correoAUsuario(
        solicitud.solicitanteUid,
        'Aceptaron tu solicitud',
        `<p>Un prestador aceptó <b>${titulo}</b>. Abre Helpi para ver sus datos y coordinar.</p>`,
      );
    } else if (accion === 'confirmar') {
      this.correoAUsuario(
        solicitud.prestadorUid,
        'Servicio completado',
        `<p>El solicitante confirmó que <b>${titulo}</b> se completó. ¡Buen trabajo!</p>`,
      );
    } else if (accion === 'cancelar') {
      const otro =
        uidActor === solicitud.solicitanteUid
          ? solicitud.prestadorUid
          : solicitud.solicitanteUid;
      this.correoAUsuario(
        otro,
        'Servicio cancelado',
        `<p>Se canceló <b>${titulo}</b>.</p><p>Motivo: ${escaparHtml(solicitud.motivoCancelacion || 'no indicado')}</p>`,
      );
    }
  }

  async cambiarEstadoTransaccion(
    uid,
    identificador,
    accion,
    motivo = '',
    { esAdmin = false } = {},
  ) {
    const perfil = await this.perfil(uid);
    const { comisionPorcentaje } = await this.configuracion();

    return this.almacen.atomic(async (transaccion) => {
      const solicitud = await transaccion.get(
        `solicitudes/${identificador}`,
      );

      exigir(
        solicitud,
        'La solicitud no existe.',
        404,
      );

      const esSolicitante =
        solicitud.solicitanteUid === uid;

      const esPrestador =
        solicitud.prestadorUid === uid;

      const ahoraIso = this.reloj().toISOString();
      const nombreActor =
        (perfil.nombre || '').trim() ||
        (esPrestador ? 'El prestador' : 'El solicitante');
      const tituloServicio =
        (solicitud.titulo || '').trim() || 'Servicio';

      let estado;
      let tipoAviso;
      let tituloAviso;
      let mensajeAviso;
      let comision = 0;
      let billeteraComision = null;

      // Comisión retenida que se cobrará (confirmar) o devolverá (cancelar).
      const tieneRetencion =
        solicitud.comisionEstado === 'retenida' &&
        Boolean(solicitud.comisionPrestadorUid) &&
        (solicitud.comisionRetenidaCentavos ?? 0) > 0;

      if (accion === 'aceptar') {
        exigir(
          puedeSerPrestador(perfil, esAdmin),
          'Tu cuenta de proveedor todavía no está aprobada por un administrador.',
          403,
        );
        exigir(
          perfil.rol === 'prestador' && !esSolicitante,
          'Debes actuar como prestador de otra persona.',
          403,
        );

        exigir(
          solicitud.estado === 'Publicada' &&
            new Date(solicitud.fechaServicio) > this.reloj(),
          'La solicitud ya fue aceptada o expiró.',
          409,
        );

        const contraparte = await transaccion.get(
          `usuarios/${solicitud.solicitanteUid}`,
        );

        exigir(
          contraparte && !estaSuspendido(contraparte, this.reloj()),
          'El solicitante no está disponible.',
          409,
        );

        const primerBloqueo = await transaccion.get(
          `bloqueos/${uid}_${solicitud.solicitanteUid}`,
        );

        const segundoBloqueo = await transaccion.get(
          `bloqueos/${solicitud.solicitanteUid}_${uid}`,
        );

        exigir(
          !primerBloqueo && !segundoBloqueo,
          'No se puede aceptar esta solicitud.',
          403,
        );

        // Se necesita saldo para cubrir la comisión que se retendrá.
        comision = calcularComision(solicitud.montoCentavos, comisionPorcentaje);
        billeteraComision =
          (await transaccion.get(`billeteras/${uid}`)) ?? billeteraVacia(uid);

        exigir(
          (billeteraComision.disponibleCentavos ?? 0) >= comision,
          `Saldo insuficiente. Para aceptar este servicio necesitas ${dolares(comision)} ` +
            `disponibles (${comisionPorcentaje}% del valor). Tu saldo disponible es ` +
            `${dolares(billeteraComision.disponibleCentavos)}. Recarga tu saldo para continuar.`,
          402,
        );

        estado = 'Aceptada';
        tipoAviso = 'solicitud_aceptada';
        tituloAviso = 'Solicitud aceptada';
        mensajeAviso = `${nombreActor} aceptó tu solicitud "${tituloServicio}".`;
      } else if (accion === 'iniciar') {
        exigir(
          esPrestador && solicitud.estado === 'Aceptada',
          'No puedes iniciar este servicio.',
          409,
        );

        estado = 'En Proceso';
        tipoAviso = 'servicio_iniciado';
        tituloAviso = 'Servicio iniciado';
        mensajeAviso = `${nombreActor} inició el servicio "${tituloServicio}".`;
      } else if (accion === 'finalizar') {
        exigir(
          esPrestador && solicitud.estado === 'En Proceso',
          'No puedes solicitar la finalización.',
          409,
        );

        // Idempotencia: solicitar finalización nuevamente no incrementa versión ni genera otro aviso.
        if (solicitud.finalizacionSolicitada === true) {
          return solicitud;
        }

        estado = 'En Proceso';
        tipoAviso = 'finalizacion_solicitada';
        tituloAviso = 'Confirmación de finalización pendiente';
        mensajeAviso = `${nombreActor} solicitó confirmar la finalización de "${tituloServicio}".`;
      } else if (accion === 'confirmar') {
        exigir(
          esSolicitante &&
            solicitud.estado === 'En Proceso' &&
            solicitud.finalizacionSolicitada,
          'No se puede confirmar la finalización.',
          409,
        );

        if (tieneRetencion) {
          billeteraComision =
            (await transaccion.get(
              `billeteras/${solicitud.comisionPrestadorUid}`,
            )) ?? billeteraVacia(solicitud.comisionPrestadorUid);
        }

        estado = 'Completada';
        tipoAviso = 'servicio_completado';
        tituloAviso = 'Servicio completado';
        mensajeAviso = `${nombreActor} confirmó la finalización de "${tituloServicio}".`;
      } else if (accion === 'cancelar') {
        exigir(
          (esSolicitante || esPrestador) &&
            [
              'Publicada',
              'Aceptada',
              'En Proceso',
            ].includes(solicitud.estado),
          'No puedes cancelar este servicio.',
          409,
        );

        motivo = texto(
          motivo,
          'Motivo',
          5,
          300,
        );

        exigir(
          !solicitud.pagoId,
          'El servicio tiene un pago asociado. Debe resolverse mediante el flujo de pagos o reclamos.',
          409,
        );

        if (tieneRetencion) {
          billeteraComision =
            (await transaccion.get(
              `billeteras/${solicitud.comisionPrestadorUid}`,
            )) ?? billeteraVacia(solicitud.comisionPrestadorUid);
        }

        estado = 'Cancelada';
        tipoAviso = 'servicio_cancelado';
        tituloAviso = 'Servicio cancelado';
        mensajeAviso = `${nombreActor} canceló el servicio "${tituloServicio}". Motivo: ${motivo}`;
      } else {
        throw new ErrorHelpi(
          400,
          'La acción solicitada no es válida.',
        );
      }

      const actualizada = {
        ...solicitud,
        estado,
        version: solicitud.version + 1,
        actualizada: ahoraIso,
      };

      if (accion === 'aceptar') {
        actualizada.prestadorUid = uid;
      }

      actualizada.historial = conHistorial(solicitud, {
        estado,
        accion,
        por: accion === 'aceptar' || esPrestador ? 'prestador' : 'solicitante',
        fecha: ahoraIso,
        motivo: accion === 'cancelar' ? motivo : null,
      });

      if (accion === 'finalizar') {
        actualizada.finalizacionSolicitada = true;
      }

      if (motivo) {
        actualizada.motivoCancelacion = motivo;
      }

      const destinatarios = [
        ...new Set(
          [
            solicitud.solicitanteUid,
            actualizada.prestadorUid,
          ].filter(
            (destinatario) =>
              destinatario && destinatario !== uid,
          ),
        ),
      ];

           // Lectura previa en la transacción para evitar duplicados ante reintentos
           const avisosParaCrear = [];
           for (const destinatario of destinatarios) {
             const idAviso = `notif_${identificador}_${tipoAviso}_${destinatario}`;
             const existente = await transaccion.get(
               `notificaciones/${idAviso}`,
             );

             if (!existente) {
               avisosParaCrear.push({
                 id: idAviso,
                 uid: destinatario,
                 destinatarioUid: destinatario,
                 solicitudId: identificador,
                 servicioTitulo: tituloServicio,
                 tipo: tipoAviso,
                 titulo: tituloAviso,
                 mensaje: mensajeAviso,
                 leida: false,
                 fechaLectura: null,
                 creada: ahoraIso,
               });
             }
           }

           if (accion === 'confirmar') {
                          for (const destinatario of [solicitud.solicitanteUid]) {
               avisosParaCrear.push({
                 id: `notif_${identificador}_calificar_${destinatario}`,
                 uid: destinatario,
                 destinatarioUid: destinatario,
                 solicitudId: identificador,
                 servicioTitulo: tituloServicio,
                 tipo: 'calificar_servicio',
                 titulo: 'Califica tu experiencia',
                 mensaje: `¿Cómo te fue con "${tituloServicio}"? Deja tu calificación.`,
                 leida: false,
                 fechaLectura: null,
                 creada: ahoraIso,
               });
             }
           }

           // Movimientos del saldo del prestador.
           if (accion === 'aceptar') {
             actualizada.comisionRetenidaCentavos = comision;
             actualizada.comisionPrestadorUid = uid;
             actualizada.comisionEstado = comision > 0 ? 'retenida' : null;

             if (comision > 0) {
               this.registrarMovimientoBilletera(transaccion, billeteraComision, {
                 tipo: 'retencion',
                 disponible: -comision,
                 retenido: comision,
                 montoCentavos: comision,
                 solicitud: actualizada,
                 descripcion: `Retención del ${comisionPorcentaje}% por aceptar "${tituloServicio}"`,
                 ahoraIso,
               });
             }
           } else if (billeteraComision && tieneRetencion) {
             const retenido = solicitud.comisionRetenidaCentavos;

             if (accion === 'confirmar') {
               actualizada.comisionEstado = 'cobrada';
               this.registrarMovimientoBilletera(transaccion, billeteraComision, {
                 tipo: 'comision_cobrada',
                 disponible: 0,
                 retenido: -retenido,
                 comisiones: retenido,
                 montoCentavos: retenido,
                 solicitud: actualizada,
                 descripcion: `Comisión cobrada por completar "${tituloServicio}"`,
                 ahoraIso,
               });
             } else if (accion === 'cancelar') {
               actualizada.comisionEstado = 'liberada';
               this.registrarMovimientoBilletera(transaccion, billeteraComision, {
                 tipo: 'retencion_liberada',
                 disponible: retenido,
                 retenido: -retenido,
                 montoCentavos: retenido,
                 solicitud: actualizada,
                 descripcion: `Devolución de lo retenido: se canceló "${tituloServicio}"`,
                 ahoraIso,
               });
             }
           }

           transaccion.set(
             `solicitudes/${identificador}`,
             actualizada,
           );

           for (const aviso of avisosParaCrear) {
             transaccion.set(
               `notificaciones/${aviso.id}`,
               aviso,
             );
           }

           return actualizada;
    });
  }

  async listarNotificaciones(uid, cursor, limite = 20) {
    await this.perfil(uid);

    exigir(
      Number.isInteger(limite) && limite >= 1 && limite <= 50,
      'El límite de paginación no es válido.',
      400,
    );

    let cursorFecha = null;
    let cursorId = null;

    if (cursor != null && String(cursor).trim() !== '') {
      const partes = String(cursor).split('|');
      exigir(
        partes.length === 2,
        'El cursor de paginación no es válido.',
        400,
      );

      [cursorFecha, cursorId] = partes;
      const fechaParseada = new Date(cursorFecha);

      exigir(
        Number.isFinite(fechaParseada.getTime()) &&
          /^[A-Za-z0-9_-]{1,150}$/.test(cursorId),
        'El cursor de paginación no es válido.',
        400,
      );
    }

    if (typeof this.almacen.listNotificaciones === 'function') {
      return this.almacen.listNotificaciones(
        uid,
        cursorFecha ? `${cursorFecha}|${cursorId}` : undefined,
        limite,
      );
    }

    // Respaldo para almacenes que solo implementen list()
    const todos = await this.almacen.list(
      'notificaciones',
      'uid',
      uid,
    );

    const ordenados = [...todos.datos].sort((a, b) => {
      const cmpFecha = String(b.creada || '').localeCompare(
        String(a.creada || ''),
      );
      if (cmpFecha !== 0) return cmpFecha;
      return String(b.id || '').localeCompare(String(a.id || ''));
    });

    const filtradosCursor = cursorFecha
      ? ordenados.filter(
          (item) =>
            item.creada < cursorFecha ||
            (item.creada === cursorFecha && item.id < cursorId),
        )
      : ordenados;

    const datos = filtradosCursor.slice(0, limite);
    const ultimo = datos.at(-1);

    return {
      datos,
      siguienteCursor:
        datos.length === limite && ultimo
          ? `${ultimo.creada}|${ultimo.id}`
          : null,
    };
  }

  async marcarNotificacionLeida(uid, idNotificacion) {
    await this.perfil(uid);

    return this.almacen.atomic(async (transaccion) => {
      const notificacion = await transaccion.get(
        `notificaciones/${idNotificacion}`,
      );

      exigir(
        notificacion && notificacion.uid === uid,
        'La notificación no existe.',
        404,
      );

      if (notificacion.leida === true && notificacion.fechaLectura) {
        return {
          correcto: true,
          datos: notificacion,
        };
      }

      const actualizada = {
        ...notificacion,
        leida: true,
        fechaLectura:
          notificacion.fechaLectura ||
          this.reloj().toISOString(),
      };

      transaccion.set(
        `notificaciones/${idNotificacion}`,
        actualizada,
      );

      return {
        correcto: true,
        datos: actualizada,
      };
    });
  }

  async duplicar(uid, identificador, datos = {}) {
    await this.perfil(uid);
    const configuracion = await this.configuracion();

    exigir(
      datos && typeof datos === 'object',
      'Faltan los datos para duplicar la solicitud.',
      400,
    );

    exigir(
      typeof datos.fechaServicio === 'string' &&
        datos.fechaServicio.trim().length > 0,
      'Selecciona una fecha y hora futuras para la nueva solicitud.',
      400,
    );

    let claveIdempotencia = null;
    if (
      datos.claveIdempotencia != null &&
      String(datos.claveIdempotencia).trim() !== ''
    ) {
      claveIdempotencia = String(datos.claveIdempotencia).trim();
      exigir(
        /^[A-Za-z0-9_-]{8,120}$/.test(claveIdempotencia),
        'La clave de idempotencia no es válida.',
        400,
      );
    }

    const ahora = this.reloj();
    const ahoraIso = ahora.toISOString();

    return this.almacen.atomic(async (transaccion) => {
      const solicitud = await transaccion.get(
        `solicitudes/${identificador}`,
      );

      exigir(
        solicitud,
        'La solicitud no existe.',
        404,
      );

      exigir(
        solicitud.solicitanteUid === uid,
        'Solo puedes duplicar tus propias solicitudes.',
        403,
      );

      if (claveIdempotencia) {
        const rutaIdemp = `idempotencia_solicitudes/${uid}_duplicar_${identificador}_${claveIdempotencia}`;
        const previo = await transaccion.get(rutaIdemp);

        if (previo && previo.solicitudId) {
          const existente = await transaccion.get(
            `solicitudes/${previo.solicitudId}`,
          );
          if (existente) {
            return existente;
          }
        }
      }

      // Toma únicamente los campos descriptivos editables, nunca campos internos
      const borrador = {
        titulo: datos.titulo ?? solicitud.titulo,
        descripcion: datos.descripcion ?? solicitud.descripcion,
        categoria: datos.categoria ?? solicitud.categoria,
        ciudad: datos.ciudad ?? solicitud.ciudad,
        sector: datos.sector ?? solicitud.sector,
        horario: datos.horario ?? solicitud.horario,
        montoCentavos: datos.montoCentavos ?? solicitud.montoCentavos,
        ubicacion: datos.ubicacion ?? solicitud.ubicacion,
        fechaServicio: datos.fechaServicio,
      };

      const campos = validarSolicitud(borrador, ahora, configuracion.categorias);
      const nuevoId = randomUUID();

      const nuevaSolicitud = {
        ...campos,
        id: nuevoId,
        solicitanteUid: uid,
        prestadorUid: null,
        estado: 'Publicada',
        creada: ahoraIso,
        version: 1,
        historial: conHistorial({}, {
          estado: 'Publicada',
          accion: 'publicar',
          por: 'solicitante',
          fecha: ahoraIso,
        }),
      };

      transaccion.set(
        `solicitudes/${nuevoId}`,
        nuevaSolicitud,
      );

      if (claveIdempotencia) {
        transaccion.set(
          `idempotencia_solicitudes/${uid}_duplicar_${identificador}_${claveIdempotencia}`,
          {
            uid,
            operacion: 'duplicar',
            solicitudOrigenId: identificador,
            claveIdempotencia,
            solicitudId: nuevoId,
            creada: ahoraIso,
          },
        );
      }

      return nuevaSolicitud;
    });
  }

  async calificar(uid, identificador, datos = {}) {
    const perfilAutor = await this.perfil(uid);

    exigir(
      datos && typeof datos === 'object',
      'Faltan los datos de la calificación.',
      400,
    );

    exigir(
      Number.isInteger(datos.estrellas) &&
        datos.estrellas >= 1 &&
        datos.estrellas <= 5,
      'Selecciona entre 1 y 5 estrellas.',
      400,
    );

    const comentario = texto(
      String(datos.comentario ?? ''),
      'Comentario',
      0,
      500,
    );

    const ahoraIso = this.reloj().toISOString();

    return this.almacen.atomic(async (transaccion) => {
      const solicitud = await transaccion.get(
        `solicitudes/${identificador}`,
      );

      exigir(
        solicitud,
        'La solicitud no existe.',
        404,
      );

      exigir(
        solicitud.estado === 'Completada',
        'El servicio debe estar completado antes de poder calificarlo.',
        409,
      );

      exigir(
        solicitud.solicitanteUid === uid,
        'Solo la persona solicitante puede calificar al prestador del servicio.',
        403,
      );

      const destino = solicitud.prestadorUid;

      exigir(
        typeof destino === 'string' && destino.trim().length > 0,
        'Este servicio no tiene un prestador asignado.',
        409,
      );

      const clave = `calificaciones/${identificador}_${uid}`;
      const anterior = await transaccion.get(clave);

      exigir(
        !anterior && !solicitud.calificadaPorSolicitante,
        'Ya calificaste este servicio. Solo se permite una calificación por solicitud.',
        409,
      );

      const receptor = await transaccion.get(
        `usuarios/${destino}`,
      );

      exigir(
        receptor,
        'El perfil del prestador no existe.',
        404,
      );

      const nombreCompleto = String(
        perfilAutor?.nombre || 'Solicitante',
      ).trim();
      const autorNombre =
        nombreCompleto.split(/\s+/)[0] || 'Solicitante';

      const calificacion = {
        id: `${identificador}_${uid}`,
        solicitudId: identificador,
        autorUid: uid,
        autorNombre,
        destinoUid: destino,
        estrellas: datos.estrellas,
        comentario,
        tituloSolicitud: solicitud.titulo ?? '',
        categoria: solicitud.categoria ?? '',
        creada: ahoraIso,
      };

      const cantidad =
        (receptor.totalCalificaciones ?? 0) + 1;

      const suma =
        (receptor.sumaCalificaciones ?? 0) +
        datos.estrellas;

      const promedio = Number((suma / cantidad).toFixed(2));

      transaccion.set(clave, calificacion);

      transaccion.set(`solicitudes/${identificador}`, {
        ...solicitud,
        calificadaPorSolicitante: true,
        calificacionSolicitante: {
          id: calificacion.id,
          estrellas: calificacion.estrellas,
          comentario: calificacion.comentario,
          creada: calificacion.creada,
        },
      });

      transaccion.set(`usuarios/${destino}`, {
        ...receptor,
        totalCalificaciones: cantidad,
        sumaCalificaciones: suma,
        promedio,
      });

      transaccion.set(`notificaciones/notif_${calificacion.id}_calificacion`, {
        id: `notif_${calificacion.id}_calificacion`,
        uid: destino,
        destinatarioUid: destino,
        solicitudId: identificador,
        tipo: 'calificacion_recibida',
        titulo: 'Recibiste una calificación',
        mensaje: `${autorNombre} te calificó con ${datos.estrellas} estrellas.`,
        leida: false,
        fechaLectura: null,
        creada: ahoraIso,
      });
      return calificacion;
    });
  }

  async listarCalificacionesPerfil(
    uidConsulta,
    destinoUid,
    filtros = {},
  ) {
    await this.perfil(uidConsulta);

    const receptor = await this.almacen.get(
      `usuarios/${destinoUid}`,
    );

    exigir(
      receptor && !estaSuspendido(receptor, this.reloj()),
      'El perfil del prestador no está disponible.',
      404,
    );

    const limite =
      filtros.limite != null ? Number(filtros.limite) : 10;

    exigir(
      Number.isInteger(limite) && limite >= 1 && limite <= 50,
      'El límite de paginación debe estar entre 1 y 50.',
      400,
    );

    let cursor = null;
    if (
      filtros.cursor != null &&
      String(filtros.cursor).trim() !== ''
    ) {
      cursor = String(filtros.cursor).trim();
      const partes = cursor.split('|');
      exigir(
        partes.length === 2 && partes[1].length > 0,
        'El cursor de paginación no es válido.',
        400,
      );
    }

    let pagina;
    if (typeof this.almacen.listCalificaciones === 'function') {
      pagina = await this.almacen.listCalificaciones(
        destinoUid,
        cursor,
        limite,
      );
    } else {
      const lista = await this.almacen.list(
        'calificaciones',
        'destinoUid',
        destinoUid,
      );
      const ordenadas = [...lista.datos].sort((a, b) => {
        const cmpFecha = String(b.creada || '').localeCompare(
          String(a.creada || ''),
        );
        if (cmpFecha !== 0) return cmpFecha;
        return String(b.id || '').localeCompare(String(a.id || ''));
      });

      let filtradas = ordenadas;
      if (cursor) {
        const [cursorFecha, cursorId] = cursor.split('|');
        filtradas = ordenadas.filter(
          (item) =>
            String(item.creada || '') < cursorFecha ||
            (String(item.creada || '') === cursorFecha &&
              String(item.id || '') < cursorId),
        );
      }

      const recorte = filtradas.slice(0, limite);
      const ultimo = recorte.at(-1);
      pagina = {
        datos: recorte,
        siguienteCursor:
          filtradas.length > limite &&
          recorte.length === limite &&
          ultimo
            ? `${ultimo.creada || ''}|${ultimo.id}`
            : null,
      };
    }

    // Expone únicamente campos públicos; nunca expone teléfonos, correos ni UIDs privados
    const resenasPublicas = pagina.datos.map((item) => ({
      id: item.id,
      solicitudId: item.solicitudId,
      autorNombre: item.autorNombre || 'Solicitante',
      estrellas: item.estrellas,
      comentario: item.comentario ?? '',
      tituloSolicitud: item.tituloSolicitud ?? '',
      categoria: item.categoria ?? '',
      creada: item.creada ?? null,
    }));

    return {
      promedio: receptor.promedio ?? null,
      totalCalificaciones: receptor.totalCalificaciones ?? 0,
      datos: resenasPublicas,
      siguienteCursor: pagina.siguienteCursor ?? null,
    };
  }

  async eliminarCuenta(uid, { eliminarUsuarioAuth } = {}) {
    exigir(
      typeof uid === 'string' && uid.trim().length > 0,
      'Inicia sesión para continuar.',
      401,
    );

    const perfilExistente = await this.almacen.get(
      `usuarios/${uid}`,
    );

    exigir(
      perfilExistente,
      'La cuenta ya no tiene un perfil activo.',
      404,
    );

    const estadosActivos = new Set([
      'Publicada',
      'Aceptada',
      'En Proceso',
    ]);

    const [comoSolicitante, comoPrestador] = await Promise.all([
      typeof this.almacen.listSolicitudes === 'function'
        ? this.almacen.listSolicitudes({
            campoPropietario: 'solicitanteUid',
            uid,
            limite: 200,
          })
        : this.almacen.list('solicitudes', 'solicitanteUid', uid),
      typeof this.almacen.listSolicitudes === 'function'
        ? this.almacen.listSolicitudes({
            campoPropietario: 'prestadorUid',
            uid,
            limite: 200,
          })
        : this.almacen.list('solicitudes', 'prestadorUid', uid),
    ]);

    const activasSolicitante = comoSolicitante.datos.filter((s) =>
      estadosActivos.has(s.estado),
    );
    const activasPrestador = comoPrestador.datos.filter((s) =>
      estadosActivos.has(s.estado),
    );
    const totalActivas =
      activasSolicitante.length + activasPrestador.length;

    exigir(
      totalActivas === 0,
      `No puedes eliminar tu cuenta porque tienes ${totalActivas} servicio(s) activo(s) (en estado Publicada, Aceptada o En Proceso). Cancela tus solicitudes publicadas o finaliza los servicios en curso antes de eliminar tu cuenta.`,
      409,
    );

    // 1. Anonimiza el nombre del autor en las reseñas emitidas por esta cuenta para conservar la integridad histórica del prestador sin exponer datos personales
    const calificacionesEmitidas = await this.almacen.list(
      'calificaciones',
      'autorUid',
      uid,
    );

    for (const cal of calificacionesEmitidas.datos) {
      await this.almacen.set(`calificaciones/${cal.id}`, {
        ...cal,
        autorNombre: 'Usuario eliminado',
      });
    }

    // 2. Elimina las notificaciones y tokens de dispositivos asociados al UID
    const [notificacionesUsuario, dispositivosUsuario] =
      await Promise.all([
        this.almacen.list('notificaciones', 'uid', uid),
        this.almacen.list('dispositivos', 'uid', uid),
      ]);

    if (typeof this.almacen.delete === 'function') {
      for (const notif of notificacionesUsuario.datos) {
        await this.almacen.delete(`notificaciones/${notif.id}`);
      }
      for (const disp of dispositivosUsuario.datos) {
        if (disp.id) {
          await this.almacen.delete(`dispositivos/${disp.id}`);
        }
      }
      // 3. Elimina los datos personales del perfil en Firestore
      await this.almacen.delete(`usuarios/${uid}`);
    }

    // 4. Limpia el resto de datos relacionados (reportes, bloqueos, fotos de cédula, etc.)
    await this.limpiarDatosDeUsuario(uid);

    // 5. Elimina la cuenta en Firebase Authentication usando el UID del token validado
    if (typeof eliminarUsuarioAuth === 'function') {
      await eliminarUsuarioAuth(uid);
    }

    return {
      correcto: true,
      mensaje: 'Tu cuenta y tus datos personales fueron eliminados.',
    };
  }

  // ---------------------------------------------------------------------------
  // Administración
  // ---------------------------------------------------------------------------

  /** Recorre todas las páginas de una consulta por igualdad. */
  async listarTodo(coleccion, campo, valor) {
    const resultados = [];
    let cursor;

    for (let pagina = 0; pagina < 100; pagina += 1) {
      const respuesta = await this.almacen.list(
        coleccion,
        campo,
        valor,
        cursor,
      );

      resultados.push(...(respuesta.datos || []));
      cursor = respuesta.siguienteCursor;

      if (!cursor) break;
    }

    return resultados;
  }

  /** Guarda en `acciones_admin` quién hizo qué, para el historial. */
  async registrarAccionAdmin(
    admin,
    accion,
    objetivoTipo,
    objetivoId,
    detalle = {},
  ) {
    const id = randomUUID();

    await this.almacen.set(`acciones_admin/${id}`, {
      id,
      adminUid: admin.uid,
      adminCorreo: admin.correo ?? null,
      accion,
      objetivoTipo,
      objetivoId,
      detalle,
      creada: this.reloj().toISOString(),
    });
  }

  /** Crea una notificación; el push sale solo (ver notificador_push.js). */
  async notificar(uid, tipo, titulo, mensaje, extra = {}) {
    const id = `notif_${randomUUID()}`;
    await this.almacen.set(`notificaciones/${id}`, {
      id,
      uid,
      destinatarioUid: uid,
      tipo,
      titulo,
      mensaje,
      leida: false,
      fechaLectura: null,
      creada: new Date().toISOString(),
      ...extra,
    });
  }

  /** Avisa a los prestadores de la misma ciudad y categoría. */
  async notificarPrestadoresZona(solicitud) {
    const usuarios = await this.listarTodo('usuarios', 'ciudad', solicitud.ciudad);
    const destinatarios = usuarios
      .filter(
        (u) =>
          u.id !== solicitud.solicitanteUid &&
          u.rol === 'prestador' &&
          (esProveedorAprobado(u) || u.esAdmin === true) &&
          !estaSuspendido(u, this.reloj()) &&
          (!Array.isArray(u.categorias) ||
            u.categorias.length === 0 ||
            u.categorias.includes(solicitud.categoria)),
      )
      .slice(0, 200);

    for (const u of destinatarios) {
      await this.notificar(
        u.id,
        'nueva_solicitud_zona',
        'Nueva solicitud cerca de ti',
        `${solicitud.titulo} · ${solicitud.categoria}`,
        { solicitudId: solicitud.id },
      );
    }
  }
  /** Crea un aviso del equipo de Helpi en las notificaciones del usuario. */
  crearAvisoAdmin(uid, titulo, mensaje) {
    const id = `aviso_admin_${randomUUID()}`;

    return {
      ruta: `notificaciones/${id}`,
      datos: {
        id,
        uid,
        destinatarioUid: uid,
        solicitudId: null,
        servicioTitulo: null,
        tipo: 'aviso_admin',
        titulo,
        mensaje,
        leida: false,
        fechaLectura: null,
        creada: this.reloj().toISOString(),
      },
    };
  }

  /**
   * Suspende una cuenta. `dias` entre 1 y 365 = suspensión temporal;
   * `dias` nulo = suspensión indefinida hasta que un administrador la reactive.
   */
  async suspenderUsuarioAdmin(admin, uid, datos = {}) {
    exigir(
      uid !== admin.uid,
      'No puedes suspender tu propia cuenta.',
      409,
    );

    const dias = datos.dias ?? null;

    exigir(
      dias === null ||
        (Number.isInteger(dias) && dias >= 1 && dias <= 365),
      'La suspensión temporal debe durar entre 1 y 365 días.',
    );

    const motivo =
      datos.motivo == null || String(datos.motivo).trim() === ''
        ? null
        : texto(datos.motivo, 'Motivo', 3, 300);

    const ahora = this.reloj();
    const hasta = dias
      ? new Date(ahora.getTime() + dias * MILISEGUNDOS_POR_DIA).toISOString()
      : null;

    const perfil = await this.almacen.atomic(async (transaccion) => {
      const actual = await transaccion.get(`usuarios/${uid}`);

      exigir(actual, 'El usuario no existe.', 404);

      transaccion.set(`usuarios/${uid}`, {
        ...actual,
        suspendido: true,
        suspendidoHasta: hasta,
        motivoSuspension: motivo,
        suspendidoPor: admin.uid,
        suspendidoEn: ahora.toISOString(),
      });

      return actual;
    });

    await this.registrarAccionAdmin(
      admin,
      dias ? 'suspension_temporal' : 'suspension_indefinida',
      'usuario',
      uid,
      { nombre: perfil.nombre ?? null, dias, motivo, hasta },
    );

    await this.notificar(
      uid,
      'cuenta_suspendida',
      'Cuenta suspendida',
      motivo
        ? `Tu cuenta fue suspendida. Motivo: ${motivo}`
        : 'Tu cuenta fue suspendida.',
    );
    return {
      correcto: true,
      suspendido: true,
      suspendidoHasta: hasta,
      motivoSuspension: motivo,
    };
  }

  async reactivarUsuarioAdmin(admin, uid) {
    const ahoraIso = this.reloj().toISOString();

    const perfil = await this.almacen.atomic(async (transaccion) => {
      const actual = await transaccion.get(`usuarios/${uid}`);

      exigir(actual, 'El usuario no existe.', 404);

      transaccion.set(`usuarios/${uid}`, {
        ...actual,
        suspendido: false,
        suspendidoHasta: null,
        motivoSuspension: null,
        reactivadoPor: admin.uid,
        reactivadoEn: ahoraIso,
      });

      return actual;
    });

    await this.registrarAccionAdmin(admin, 'reactivacion', 'usuario', uid, {
      nombre: perfil.nombre ?? null,
    });

    await this.notificar(
      uid,
      'cuenta_reactivada',
      'Cuenta reactivada',
      'Ya puedes volver a usar Helpi.',
    );
    return { correcto: true, suspendido: false };
  }

  /**
   * Si la suspensión temporal ya venció, la quita del perfil.
   * Devuelve true cuando hubo que actualizar el documento.
   */
  async levantarSuspensionVencida(uid) {
    return this.almacen.atomic(async (transaccion) => {
      const actual = await transaccion.get(`usuarios/${uid}`);

      if (
        !actual ||
        actual.suspendido !== true ||
        estaSuspendido(actual, this.reloj())
      ) {
        return false;
      }

      transaccion.set(`usuarios/${uid}`, {
        ...actual,
        suspendido: false,
        suspendidoHasta: null,
        motivoSuspension: null,
      });

      return true;
    });
  }

  /**
   * Envía una alerta del administrador al usuario. `titulo` es opcional
   * (por ejemplo, el nombre de la alerta elegida en la lista del panel).
   */
  async enviarAvisoAdmin(admin, uid, datos = {}) {
    const mensaje = texto(datos.mensaje, 'Mensaje', 5, 500);
    const titulo =
      datos.titulo == null || String(datos.titulo).trim() === ''
        ? 'Aviso del equipo de Helpi'
        : texto(datos.titulo, 'Título', 3, 80);

    const perfil = await this.almacen.get(`usuarios/${uid}`);
    exigir(perfil, 'El usuario no existe.', 404);

    const aviso = this.crearAvisoAdmin(uid, titulo, mensaje);

    await this.almacen.set(aviso.ruta, aviso.datos);

    await this.registrarAccionAdmin(admin, 'aviso_enviado', 'usuario', uid, {
      nombre: perfil.nombre ?? null,
      titulo,
      mensaje,
    });

    return { correcto: true };
  }

  /** Cantidad de notificaciones sin leer (para el número de la campanita). */
  async contarNotificacionesSinLeer(uid) {
    const notificaciones = await this.listarTodo('notificaciones', 'uid', uid);

    return {
      total: notificaciones.filter((n) => n.leida !== true).length,
    };
  }

  /**
   * Alertas del administrador que el usuario todavía no ha leído,
   * de la más antigua a la más reciente. La app las muestra en una
   * ventana flotante al abrirse.
   */
  async avisosAdminPendientes(uid) {
    const notificaciones = await this.listarTodo('notificaciones', 'uid', uid);

    const datos = notificaciones
      .filter((n) => n.tipo === 'aviso_admin' && n.leida !== true)
      .sort((a, b) => String(a.creada || '').localeCompare(String(b.creada || '')))
      .slice(0, 20);

    return { datos };
  }

  /** Marca un reporte como resuelto o descartado y descuenta el reporte activo. */
  async atenderReporteAdmin(admin, idReporte, datos = {}) {
    const estado = datos.estado;

    exigir(
      ESTADOS_REPORTE_ATENDIDO.has(estado),
      'El estado del reporte debe ser "resuelto" o "descartado".',
    );

    const nota =
      datos.nota == null || String(datos.nota).trim() === ''
        ? null
        : texto(datos.nota, 'Nota', 3, 300);

    const ahoraIso = this.reloj().toISOString();

    const reporte = await this.almacen.atomic(async (transaccion) => {
      const actual = await transaccion.get(`reportes/${idReporte}`);

      exigir(actual, 'El reporte no existe.', 404);
      exigir(
        actual.estado === 'abierto',
        'Este reporte ya fue atendido.',
        409,
      );

      const destino = actual.destinoUid
        ? await transaccion.get(`usuarios/${actual.destinoUid}`)
        : null;

      transaccion.set(`reportes/${idReporte}`, {
        ...actual,
        estado,
        nota,
        atendidoPor: admin.uid,
        atendidoEn: ahoraIso,
      });

      if (destino) {
        transaccion.set(`usuarios/${actual.destinoUid}`, {
          ...destino,
          reportesActivos: Math.max(0, (destino.reportesActivos ?? 0) - 1),
        });
      }

      return actual;
    });

    await this.registrarAccionAdmin(
      admin,
      estado === 'resuelto' ? 'reporte_resuelto' : 'reporte_descartado',
      'reporte',
      idReporte,
      { destinoUid: reporte.destinoUid ?? null, motivo: reporte.motivo, nota },
    );

    if (reporte.autorUid) {
      await this.notificar(
        reporte.autorUid,
        'reporte_atendido',
        estado === 'resuelto' ? 'Tu reporte fue resuelto' : 'Tu reporte fue revisado',
        estado === 'resuelto'
          ? 'Gracias por avisarnos, tomamos acción sobre tu reporte.'
          : 'Revisamos tu reporte y no encontramos una infracción.',
      );
    }
    return { correcto: true, estado };
  }

  /**
   * Elimina una solicitud de la base de datos por completo, junto con sus
   * calificaciones (descontándolas del promedio del usuario calificado),
   * sus notificaciones y sus registros de idempotencia.
   */
  async eliminarSolicitudAdmin(admin, identificador, datos = {}) {
    const solicitud = await this.almacen.get(`solicitudes/${identificador}`);

    exigir(solicitud, 'La solicitud no existe.', 404);
    exigir(
      !solicitud.pagoId,
      'Resuelve el pago antes de eliminar la solicitud.',
      409,
    );

    const motivo =
      datos.motivo == null || String(datos.motivo).trim() === ''
        ? null
        : texto(datos.motivo, 'Motivo', 3, 300);

    // Si había una comisión retenida, se devuelve al prestador antes de borrar.
    await this.liberarComisionSiCorresponde(
      identificador,
      'un administrador eliminó la solicitud.',
    );

    const { calificaciones } = await this.borrarSolicitudCompleta(identificador);

    // 4. Avisa a los participantes que la solicitud ya no existe.
    const titulo = solicitud.titulo || 'una solicitud';
    const participantes = [
      ...new Set(
        [solicitud.solicitanteUid, solicitud.prestadorUid].filter(Boolean),
      ),
    ];

    for (const uid of participantes) {
      const aviso = this.crearAvisoAdmin(
        uid,
        'Solicitud eliminada',
        `Un administrador eliminó "${titulo}".` +
          (motivo ? ` Motivo: ${motivo}` : ''),
      );
      await this.almacen.set(aviso.ruta, aviso.datos);
    }

    await this.registrarAccionAdmin(
      admin,
      'solicitud_eliminada',
      'solicitud',
      identificador,
      {
        titulo: solicitud.titulo ?? null,
        estado: solicitud.estado ?? null,
        motivo,
        calificacionesEliminadas: calificaciones.length,
      },
    );

    return { correcto: true };
  }


  /**
   * Borra una solicitud de la base de datos con todo lo que depende de ella:
   * calificaciones (descontándolas del promedio), notificaciones, registros
   * de idempotencia y "ocultas".
   */
  async borrarSolicitudCompleta(identificador) {
    // 1. Calificaciones: se descuentan del promedio del usuario calificado.
    const calificaciones = await this.listarTodo(
      'calificaciones',
      'solicitudId',
      identificador,
    );

    for (const calificacion of calificaciones) {
      const idCalificacion = calificacion.id;
      if (!idCalificacion) continue;

      await this.almacen.atomic(async (transaccion) => {
        const actual = await transaccion.get(
          `calificaciones/${idCalificacion}`,
        );
        if (!actual) return;

        const receptor = actual.destinoUid
          ? await transaccion.get(`usuarios/${actual.destinoUid}`)
          : null;

        if (receptor) {
          const total = Math.max(0, (receptor.totalCalificaciones ?? 0) - 1);
          const suma = Math.max(
            0,
            (receptor.sumaCalificaciones ?? 0) - (Number(actual.estrellas) || 0),
          );

          transaccion.set(`usuarios/${actual.destinoUid}`, {
            ...receptor,
            totalCalificaciones: total,
            sumaCalificaciones: suma,
            promedio: total > 0 ? Number((suma / total).toFixed(2)) : null,
          });
        }

        transaccion.delete(`calificaciones/${idCalificacion}`);
      });
    }

    // 2. Notificaciones y registros de idempotencia de la solicitud.
    for (const coleccion of [
      'notificaciones',
      'idempotencia_solicitudes',
      'ocultas',
    ]) {
      const documentos = await this.listarTodo(
        coleccion,
        'solicitudId',
        identificador,
      );

      for (const documento of documentos) {
        if (documento.id) {
          await this.almacen.delete(`${coleccion}/${documento.id}`);
        }
      }
    }

    // 3. La solicitud.
    await this.almacen.delete(`solicitudes/${identificador}`);

    return { calificaciones };
  }

  // ---------------------------------------------------------------------------
  // Configuración editable por el administrador (categorías y comisión)
  // ---------------------------------------------------------------------------

  /** Lee `configuracion/general` (con caché de 30 s) o usa los valores por defecto. */
  async configuracion() {
    const ahora = this.reloj().getTime();

    if (this._configuracion && this._configuracion.hasta > ahora) {
      return this._configuracion.valor;
    }

    let guardada = null;
    try {
      guardada = await this.almacen.get('configuracion/general');
    } catch (error) {
      guardada = null;
    }

    const lista = Array.isArray(guardada?.categorias)
      ? guardada.categorias.map((c) => String(c).trim()).filter(Boolean)
      : [];
    const porcentaje = Number(guardada?.comisionPorcentaje);

    const valor = {
      categorias: lista.length > 0 ? lista : [...categorias],
      comisionPorcentaje:
        Number.isFinite(porcentaje) && porcentaje >= 0 && porcentaje <= 50
          ? porcentaje
          : COMISION_PORCENTAJE,
    };

    this._configuracion = { valor, hasta: ahora + 30 * 1000 };
    return valor;
  }

  async actualizarConfiguracionAdmin(admin, datos = {}) {
    const actual = await this.configuracion();
    const nueva = { ...actual };
    const cambios = {};

    if (datos.categorias !== undefined) {
      exigir(
        Array.isArray(datos.categorias),
        'Las categorías deben ser una lista.',
      );

      const lista = [];
      for (const valor of datos.categorias) {
        const nombre = texto(valor, 'Categoría', 2, 40);
        exigir(
          !lista.some((c) => c.toLowerCase() === nombre.toLowerCase()),
          `La categoría "${nombre}" está repetida.`,
        );
        lista.push(nombre);
      }

      exigir(
        lista.length >= 1 && lista.length <= 20,
        'Debe haber entre 1 y 20 categorías.',
      );

      nueva.categorias = lista;
      cambios.categorias = lista;
    }

    if (datos.comisionPorcentaje !== undefined) {
      const porcentaje = Number(datos.comisionPorcentaje);
      exigir(
        Number.isFinite(porcentaje) && porcentaje >= 0 && porcentaje <= 50,
        'La comisión debe estar entre 0% y 50%.',
      );

      nueva.comisionPorcentaje = Math.round(porcentaje * 10) / 10;
      cambios.comisionPorcentaje = nueva.comisionPorcentaje;
    }

    exigir(Object.keys(cambios).length > 0, 'No hay cambios para guardar.');

    await this.almacen.set('configuracion/general', {
      ...nueva,
      actualizadaPor: admin.uid,
      actualizada: this.reloj().toISOString(),
    });

    this._configuracion = null;

    await this.registrarAccionAdmin(
      admin,
      'configuracion_actualizada',
      'configuracion',
      'general',
      cambios,
    );

    return nueva;
  }

  // ---------------------------------------------------------------------------
  // Verificación del teléfono por SMS
  // ---------------------------------------------------------------------------

  async enviarCodigoTelefono(uid) {
    exigir(this.sms, 'La verificación por SMS no está disponible en el servidor.', 503);

    const perfil = await this.perfil(uid);
    const telefono = String(perfil.telefono || '').trim();

    exigir(
      /^\+5939[0-9]{8}$/.test(telefono),
      'Primero registra un teléfono válido (+593 9XXXXXXXX) en tu perfil.',
    );
    exigir(
      !(perfil.telefonoVerificado === true && perfil.telefonoVerificadoNumero === telefono),
      'Tu teléfono ya está verificado.',
      409,
    );

    // Un envío por minuto como máximo.
    const control = await this.almacen.get(`verificaciones_telefono/${uid}`);
    const ahora = this.reloj();
    if (control?.ultimoEnvio) {
      const segundos = (ahora.getTime() - new Date(control.ultimoEnvio).getTime()) / 1000;
      exigir(
        segundos >= 60,
        `Espera ${Math.ceil(60 - segundos)} segundos para pedir otro código.`,
        429,
      );
    }

    await this.sms.iniciar(telefono);

    await this.almacen.set(`verificaciones_telefono/${uid}`, {
      uid,
      telefono,
      ultimoEnvio: ahora.toISOString(),
      envios: (control?.envios ?? 0) + 1,
    });

    return {
      enviado: true,
      telefono: telefonoOculto(telefono),
      modoPrueba: this.sms.modoPrueba === true,
    };
  }

  async verificarCodigoTelefono(uid, datos = {}) {
    exigir(this.sms, 'La verificación por SMS no está disponible en el servidor.', 503);

    const codigo = String(datos.codigo ?? '').trim();
    exigir(/^[0-9]{4,10}$/.test(codigo), 'Escribe el código que te llegó por SMS.');

    const perfil = await this.perfil(uid);
    const telefono = String(perfil.telefono || '').trim();
    const aprobado = await this.sms.comprobar(telefono, codigo);

    exigir(aprobado, 'El código es incorrecto o ya venció. Pide uno nuevo.');

    await this.almacen.atomic(async (t) => {
      const actual = await t.get(`usuarios/${uid}`);
      t.set(`usuarios/${uid}`, {
        ...actual,
        telefonoVerificado: true,
        telefonoVerificadoNumero: telefono,
        telefonoVerificadoEn: this.reloj().toISOString(),
      });
    });

    await this.almacen.delete(`verificaciones_telefono/${uid}`);

    return { correcto: true, telefonoVerificado: true };
  }

  // ---------------------------------------------------------------------------
  // Ayuda y soporte
  // ---------------------------------------------------------------------------

  /** El usuario envía un mensaje al equipo de soporte. */
  async crearTicketSoporte(uid, datos = {}) {
    const perfil = await this.almacen.get(`usuarios/${uid}`);
    exigir(perfil, 'Completa tu perfil antes de escribir a soporte.', 409);

    const tema = ['cuenta', 'pagos', 'servicio', 'seguridad', 'otro'].includes(datos.tema)
      ? datos.tema
      : 'otro';
    const asunto = texto(datos.asunto, 'Asunto', 3, 80);
    const mensaje = texto(datos.mensaje, 'Mensaje', 10, 1000);

    // Máximo 5 mensajes abiertos por persona, para evitar abusos.
    const abiertos = (await this.listarTodo('tickets_soporte', 'uid', uid)).filter(
      (t) => t.estado === 'abierto',
    );
    exigir(
      abiertos.length < 5,
      'Ya tienes 5 mensajes sin responder. Espera la respuesta del equipo.',
      429,
    );

    const id = randomUUID();
    const ticket = {
      id,
      uid,
      nombre: perfil.nombre ?? '',
      correo: perfil.correo ?? '',
      tema,
      asunto,
      mensaje,
      estado: 'abierto',
      respuesta: null,
      creada: this.reloj().toISOString(),
    };

    await this.almacen.set(`tickets_soporte/${id}`, ticket);

    this.avisarPorCorreo(
      process.env.SOPORTE_CORREO || null,
      `Nuevo mensaje de soporte: ${asunto}`,
      `<p><b>${escaparHtml(perfil.nombre ?? 'Usuario')}</b> (${escaparHtml(perfil.correo ?? '')}) escribió sobre <b>${tema}</b>:</p><p>${escaparHtml(mensaje)}</p>`,
    );

    return ticket;
  }

  async misTicketsSoporte(uid) {
    const datos = (await this.listarTodo('tickets_soporte', 'uid', uid)).sort((a, b) =>
      String(b.creada || '').localeCompare(String(a.creada || '')),
    );
    return { datos };
  }

  async listarTicketsSoporteAdmin(estado = 'abierto') {
    exigir(['abierto', 'atendido'].includes(estado), 'Estado no válido.');
    const datos = (await this.listarTodo('tickets_soporte', 'estado', estado)).sort(
      (a, b) => String(b.creada || '').localeCompare(String(a.creada || '')),
    );
    return { datos };
  }

  /** El administrador responde: el usuario recibe la respuesta como alerta. */
  async responderTicketSoporteAdmin(admin, id, datos = {}) {
    const respuesta = texto(datos.respuesta, 'Respuesta', 5, 1000);
    const ahoraIso = this.reloj().toISOString();

    const ticket = await this.almacen.atomic(async (t) => {
      const actual = await t.get(`tickets_soporte/${id}`);
      exigir(actual, 'El mensaje no existe.', 404);
      exigir(actual.estado === 'abierto', 'Este mensaje ya fue respondido.', 409);

      t.set(`tickets_soporte/${id}`, {
        ...actual,
        estado: 'atendido',
        respuesta,
        atendidoPor: admin.uid,
        atendidoEn: ahoraIso,
      });
      return actual;
    });

    const aviso = this.crearAvisoAdmin(
      ticket.uid,
      `Respuesta de soporte: ${ticket.asunto}`,
      respuesta,
    );
    await this.almacen.set(aviso.ruta, aviso.datos);

    this.avisarPorCorreo(
      ticket.correo,
      `Respuesta a tu mensaje: ${ticket.asunto}`,
      `<p>Hola ${escaparHtml(ticket.nombre || '')},</p><p>${escaparHtml(respuesta)}</p><p>— Equipo de Helpi</p>`,
    );

    await this.registrarAccionAdmin(admin, 'ticket_atendido', 'soporte', id, {
      nombre: ticket.nombre ?? null,
      asunto: ticket.asunto,
    });

    return { correcto: true };
  }

  // ---------------------------------------------------------------------------
  // Billetera
  // ---------------------------------------------------------------------------

  /**
   * Escribe en la transacción el nuevo saldo y el movimiento.
   * `disponible`, `retenido` y `comisiones` son variaciones en centavos.
   */
  registrarMovimientoBilletera(transaccion, billetera, cambio) {
    const nuevoDisponible =
      (billetera.disponibleCentavos ?? 0) + (cambio.disponible ?? 0);
    const nuevoRetenido = Math.max(
      0,
      (billetera.retenidoCentavos ?? 0) + (cambio.retenido ?? 0),
    );

    const actualizada = {
      ...billetera,
      disponibleCentavos: nuevoDisponible,
      retenidoCentavos: nuevoRetenido,
      totalRecargadoCentavos:
        (billetera.totalRecargadoCentavos ?? 0) + (cambio.recargado ?? 0),
      totalComisionesCentavos:
        (billetera.totalComisionesCentavos ?? 0) + (cambio.comisiones ?? 0),
      actualizada: cambio.ahoraIso,
    };

    const id = cambio.idMovimiento ?? randomUUID();

    transaccion.set(`billeteras/${billetera.uid}`, actualizada);
    transaccion.set(`movimientos_billetera/${id}`, {
      id,
      uid: billetera.uid,
      tipo: cambio.tipo,
      montoCentavos: cambio.montoCentavos,
      descripcion: cambio.descripcion,
      solicitudId: cambio.solicitud?.id ?? null,
      servicioTitulo: cambio.solicitud?.titulo ?? null,
      disponibleDespuesCentavos: nuevoDisponible,
      retenidoDespuesCentavos: nuevoRetenido,
      // Datos para el comprobante.
      referencia: cambio.referencia ?? id,
      autorizacion: cambio.autorizacion ?? null,
      medioPago: cambio.medioPago ?? null,
      creada: cambio.ahoraIso,
    });

    return actualizada;
  }

  /**
   * Devuelve al prestador la comisión retenida de una solicitud que se
   * cancela o elimina por fuera del flujo normal (administrador, cuentas
   * eliminadas). No hace nada si no hay retención pendiente.
   */
  async liberarComisionSiCorresponde(identificador, razon) {
    return this.almacen.atomic(async (transaccion) => {
      const solicitud = await transaccion.get(`solicitudes/${identificador}`);

      if (
        !solicitud ||
        solicitud.comisionEstado !== 'retenida' ||
        !solicitud.comisionPrestadorUid ||
        !(solicitud.comisionRetenidaCentavos > 0)
      ) {
        return false;
      }

      const billetera =
        (await transaccion.get(
          `billeteras/${solicitud.comisionPrestadorUid}`,
        )) ?? billeteraVacia(solicitud.comisionPrestadorUid);
      const ahoraIso = this.reloj().toISOString();
      const retenido = solicitud.comisionRetenidaCentavos;

      this.registrarMovimientoBilletera(transaccion, billetera, {
        tipo: 'retencion_liberada',
        disponible: retenido,
        retenido: -retenido,
        montoCentavos: retenido,
        solicitud,
        descripcion: `Devolución de lo retenido: ${razon}`,
        ahoraIso,
      });

      transaccion.set(`solicitudes/${identificador}`, {
        ...solicitud,
        comisionEstado: 'liberada',
      });

      return true;
    });
  }

  /** Saldo, últimos movimientos y recargas pendientes del usuario. */
  async obtenerBilletera(uid) {
    const billetera =
      (await this.almacen.get(`billeteras/${uid}`)) ?? billeteraVacia(uid);

    const movimientos = (await this.listarTodo('movimientos_billetera', 'uid', uid))
      .sort((a, b) => String(b.creada || '').localeCompare(String(a.creada || '')))
      .slice(0, 50);

    const recargas = await this.listarTodo('recargas', 'uid', uid);

    return {
      disponibleCentavos: billetera.disponibleCentavos ?? 0,
      retenidoCentavos: billetera.retenidoCentavos ?? 0,
      totalRecargadoCentavos: billetera.totalRecargadoCentavos ?? 0,
      totalComisionesCentavos: billetera.totalComisionesCentavos ?? 0,
      comisionPorcentaje: (await this.configuracion()).comisionPorcentaje,
      recargaMinimaCentavos: RECARGA_MINIMA_CENTAVOS,
      recargaMaximaCentavos: RECARGA_MAXIMA_CENTAVOS,
      recargasPendientes: recargas.filter((r) => r.estado === 'pendiente').length,
      movimientos,
    };
  }

  /**
   * Prepara un cobro en Payphone para recargar saldo y devuelve el enlace
   * del formulario de pago. El saldo se acredita solo cuando Payphone
   * confirma el pago (ver confirmarRecargaPayphone), nunca antes.
   */
  async crearRecarga(
    uid,
    montoCentavos,
    pasarela,
    { appUrl, servidorUrl, correo } = {},
  ) {
    exigir(
      pasarela,
      'Los pagos no están configurados en el servidor. Pon PAGOS_MODO=prueba en el .env para usar tarjetas de prueba, o configura PAYPHONE_TOKEN y PAYPHONE_STORE_ID.',
      503,
    );
    exigir(
      Number.isInteger(montoCentavos) &&
        montoCentavos >= RECARGA_MINIMA_CENTAVOS &&
        montoCentavos <= RECARGA_MAXIMA_CENTAVOS,
      `La recarga debe ser entre ${dolares(RECARGA_MINIMA_CENTAVOS)} y ${dolares(RECARGA_MAXIMA_CENTAVOS)}.`,
    );

    await this.perfil(uid);

    const app = String(appUrl || 'http://localhost:5000').replace(/\/+$/, '');
    const servidor = String(servidorUrl || 'http://localhost:3000').replace(/\/+$/, '');

    // Identificador único y corto para Payphone (clientTransactionId).
    const id = `HLP${Date.now().toString(36)}${randomUUID().slice(0, 6)}`.toUpperCase();

    const pago = await pasarela.preparar({
      clientTransactionId: id,
      montoCentavos,
      // Payphone vuelve al servidor, que confirma el pago de inmediato
      // (Payphone lo revierte si no se confirma en 5 minutos).
      responseUrl: `${servidor}/api/payphone/respuesta`,
      cancellationUrl: `${app}/?recarga=cancelada`,
      referencia: 'Recarga de saldo Helpi',
      correo: correo ?? null,
    });

    exigir(pago?.url, 'La pasarela de pago no devolvió el enlace de pago.', 502);

    await this.almacen.set(`recargas/${id}`, {
      id,
      uid,
      montoCentavos,
      pasarela: pasarela.modo ?? 'payphone',
      paymentId: pago.paymentId ?? null,
      estado: 'pendiente',
      creada: this.reloj().toISOString(),
    });

    return { id, url: pago.url, urlApp: pago.urlApp ?? null };
  }

  /**
   * Payphone redirige aquí después del pago con `id` (transacción) y
   * `clientTransactionId`. Se confirma con Payphone y, si está aprobado,
   * se acredita el saldo. Es idempotente: recargar la página no suma dos veces.
   */
  async confirmarRecargaPayphone(idTransaccion, clientTransactionId, pasarela) {
    const id = String(clientTransactionId || '').trim();
    const transaccion = Number(idTransaccion);

    if (!pasarela || !id || !Number.isInteger(transaccion) || transaccion <= 0) {
      return { acreditada: false, motivo: 'datos_invalidos' };
    }

    const recarga = await this.almacen.get(`recargas/${id}`);
    if (!recarga) return { acreditada: false, motivo: 'no_existe' };
    if (recarga.estado === 'acreditada') {
      return { acreditada: false, motivo: 'ya_acreditada' };
    }

    const respuesta = await pasarela.confirmar(transaccion, id);
    const aprobada =
      respuesta?.statusCode === 3 &&
      respuesta?.transactionStatus === 'Approved' &&
      String(respuesta?.clientTransactionId) === id;

    if (!aprobada) {
      await this.almacen.set(`recargas/${id}`, {
        ...recarga,
        estado: 'rechazada',
        transaccionPayphone: transaccion,
        mensajePayphone: respuesta?.message ?? respuesta?.transactionStatus ?? null,
      });
      return { acreditada: false, motivo: 'no_aprobada' };
    }

    const monto = Number(respuesta.amount);
    exigir(
      Number.isInteger(monto) && monto > 0,
      'Payphone devolvió un monto no válido.',
      502,
    );

    return this.almacen.atomic(async (t) => {
      const actual = await t.get(`recargas/${id}`);
      if (actual?.estado === 'acreditada') {
        return { acreditada: false, motivo: 'ya_acreditada' };
      }

      const billetera =
        (await t.get(`billeteras/${recarga.uid}`)) ?? billeteraVacia(recarga.uid);
      const ahoraIso = this.reloj().toISOString();

      this.registrarMovimientoBilletera(t, billetera, {
        tipo: 'recarga',
        idMovimiento: `recarga_${id}`,
        referencia: id,
        autorizacion: respuesta.authorizationCode ?? null,
        medioPago: respuesta.cardBrand
          ? `${respuesta.cardBrand} •••• ${respuesta.lastDigits ?? ''}`.trim()
          : (pasarela.nombre ?? 'Payphone'),
        disponible: monto,
        recargado: monto,
        montoCentavos: monto,
        descripcion: `Recarga de saldo con ${pasarela.nombre ?? 'Payphone'}${
          respuesta.cardBrand ? ` (${respuesta.cardBrand} ${respuesta.lastDigits ?? ''})`.replace(' )', ')') : ''
        }`,
        ahoraIso,
      });

      t.set(`recargas/${id}`, {
        ...(actual ?? recarga),
        estado: 'acreditada',
        montoPagadoCentavos: monto,
        transaccionPayphone: transaccion,
        autorizacion: respuesta.authorizationCode ?? null,
        acreditadaEn: ahoraIso,
      });

      return { acreditada: true, montoCentavos: monto };
    }).then((resultado) => {
      if (resultado.acreditada) {
        this.correoAUsuario(
          recarga.uid,
          'Comprobante de recarga',
          `<p>Recargaste <b>${dolares(monto)}</b> a tu saldo de Helpi.</p>` +
            `<p>N.º de comprobante: ${id}<br>Autorización: ${respuesta.authorizationCode ?? '—'}<br>` +
            `Medio de pago: ${respuesta.cardBrand ?? pasarela.nombre ?? 'Payphone'} ${respuesta.lastDigits ?? ''}</p>`,
        );
      }
      return resultado;
    });
  }

  /**
   * Marca como vencidas las recargas que quedaron sin pagar (el formulario de
   * Payphone vence a los 10 minutos) y devuelve el saldo al día.
   */
  async sincronizarRecargas(uid) {
    const limite = this.reloj().getTime() - 20 * 60 * 1000;

    for (const recarga of await this.listarTodo('recargas', 'uid', uid)) {
      if (
        recarga.estado === 'pendiente' &&
        new Date(recarga.creada).getTime() < limite
      ) {
        await this.almacen.set(`recargas/${recarga.id}`, {
          ...recarga,
          estado: 'vencida',
        });
      }
    }

    return this.obtenerBilletera(uid);
  }

  /** El administrador suma o resta saldo (cortesía, corrección, pruebas). */
  async ajustarSaldoAdmin(admin, uid, datos = {}) {
    const monto = datos.montoCentavos;

    exigir(
      Number.isInteger(monto) && monto !== 0 && Math.abs(monto) <= 100000,
      'Indica un monto distinto de 0 y de hasta USD 1000.00.',
    );

    const motivo = texto(datos.motivo, 'Motivo', 3, 200);
    const perfil = await this.almacen.get(`usuarios/${uid}`);
    exigir(perfil, 'El usuario no existe.', 404);

    const resultado = await this.almacen.atomic(async (transaccion) => {
      const billetera =
        (await transaccion.get(`billeteras/${uid}`)) ?? billeteraVacia(uid);

      exigir(
        (billetera.disponibleCentavos ?? 0) + monto >= 0,
        'El saldo disponible no puede quedar negativo.',
        409,
      );

      return this.registrarMovimientoBilletera(transaccion, billetera, {
        tipo: 'ajuste_admin',
        disponible: monto,
        montoCentavos: monto,
        descripcion: `Ajuste del administrador: ${motivo}`,
        ahoraIso: this.reloj().toISOString(),
      });
    });

    await this.registrarAccionAdmin(admin, 'saldo_ajustado', 'usuario', uid, {
      nombre: perfil.nombre ?? null,
      montoCentavos: monto,
      motivo,
    });

    return {
      correcto: true,
      disponibleCentavos: resultado.disponibleCentavos,
    };
  }

  /** El administrador retira una solicitud (queda Cancelada) y devuelve lo retenido. */
  async retirarSolicitudAdmin(admin, identificador) {
    const solicitud = await this.almacen.atomic(async (transaccion) => {
      const actual = await transaccion.get(`solicitudes/${identificador}`);

      exigir(actual, 'La solicitud no existe.', 404);
      exigir(
        !actual.pagoId,
        'Resuelve el pago antes de retirar la solicitud.',
        409,
      );

      transaccion.set(`solicitudes/${identificador}`, {
        ...actual,
        estado: 'Cancelada',
        retiradaPorAdmin: true,
        historial: conHistorial(actual, {
          estado: 'Cancelada',
          accion: 'retirar',
          por: 'administrador',
          fecha: this.reloj().toISOString(),
          motivo: 'Retirada por un administrador',
        }),
      });

      return actual;
    });

    await this.liberarComisionSiCorresponde(
      identificador,
      'un administrador retiró la solicitud.',
    );

    await this.registrarAccionAdmin(admin, 'solicitud_retirada', 'solicitud', identificador, {
      titulo: solicitud.titulo ?? null,
    });

    return { correcto: true };
  }

  // ---------------------------------------------------------------------------
  // Eliminación de usuarios en cascada
  // ---------------------------------------------------------------------------

  /**
   * Borra o desvincula TODO lo relacionado con un usuario. Funciona aunque su
   * documento en `usuarios` ya se haya borrado a mano (limpia lo que quedó).
   *
   * - Solicitudes que publicó: las Publicadas se borran; las Aceptadas o
   *   En Proceso se cancelan (y se avisa al prestador); las terminadas se
   *   conservan como historial del prestador.
   * - Servicios que atendía como prestador: los activos vuelven a Publicada
   *   (y se avisa al solicitante); los terminados se conservan.
   * - Reseñas que escribió: quedan como "Usuario eliminado" para no alterar
   *   el promedio de otros. Reseñas que recibió: se borran.
   * - Notificaciones, dispositivos, bloqueos, ocultas, reportes, aceptaciones
   *   de términos, idempotencia, solicitud de proveedor y fotos de cédula:
   *   se borran. El historial del panel (`acciones_admin`) se conserva.
   */
  async limpiarDatosDeUsuario(uid) {
    exigir(
      typeof uid === 'string' && uid.trim().length > 0,
      'Usuario no válido.',
    );

    const ahoraIso = this.reloj().toISOString();
    const resumen = {
      solicitudesBorradas: 0,
      solicitudesCanceladas: 0,
      serviciosRepublicados: 0,
      calificacionesBorradas: 0,
      calificacionesAnonimizadas: 0,
      documentosBorrados: 0,
    };

    const borrarDe = async (coleccion, campo) => {
      const documentos = await this.listarTodo(coleccion, campo, uid);
      for (const documento of documentos) {
        if (documento.id) {
          await this.almacen.delete(`${coleccion}/${documento.id}`);
          resumen.documentosBorrados += 1;
        }
      }
      return documentos;
    };

    // 1. Solicitudes que publicó.
    for (const solicitud of await this.listarTodo(
      'solicitudes',
      'solicitanteUid',
      uid,
    )) {
      const id = solicitud.id;
      if (!id) continue;

      if (solicitud.estado === 'Publicada') {
        await this.borrarSolicitudCompleta(id);
        resumen.solicitudesBorradas += 1;
      } else if (['Aceptada', 'En Proceso'].includes(solicitud.estado)) {
        await this.almacen.set(`solicitudes/${id}`, {
          ...solicitud,
          estado: 'Cancelada',
          motivoCancelacion: 'La cuenta del solicitante fue eliminada.',
          solicitanteEliminado: true,
          historial: conHistorial(solicitud, {
            estado: 'Cancelada',
            accion: 'cancelar',
            por: 'sistema',
            fecha: ahoraIso,
            motivo: 'La cuenta del solicitante fue eliminada.',
          }),
          version: (solicitud.version ?? 1) + 1,
          actualizada: ahoraIso,
        });
        resumen.solicitudesCanceladas += 1;
        await this.liberarComisionSiCorresponde(
          id,
          'la cuenta del solicitante fue eliminada.',
        );

        if (solicitud.prestadorUid && solicitud.prestadorUid !== uid) {
          await this.notificar(
            solicitud.prestadorUid,
            'servicio_cancelado',
            'Servicio cancelado',
            `El servicio "${solicitud.titulo || 'Servicio'}" se canceló ` +
              'porque la cuenta del solicitante fue eliminada.',
            { solicitudId: id, servicioTitulo: solicitud.titulo ?? null },
          );
        }
      } else {
        await this.almacen.set(`solicitudes/${id}`, {
          ...solicitud,
          solicitanteEliminado: true,
        });
      }
    }

    // 2. Servicios que atendía como prestador.
    for (const solicitud of await this.listarTodo(
      'solicitudes',
      'prestadorUid',
      uid,
    )) {
      const id = solicitud.id;
      if (!id) continue;

      if (['Aceptada', 'En Proceso'].includes(solicitud.estado)) {
        await this.almacen.set(`solicitudes/${id}`, {
          ...solicitud,
          estado: 'Publicada',
          prestadorUid: null,
          finalizacionSolicitada: false,
          historial: conHistorial(solicitud, {
            estado: 'Publicada',
            accion: 'republicar',
            por: 'sistema',
            fecha: ahoraIso,
            motivo: 'El prestador ya no está disponible.',
          }),
          version: (solicitud.version ?? 1) + 1,
          actualizada: ahoraIso,
        });
        resumen.serviciosRepublicados += 1;
        await this.liberarComisionSiCorresponde(
          id,
          'la cuenta del prestador fue eliminada.',
        );

        if (solicitud.solicitanteUid && solicitud.solicitanteUid !== uid) {
          await this.notificar(
            solicitud.solicitanteUid,
            'solicitud_republicada',
            'Tu solicitud volvió a publicarse',
            `El prestador de "${solicitud.titulo || 'tu servicio'}" ya no está ` +
              'disponible. La solicitud se publicó otra vez para que otro ' +
              'prestador pueda aceptarla.',
            { solicitudId: id, servicioTitulo: solicitud.titulo ?? null },
          );
        }
      } else {
        await this.almacen.set(`solicitudes/${id}`, {
          ...solicitud,
          prestadorUid: null,
          prestadorEliminado: true,
        });
      }
    }

    // 3. Reseñas recibidas: se borran.
    for (const calificacion of await this.listarTodo(
      'calificaciones',
      'destinoUid',
      uid,
    )) {
      if (calificacion.id) {
        await this.almacen.delete(`calificaciones/${calificacion.id}`);
        resumen.calificacionesBorradas += 1;
      }
    }

    // 4. Reseñas escritas: quedan anónimas.
    for (const calificacion of await this.listarTodo(
      'calificaciones',
      'autorUid',
      uid,
    )) {
      if (calificacion.id) {
        await this.almacen.set(`calificaciones/${calificacion.id}`, {
          ...calificacion,
          autorNombre: 'Usuario eliminado',
        });
        resumen.calificacionesAnonimizadas += 1;
      }
    }

    // 5. Reportes que hizo: si seguían abiertos, se descuentan al reportado.
    for (const reporte of await this.listarTodo('reportes', 'autorUid', uid)) {
      if (reporte.estado === 'abierto' && reporte.destinoUid) {
        await this.almacen.atomic(async (transaccion) => {
          const destino = await transaccion.get(`usuarios/${reporte.destinoUid}`);
          if (destino) {
            transaccion.set(`usuarios/${reporte.destinoUid}`, {
              ...destino,
              reportesActivos: Math.max(0, (destino.reportesActivos ?? 0) - 1),
            });
          }
        });
      }
      if (reporte.id) {
        await this.almacen.delete(`reportes/${reporte.id}`);
        resumen.documentosBorrados += 1;
      }
    }

    // 6. Todo lo demás que lleva su uid.
    await borrarDe('reportes', 'destinoUid');
    await borrarDe('notificaciones', 'uid');
    await borrarDe('dispositivos', 'uid');
    await borrarDe('bloqueos', 'uid');
    await borrarDe('bloqueos', 'destino');
    await borrarDe('ocultas', 'uid');
    await borrarDe('aceptaciones_terminos', 'uid');
    await borrarDe('idempotencia_solicitudes', 'uid');

    // 7. Solicitud de proveedor y fotos de la cédula.
    await this.almacen.delete(`solicitudes_proveedor/${uid}`);
    for (const tipo of TIPOS_DOCUMENTO_PROVEEDOR) {
      await this.almacen.delete(`documentos_proveedor/${uid}_${tipo}`);
    }

    // 8. El perfil.
    await this.almacen.delete(`usuarios/${uid}`);

    return resumen;
  }

  /**
   * El administrador elimina a un usuario por completo. `eliminarUsuarioAuth`
   * borra además la cuenta de Firebase Authentication (y con ella el permiso
   * de administrador y el inicio de sesión).
   */
  async eliminarUsuarioAdmin(admin, uid, datos = {}, { eliminarUsuarioAuth } = {}) {
    exigir(uid !== admin.uid, 'No puedes eliminar tu propia cuenta desde el panel.', 409);

    const motivo =
      datos.motivo == null || String(datos.motivo).trim() === ''
        ? null
        : texto(datos.motivo, 'Motivo', 3, 300);

    const perfil = await this.almacen.get(`usuarios/${uid}`);
    const resumen = await this.limpiarDatosDeUsuario(uid);

    let cuentaEliminada = false;
    if (typeof eliminarUsuarioAuth === 'function') {
      cuentaEliminada = await eliminarUsuarioAuth(uid);
    }

    await this.registrarAccionAdmin(admin, 'usuario_eliminado', 'usuario', uid, {
      nombre: perfil?.nombre ?? null,
      correo: perfil?.correo ?? null,
      motivo,
      ...resumen,
      cuentaEliminada,
    });

    return { correcto: true, ...resumen, cuentaEliminada };
  }

  // ---------------------------------------------------------------------------
  // Verificación de proveedores
  // ---------------------------------------------------------------------------

  /** Solo se puede (re)enviar si no está aprobada ni en revisión. */
  exigirPuedeSolicitarProveedor(perfil) {
    exigir(
      perfil.estadoProveedor !== 'aprobado',
      'Tu cuenta ya está aprobada como proveedor.',
      409,
    );
    exigir(
      perfil.estadoProveedor !== 'pendiente',
      'Tu solicitud ya está en revisión. Espera la respuesta del administrador.',
      409,
    );
  }

  /** Sube una foto (cédula frente/reverso o selfie) para la verificación. */
  async subirDocumentoProveedor(uid, tipo, datos = {}) {
    exigir(
      TIPOS_DOCUMENTO_PROVEEDOR.includes(tipo),
      'Tipo de documento no válido.',
    );

    const perfil = await this.perfil(uid);
    this.exigirPuedeSolicitarProveedor(perfil);

    const imagen = imagenDocumento(datos.imagenBase64);

    await this.almacen.set(`documentos_proveedor/${uid}_${tipo}`, {
      uid,
      tipo,
      ...imagen,
      subido: this.reloj().toISOString(),
    });

    return { correcto: true, tipo, bytes: imagen.bytes };
  }

  /** Envía la solicitud para ser proveedor; queda pendiente de revisión. */
  async enviarSolicitudProveedor(uid, datos = {}) {
    const perfil = await this.perfil(uid);
    this.exigirPuedeSolicitarProveedor(perfil);

    const cedula = String(datos.cedula ?? '').trim();
    exigir(
      cedulaEcuatorianaValida(cedula),
      'El número de cédula no es válido.',
    );

    const listaCategorias = (await this.configuracion()).categorias;

    exigir(
      Array.isArray(datos.categorias) &&
        datos.categorias.length >= 1 &&
        datos.categorias.length <= listaCategorias.length &&
        datos.categorias.every((c) => listaCategorias.includes(c)),
      'Selecciona al menos una categoría válida.',
    );

    const experienciaAnios = datos.experienciaAnios;
    exigir(
      Number.isInteger(experienciaAnios) &&
        experienciaAnios >= 0 &&
        experienciaAnios <= 60,
      'Indica tus años de experiencia (0 a 60).',
    );

    const descripcion = texto(
      datos.descripcion,
      'Descripción de tus servicios',
      20,
      600,
    );
    const disponibilidad = texto(
      datos.disponibilidad,
      'Disponibilidad',
      3,
      150,
    );

    // Las fotos obligatorias deben estar subidas.
    for (const tipo of DOCUMENTOS_PROVEEDOR_OBLIGATORIOS) {
      const documento = await this.almacen.get(
        `documentos_proveedor/${uid}_${tipo}`,
      );
      exigir(
        documento,
        tipo === 'cedula_frente'
          ? 'Falta la foto del frente de la cédula.'
          : 'Falta la foto del reverso de la cédula.',
      );
    }

    const selfie = await this.almacen.get(`documentos_proveedor/${uid}_selfie`);

    // Una misma cédula no puede usarse en dos cuentas.
    const conMismaCedula = await this.listarTodo(
      'solicitudes_proveedor',
      'cedula',
      cedula,
    );
    exigir(
      !conMismaCedula.some(
        (s) => s.uid !== uid && ['pendiente', 'aprobada'].includes(s.estado),
      ),
      'Esta cédula ya está registrada en otra cuenta.',
      409,
    );

    const ahoraIso = this.reloj().toISOString();
    const categoriasElegidas = [...new Set(datos.categorias)];

    const solicitud = {
      id: uid,
      uid,
      nombre: perfil.nombre ?? '',
      correo: perfil.correo ?? '',
      telefono: perfil.telefono ?? '',
      ciudad: perfil.ciudad ?? '',
      sector: perfil.sector ?? '',
      cedula,
      categorias: categoriasElegidas,
      experienciaAnios,
      descripcion,
      disponibilidad,
      tieneSelfie: Boolean(selfie),
      estado: 'pendiente',
      motivoRechazo: null,
      enviada: ahoraIso,
      revisadaPor: null,
      revisadaEn: null,
    };

    await this.almacen.atomic(async (transaccion) => {
      const actual = await transaccion.get(`usuarios/${uid}`);
      exigir(actual, 'El usuario no existe.', 404);
      this.exigirPuedeSolicitarProveedor(actual);

      transaccion.set(`solicitudes_proveedor/${uid}`, solicitud);
      transaccion.set(`usuarios/${uid}`, {
        ...actual,
        estadoProveedor: 'pendiente',
        motivoRechazoProveedor: null,
      });
    });

    return solicitud;
  }

  /** Estado de la solicitud de proveedor del propio usuario (sin fotos). */
  async miSolicitudProveedor(uid) {
    const perfil = await this.almacen.get(`usuarios/${uid}`);
    exigir(perfil, 'El usuario no existe.', 404);

    const solicitud = await this.almacen.get(`solicitudes_proveedor/${uid}`);
    const documentos = {};

    for (const tipo of TIPOS_DOCUMENTO_PROVEEDOR) {
      documentos[tipo] = Boolean(
        await this.almacen.get(`documentos_proveedor/${uid}_${tipo}`),
      );
    }

    return {
      estadoProveedor: perfil.estadoProveedor ?? null,
      motivoRechazo: perfil.motivoRechazoProveedor ?? null,
      solicitud,
      documentos,
    };
  }

  async listarSolicitudesProveedorAdmin(estado = 'pendiente') {
    exigir(
      ['pendiente', 'aprobada', 'rechazada', 'revocada'].includes(estado),
      'Estado no válido.',
    );

    const datos = await this.listarTodo('solicitudes_proveedor', 'estado', estado);

    datos.sort((a, b) =>
      String(b.enviada || '').localeCompare(String(a.enviada || '')),
    );

    return { datos };
  }

  /** Detalle de una solicitud, con las fotos para revisarlas. */
  async obtenerSolicitudProveedorAdmin(uid) {
    const solicitud = await this.almacen.get(`solicitudes_proveedor/${uid}`);
    exigir(solicitud, 'La solicitud no existe.', 404);

    const documentos = {};

    for (const tipo of TIPOS_DOCUMENTO_PROVEEDOR) {
      const documento = await this.almacen.get(
        `documentos_proveedor/${uid}_${tipo}`,
      );
      documentos[tipo] = documento
        ? {
            contentType: documento.contentType,
            imagenBase64: documento.imagenBase64,
          }
        : null;
    }

    return { ...solicitud, documentos };
  }

  /** El administrador aprueba o rechaza la solicitud de proveedor. */
  async revisarSolicitudProveedorAdmin(admin, uid, datos = {}) {
    const decision = datos.decision;

    exigir(
      ['aprobar', 'rechazar'].includes(decision),
      'La decisión debe ser "aprobar" o "rechazar".',
    );

    const motivo =
      decision === 'rechazar'
        ? texto(datos.motivo, 'Motivo del rechazo', 5, 300)
        : null;

    const ahoraIso = this.reloj().toISOString();

    const solicitud = await this.almacen.atomic(async (transaccion) => {
      const actual = await transaccion.get(`solicitudes_proveedor/${uid}`);
      const perfil = await transaccion.get(`usuarios/${uid}`);

      exigir(actual, 'La solicitud no existe.', 404);
      exigir(perfil, 'El usuario no existe.', 404);
      exigir(
        actual.estado === 'pendiente',
        'Esta solicitud ya fue revisada.',
        409,
      );

      transaccion.set(`solicitudes_proveedor/${uid}`, {
        ...actual,
        estado: decision === 'aprobar' ? 'aprobada' : 'rechazada',
        motivoRechazo: motivo,
        revisadaPor: admin.uid,
        revisadaEn: ahoraIso,
      });

      transaccion.set(
        `usuarios/${uid}`,
        decision === 'aprobar'
          ? {
              ...perfil,
              estadoProveedor: 'aprobado',
              motivoRechazoProveedor: null,
              categorias: actual.categorias,
              experienciaAnios: actual.experienciaAnios,
              disponibilidad: actual.disponibilidad,
              cedulaVerificada: true,
              proveedorAprobadoEn: ahoraIso,
            }
          : {
              ...perfil,
              estadoProveedor: 'rechazado',
              motivoRechazoProveedor: motivo,
            },
      );

      return actual;
    });

    // Si se rechaza, se borran las fotos: deberá subirlas de nuevo.
    if (decision === 'rechazar') {
      for (const tipo of TIPOS_DOCUMENTO_PROVEEDOR) {
        await this.almacen.delete(`documentos_proveedor/${uid}_${tipo}`);
      }
    }

    const aviso =
      decision === 'aprobar'
        ? this.crearAvisoAdmin(
            uid,
            '¡Ya eres proveedor en Helpi!',
            'Tu solicitud fue aprobada. Ve a Mi perfil y cambia tu rol a ' +
              'Prestador para empezar a ofrecer tus servicios.',
          )
        : this.crearAvisoAdmin(
            uid,
            'Solicitud de proveedor rechazada',
            `Motivo: ${motivo} Puedes corregir tus datos y enviarla de nuevo ` +
              'desde Mi perfil.',
          );

    await this.almacen.set(aviso.ruta, aviso.datos);
    this.correoAUsuario(uid, aviso.datos.titulo, `<p>${escaparHtml(aviso.datos.mensaje)}</p>`);

    await this.registrarAccionAdmin(
      admin,
      decision === 'aprobar' ? 'proveedor_aprobado' : 'proveedor_rechazado',
      'usuario',
      uid,
      { nombre: solicitud.nombre ?? null, motivo },
    );

    return {
      correcto: true,
      estado: decision === 'aprobar' ? 'aprobada' : 'rechazada',
    };
  }

  /** Quita la verificación a un proveedor; vuelve a ser solo solicitante. */
  async revocarProveedorAdmin(admin, uid, datos = {}) {
    const motivo = texto(datos.motivo, 'Motivo', 5, 300);
    const ahoraIso = this.reloj().toISOString();

    const perfil = await this.almacen.atomic(async (transaccion) => {
      const actual = await transaccion.get(`usuarios/${uid}`);
      const solicitud = await transaccion.get(`solicitudes_proveedor/${uid}`);

      exigir(actual, 'El usuario no existe.', 404);
      exigir(
        esProveedorAprobado(actual),
        'Este usuario no es un proveedor aprobado.',
        409,
      );

      transaccion.set(`usuarios/${uid}`, {
        ...actual,
        rol: 'solicitante',
        estadoProveedor: 'revocado',
        motivoRechazoProveedor: motivo,
        cedulaVerificada: false,
      });

      if (solicitud) {
        transaccion.set(`solicitudes_proveedor/${uid}`, {
          ...solicitud,
          estado: 'revocada',
          motivoRechazo: motivo,
          revisadaPor: admin.uid,
          revisadaEn: ahoraIso,
        });
      }

      return actual;
    });

    const aviso = this.crearAvisoAdmin(
      uid,
      'Ya no eres proveedor verificado',
      `Un administrador quitó tu verificación de proveedor. Motivo: ${motivo}`,
    );
    await this.almacen.set(aviso.ruta, aviso.datos);

    await this.registrarAccionAdmin(admin, 'proveedor_revocado', 'usuario', uid, {
      nombre: perfil.nombre ?? null,
      motivo,
    });

    return { correcto: true };
  }
}

module.exports = {
  ServicioHelpi,
  calcularComision,
  COMISION_PORCENTAJE,
  estaSuspendido,
  esProveedorAprobado,
  puedeSerPrestador,
  cedulaEcuatorianaValida,
  ErrorHelpi,
  exigir,
  texto,
  coordenadas,
  categorias,
  estadosSolicitud,
  normalizarTextoBusqueda,
  validarSolicitud,
  distanciaKm,
  VERSION_TERMINOS_VIGENTE,
  VERSION_PRIVACIDAD_VIGENTE,
  FECHA_VIGENCIA_DOCUMENTOS,
  DOCUMENTO_TERMINOS_ID,
  DOCUMENTO_PRIVACIDAD_ID,
  tieneAceptacionVigente,
};
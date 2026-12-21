'use strict';

const { randomUUID } = require('node:crypto');

class ErrorHelpi extends Error {
  constructor(estado, mensaje, codigo = null) {
    super(mensaje);
    this.estado = estado;
    if (codigo) this.code = codigo;
  }
}

function exigir(condicion, mensaje, estado = 400, codigo = null) {
  if (!condicion) {
    throw new ErrorHelpi(estado, mensaje, codigo);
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

/**
 * Indica si el prestador está disponible para recibir y aceptar nuevas solicitudes.
 * Para mantener compatibilidad con usuarios existentes que aún no tienen este campo,
 * únicamente se considera no disponible cuando es explícitamente `false`.
 */
function estaDisponibleParaTrabajar(perfil) {
  return perfil?.disponibleParaTrabajar !== false;
}

const ORDENES_SOLICITUD_VALIDOS = [
  'recientes',
  'cercanas',
  'mayor_monto',
  'menor_monto',
  'fecha_servicio',
];

function compararTextoExacto(a, b) {
  const sa = String(a || '');
  const sb = String(b || '');
  if (sa < sb) return -1;
  if (sa > sb) return 1;
  return 0;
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
  const n = Number(centavos) || 0;
  const negativo = n < 0;
  const abs = Math.abs(n);
  const entero = Math.floor(abs / 100);
  const decimales = String(Math.round(abs % 100)).padStart(2, '0');
  const miles = String(entero).replace(/\B(?=(\d{3})+(?!\d))/g, '.');
  return `${negativo ? '-' : ''}$${miles},${decimales}`;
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

const MOTIVOS_RECLAMO_VALIDOS = Object.freeze([
  'Incumplimiento del servicio',
  'Trabajo incompleto o defectuoso',
  'Inasistencia',
  'Problemas con la finalización',
  'Problemas con el pago acordado',
  'Otro',
]);

const SET_MOTIVOS_RECLAMO_VALIDOS = new Set(MOTIVOS_RECLAMO_VALIDOS);
const ESTADOS_RECLAMO = new Set(['abierto', 'resuelto', 'rechazado']);
/** Estados en los que se puede escribir en el chat (después solo se puede leer). */
const ESTADOS_CHAT_ABIERTO = new Set(['Aceptada', 'En Proceso']);
const MAXIMO_MENSAJES_CHAT = 300;
const ESTADOS_RECLAMO_CERRADO = new Set(['resuelto', 'rechazado']);
const ESTADOS_SERVICIO_RECLAMABLES = new Set([
  'Aceptada',
  'En Proceso',
  'Completada',
  'Cancelada',
]);

function vistaReclamoAutor(reclamo) {
  return {
    id: reclamo.id,
    solicitudId: reclamo.solicitudId,
    autorUid: reclamo.autorUid,
    rolAutor: reclamo.rolAutor,
    motivo: reclamo.motivo,
    descripcion: reclamo.descripcion,
    estado: reclamo.estado,
    justificacionAdmin: reclamo.justificacionAdmin ?? null,
    creadoEn: reclamo.creadoEn,
    actualizadoEn: reclamo.actualizadoEn,
    atendidoEn: reclamo.atendidoEn ?? null,
  };
}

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
    this.notificadorPush = opciones.notificadorPush ?? null;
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

      if (datos.disponibleParaTrabajar !== undefined) {
        exigir(
          typeof datos.disponibleParaTrabajar === 'boolean',
          'La disponibilidad para trabajar debe ser verdadero o falso.',
          400,
        );
        camposPermitidos.disponibleParaTrabajar = datos.disponibleParaTrabajar;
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

  _metadatosCalificacionParaUsuario(solicitud, uid) {
    const esSolicitante = solicitud.solicitanteUid === uid;
    const esPrestador = solicitud.prestadorUid === uid;

    if (!esSolicitante && !esPrestador) {
      return {
        puedeCalificar: false,
        yaCalifico: false,
        rolDestinoCalificacion: null,
        destinoCalificacionUid: null,
        miCalificacion: null,
      };
    }

    const yaCalifico = esSolicitante
      ? solicitud.calificadaPorSolicitante === true
      : solicitud.calificadaPorPrestador === true;
    const miCalificacion = esSolicitante
      ? (solicitud.calificacionSolicitante ?? null)
      : (solicitud.calificacionPrestador ?? null);
    const destinoCalificacionUid = esSolicitante
      ? (solicitud.prestadorUid ?? null)
      : (solicitud.solicitanteUid ?? null);
    const rolDestinoCalificacion = esSolicitante ? 'prestador' : 'solicitante';
    const puedeCalificar =
      solicitud.estado === 'Completada' &&
      !yaCalifico &&
      typeof destinoCalificacionUid === 'string' &&
      destinoCalificacionUid.trim().length > 0 &&
      destinoCalificacionUid !== uid;

    return {
      puedeCalificar,
      yaCalifico,
      rolDestinoCalificacion,
      destinoCalificacionUid,
      miCalificacion,
    };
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

    return {
      ...solicitud,
      ...this._metadatosCalificacionParaUsuario(solicitud, uid),
    };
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
      ORDENES_SOLICITUD_VALIDOS.includes(orden),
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

    const tieneLatitud =
      filtros.latitud != null && String(filtros.latitud).trim() !== '';
    const tieneLongitud =
      filtros.longitud != null && String(filtros.longitud).trim() !== '';

    exigir(
      tieneLatitud === tieneLongitud,
      'Debes indicar tanto la latitud como la longitud de referencia.',
      400,
    );

    const punto = tieneLatitud
      ? coordenadas({
          latitud: Number(filtros.latitud),
          longitud: Number(filtros.longitud),
        })
      : null;

    exigir(
      orden !== 'cercanas' || punto !== null,
      'Para ordenar por cercanía debes seleccionar una ubicación de referencia.',
      400,
    );

    const radio =
      filtros.radio != null && String(filtros.radio).trim() !== ''
        ? Number(filtros.radio)
        : 25;

    exigir(
      Number.isFinite(radio) && radio > 0 && radio <= 100,
      'El radio debe ser mayor de 0 y de hasta 100 km.',
      400,
    );

    let cursorValor = null;
    let cursorId = null;

    if (filtros.cursor != null && String(filtros.cursor).trim() !== '') {
      const partes = String(filtros.cursor).split('|');
      exigir(
        partes.length === 2,
        'El cursor de paginación no es válido.',
        400,
      );

      const [valorCrudo, idCrudo] = partes;
      exigir(
        /^[A-Za-z0-9_-]{1,150}$/.test(idCrudo),
        'El cursor de paginación no es válido.',
        400,
      );

      if (orden === 'recientes' || orden === 'fecha_servicio') {
        const fechaCursor = new Date(valorCrudo);
        exigir(
          Number.isFinite(fechaCursor.getTime()),
          'El cursor de paginación no es válido.',
          400,
        );
        cursorValor = valorCrudo;
      } else if (orden === 'mayor_monto' || orden === 'menor_monto') {
        const montoCursor = Number(valorCrudo);
        exigir(
          Number.isSafeInteger(montoCursor) && montoCursor >= 0,
          'El cursor de paginación no es válido.',
          400,
        );
        cursorValor = montoCursor;
      } else if (orden === 'cercanas') {
        const distCursor = Number(valorCrudo);
        exigir(
          Number.isFinite(distCursor) && distCursor >= 0,
          'El cursor de paginación no es válido.',
          400,
        );
        cursorValor = distCursor;
      }

      cursorId = idCrudo;
    }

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
        cursorOrden: cursorValor,
        cursorId,
        limite,
      });
    }

    const pagina =
      campo === 'estado' &&
      valor === 'Publicada' &&
      typeof this.almacen.listSolicitudesPublicadas === 'function'
        ? await this.almacen.listSolicitudesPublicadas({
            ciudadNormalizada: ciudadFiltro,
            categoria: categoriaFiltro,
            orden,
          })
        : await this.almacen.list('solicitudes', campo, valor);

    const ocultas =
      campo === 'estado'
        ? await this.listarTodo('ocultas', 'uid', uid)
        : [];

    const identificadoresOcultos = new Set(
      ocultas.map((elemento) => elemento.solicitudId),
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
      .map((solicitud) => {
        let dist = null;
        if (
          punto &&
          solicitud.ubicacion &&
          Number.isFinite(Number(solicitud.ubicacion.latitud)) &&
          Number.isFinite(Number(solicitud.ubicacion.longitud))
        ) {
          dist = distanciaKm(punto, {
            latitud: Number(solicitud.ubicacion.latitud),
            longitud: Number(solicitud.ubicacion.longitud),
          });
        }
        return {
          ...solicitud,
          distanciaKm: dist,
        };
      })
      .filter(
        (solicitud) =>
          !punto ||
          (solicitud.distanciaKm !== null && solicitud.distanciaKm <= radio),
      );

    // 2. Ordenar de forma determinística con `id` como desempate
    filtrados.sort((primera, segunda) => {
      if (orden === 'cercanas') {
        const difDistancia =
          (primera.distanciaKm ?? Number.POSITIVE_INFINITY) -
          (segunda.distanciaKm ?? Number.POSITIVE_INFINITY);
        if (difDistancia !== 0) return difDistancia;
        return compararTextoExacto(primera.id, segunda.id);
      }

      if (orden === 'mayor_monto') {
        const difMonto =
          (Number(segunda.montoCentavos) || 0) -
          (Number(primera.montoCentavos) || 0);
        if (difMonto !== 0) return difMonto;
        return compararTextoExacto(segunda.id, primera.id);
      }

      if (orden === 'menor_monto') {
        const difMonto =
          (Number(primera.montoCentavos) || 0) -
          (Number(segunda.montoCentavos) || 0);
        if (difMonto !== 0) return difMonto;
        return compararTextoExacto(primera.id, segunda.id);
      }

      if (orden === 'fecha_servicio') {
        const cmpFecha = compararTextoExacto(
          primera.fechaServicio,
          segunda.fechaServicio,
        );
        if (cmpFecha !== 0) return cmpFecha;
        return compararTextoExacto(primera.id, segunda.id);
      }

      const cmpCreada = compararTextoExacto(segunda.creada, primera.creada);
      if (cmpCreada !== 0) return cmpCreada;
      return compararTextoExacto(segunda.id, primera.id);
    });

    // 3. Aplicar cursor estable después de filtrar y ordenar
    const trasCursor =
      cursorValor !== null && cursorId !== null
        ? filtrados.filter((solicitud) => {
            const idActual = String(solicitud.id || '');

            if (orden === 'cercanas') {
              const distActual =
                solicitud.distanciaKm ?? Number.POSITIVE_INFINITY;
              return (
                distActual > cursorValor ||
                (distActual === cursorValor && idActual > cursorId)
              );
            }

            if (orden === 'mayor_monto') {
              const montoActual = Number(solicitud.montoCentavos) || 0;
              return (
                montoActual < cursorValor ||
                (montoActual === cursorValor && idActual < cursorId)
              );
            }

            if (orden === 'menor_monto') {
              const montoActual = Number(solicitud.montoCentavos) || 0;
              return (
                montoActual > cursorValor ||
                (montoActual === cursorValor && idActual > cursorId)
              );
            }

            if (orden === 'fecha_servicio') {
              const fechaActual = String(solicitud.fechaServicio || '');
              return (
                fechaActual > cursorValor ||
                (fechaActual === cursorValor && idActual > cursorId)
              );
            }

            const creadaActual = String(solicitud.creada || '');
            return (
              creadaActual < cursorValor ||
              (creadaActual === cursorValor && idActual < cursorId)
            );
          })
        : filtrados;

    const datos = trasCursor.slice(0, limite);
    const ultimo = datos.at(-1);

    let campoCursor = null;
    if (ultimo) {
      if (orden === 'cercanas') {
        campoCursor = String(ultimo.distanciaKm);
      } else if (orden === 'mayor_monto' || orden === 'menor_monto') {
        campoCursor = String(Number(ultimo.montoCentavos) || 0);
      } else if (orden === 'fecha_servicio') {
        campoCursor = String(ultimo.fechaServicio || '');
      } else {
        campoCursor = String(ultimo.creada || '');
      }
    }

    return {
      datos,
      siguienteCursor:
        trasCursor.length > limite && datos.length === limite && ultimo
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
    { esAdmin = false, comisionPorcentajeEsperado } = {},
  ) {
    const resultado = await this.cambiarEstadoTransaccion(
      uid,
      identificador,
      accion,
      motivo,
      { esAdmin, comisionPorcentajeEsperado },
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
    { esAdmin = false, comisionPorcentajeEsperado } = {},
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
          estaDisponibleParaTrabajar(perfil),
          'Actualmente estás marcado como no disponible para trabajar. Activa tu disponibilidad para aceptar nuevas solicitudes.',
          409,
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

        // Si el frontend envió el porcentaje mostrado al prestador y cambió
        // mientras tenía abierto el diálogo, exige una nueva confirmación.
        if (
          comisionPorcentajeEsperado !== undefined &&
          comisionPorcentajeEsperado !== null &&
          comisionPorcentajeEsperado !== ''
        ) {
          const esperado = Number(comisionPorcentajeEsperado);
          exigir(
            Number.isFinite(esperado) && Math.abs(esperado - comisionPorcentaje) < 0.001,
            `La comisión vigente cambió a ${comisionPorcentaje}%. Revisa el nuevo cálculo y confirma nuevamente.`,
            409,
            'COMISION_ACTUALIZADA',
          );
        }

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
             const perfilSolicitante = await transaccion.get(
               `usuarios/${solicitud.solicitanteUid}`,
             );
             const perfilPrestador = solicitud.prestadorUid
               ? await transaccion.get(`usuarios/${solicitud.prestadorUid}`)
               : null;

             const nombreSolicitante = String(
               perfilSolicitante?.nombre || 'el solicitante',
             ).trim();
             const nombrePrestador = String(
               perfilPrestador?.nombre || 'el prestador',
             ).trim();

             const invitaciones = [
               {
                 destinatario: solicitud.solicitanteUid,
                 mensaje: `Califica el servicio realizado por ${nombrePrestador}.`,
               },
               ...(solicitud.prestadorUid &&
               solicitud.prestadorUid !== solicitud.solicitanteUid
                 ? [
                     {
                       destinatario: solicitud.prestadorUid,
                       mensaje: `Califica tu experiencia con ${nombreSolicitante}.`,
                     },
                   ]
                 : []),
             ];

             for (const invitacion of invitaciones) {
               const idCalificar = `notif_${identificador}_calificar_${invitacion.destinatario}`;
               const yaExisteCalificar = await transaccion.get(
                 `notificaciones/${idCalificar}`,
               );
               if (!yaExisteCalificar) {
                 avisosParaCrear.push({
                   id: idCalificar,
                   uid: invitacion.destinatario,
                   destinatarioUid: invitacion.destinatario,
                   solicitudId: identificador,
                   servicioTitulo: tituloServicio,
                   tipo: 'calificar_servicio',
                   titulo: '¿Cómo fue tu experiencia?',
                   mensaje: invitacion.mensaje,
                   leida: false,
                   fechaLectura: null,
                   creada: ahoraIso,
                 });
               }
             }
           }

           // Movimientos del saldo del prestador.
           if (accion === 'aceptar') {
             actualizada.comisionRetenidaCentavos = comision;
             actualizada.comisionPorcentajeAplicada = comisionPorcentaje;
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

      const esSolicitante = solicitud.solicitanteUid === uid;
      const esPrestador = solicitud.prestadorUid === uid;

      exigir(
        esSolicitante || esPrestador,
        'No tienes autorización para calificar este servicio.',
        403,
      );

      const rolAutor = esSolicitante ? 'solicitante' : 'prestador';
      const rolDestino = esSolicitante ? 'prestador' : 'solicitante';
      const destino = esSolicitante
        ? solicitud.prestadorUid
        : solicitud.solicitanteUid;

      exigir(
        typeof destino === 'string' && destino.trim().length > 0,
        esSolicitante
          ? 'Este servicio no tiene un prestador asignado.'
          : 'Este servicio no tiene un solicitante válido.',
        409,
      );

      exigir(
        destino !== uid,
        'No puedes calificarte a ti mismo.',
        403,
      );

      const clave = `calificaciones/${identificador}_${uid}`;
      const anterior = await transaccion.get(clave);
      const yaCalificadaEnSolicitud = esSolicitante
        ? solicitud.calificadaPorSolicitante === true
        : solicitud.calificadaPorPrestador === true;

      exigir(
        !anterior && !yaCalificadaEnSolicitud,
        'Ya calificaste este servicio. Solo se permite una calificación por solicitud.',
        409,
      );

      const [receptor, bloqueoDelOtro, bloqueoMio] = await Promise.all([
        transaccion.get(`usuarios/${destino}`),
        transaccion.get(`bloqueos/${destino}_${uid}`),
        transaccion.get(`bloqueos/${uid}_${destino}`),
      ]);

      exigir(
        receptor && !estaSuspendido(receptor, this.reloj()),
        esSolicitante
          ? 'El perfil del prestador no existe.'
          : 'El perfil del solicitante no existe.',
        404,
      );

      exigir(
        !bloqueoDelOtro && !bloqueoMio,
        'No puedes calificar a este usuario.',
        403,
      );

      const etiquetaAutorPorDefecto = esSolicitante
        ? 'Solicitante'
        : 'Prestador';
      const nombreCompleto = String(
        perfilAutor?.nombre || etiquetaAutorPorDefecto,
      ).trim();
      const autorNombre =
        nombreCompleto.split(/\s+/)[0] || etiquetaAutorPorDefecto;

      const calificacion = {
        id: `${identificador}_${uid}`,
        solicitudId: identificador,
        autorUid: uid,
        autorNombre,
        destinoUid: destino,
        rolAutor,
        rolDestino,
        estrellas: datos.estrellas,
        comentario,
        tituloSolicitud: solicitud.titulo ?? '',
        categoria: solicitud.categoria ?? '',
        creada: ahoraIso,
      };

      const resumenCalificacion = {
        id: calificacion.id,
        estrellas: calificacion.estrellas,
        comentario: calificacion.comentario,
        creada: calificacion.creada,
      };

      let camposReceptorActualizados;
      if (rolDestino === 'prestador') {
        const cantidad =
          (receptor.totalCalificacionesPrestador ??
            receptor.totalCalificaciones ??
            0) + 1;
        const suma =
          (receptor.sumaCalificacionesPrestador ??
            receptor.sumaCalificaciones ??
            0) + datos.estrellas;
        const promedio = Number((suma / cantidad).toFixed(2));

        camposReceptorActualizados = {
          totalCalificaciones: cantidad,
          sumaCalificaciones: suma,
          promedio,
          totalCalificacionesPrestador: cantidad,
          sumaCalificacionesPrestador: suma,
          promedioPrestador: promedio,
        };
      } else {
        const cantidad = (receptor.totalCalificacionesSolicitante ?? 0) + 1;
        const suma =
          (receptor.sumaCalificacionesSolicitante ?? 0) + datos.estrellas;
        const promedio = Number((suma / cantidad).toFixed(2));

        camposReceptorActualizados = {
          totalCalificacionesSolicitante: cantidad,
          sumaCalificacionesSolicitante: suma,
          promedioSolicitante: promedio,
        };
      }

      transaccion.set(clave, calificacion);

      transaccion.set(`solicitudes/${identificador}`, {
        ...solicitud,
        ...(esSolicitante
          ? {
              calificadaPorSolicitante: true,
              calificacionSolicitante: resumenCalificacion,
            }
          : {
              calificadaPorPrestador: true,
              calificacionPrestador: resumenCalificacion,
            }),
      });

      transaccion.set(`usuarios/${destino}`, {
        ...receptor,
        ...camposReceptorActualizados,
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

  async obtenerPerfilPublico(uidConsulta, destinoUid, { rol } = {}) {
    await this.perfil(uidConsulta);

    const rolConsultado =
      rol != null && String(rol).trim() !== ''
        ? String(rol).trim().toLowerCase()
        : 'prestador';

    exigir(
      rolConsultado === 'solicitante' || rolConsultado === 'prestador',
      'El rol consultado debe ser "solicitante" o "prestador".',
      400,
    );

    const perfil = await this.almacen.get(`usuarios/${destinoUid}`);

    exigir(
      perfil && !estaSuspendido(perfil, this.reloj()),
      'El perfil no está disponible.',
      404,
    );

    const esPropio = uidConsulta === destinoUid;
    let bloqueadoPorMi = false;

    if (!esPropio) {
      const [bloqueoDelOtro, bloqueoMio] = await Promise.all([
        this.almacen.get(`bloqueos/${destinoUid}_${uidConsulta}`),
        this.almacen.get(`bloqueos/${uidConsulta}_${destinoUid}`),
      ]);

      exigir(
        !bloqueoDelOtro,
        'No puedes consultar este perfil.',
        403,
      );

      bloqueadoPorMi = Boolean(bloqueoMio);
    }

    const campoPropietario =
      rolConsultado === 'solicitante' ? 'solicitanteUid' : 'prestadorUid';
    const serviciosDelRol = await this.almacen.list(
      'solicitudes',
      campoPropietario,
      destinoUid,
    );
    const serviciosCompletados = serviciosDelRol.datos.filter(
      (s) => s.estado === 'Completada',
    ).length;

    const promedio =
      rolConsultado === 'solicitante'
        ? (perfil.promedioSolicitante ?? null)
        : (perfil.promedioPrestador ?? perfil.promedio ?? null);
    const totalCalificaciones =
      rolConsultado === 'solicitante'
        ? (perfil.totalCalificacionesSolicitante ?? 0)
        : (perfil.totalCalificacionesPrestador ??
          perfil.totalCalificaciones ??
          0);

    const fechaRegistro =
      perfil.creado ??
      perfil.fechaCreacion ??
      perfil.terminosAceptados?.fechaAceptacion ??
      null;

    // Lista blanca estricta de campos públicos; nunca expone cédula, documentos,
    // correo, teléfono, dirección exacta, saldo, movimientos, tokens ni motivos internos.
    return {
      uid: perfil.uid ?? destinoUid,
      rolConsultado,
      rol: perfil.rol ?? 'solicitante',
      nombre: perfil.nombre ?? 'Usuario de Helpi',
      ciudad: perfil.ciudad ?? '',
      presentacion: perfil.presentacion ?? '',
      fotoUrl: perfil.fotoUrl ?? '',
      fotoBase64: perfil.fotoBase64 ?? '',
      fechaRegistro,
      telefonoVerificado: perfil.telefonoVerificado === true,
      proveedorVerificado: perfil.estadoProveedor === 'aprobado',
      serviciosCompletados,
      promedio,
      totalCalificaciones,
      bloqueadoPorMi,
      esPropio,
      ...(rolConsultado === 'prestador'
        ? {
            categorias: Array.isArray(perfil.categorias)
              ? perfil.categorias
              : [],
            habilidades: perfil.habilidades ?? '',
            disponibilidad: perfil.disponibilidad ?? '',
            disponibleParaTrabajar: perfil.disponibleParaTrabajar !== false,
          }
        : {}),
    };
  }

  async listarCalificacionesPerfil(
    uidConsulta,
    destinoUid,
    filtros = {},
  ) {
    await this.perfil(uidConsulta);

    const rolConsultado =
      filtros.rol != null && String(filtros.rol).trim() !== ''
        ? String(filtros.rol).trim().toLowerCase()
        : 'prestador';

    exigir(
      rolConsultado === 'solicitante' || rolConsultado === 'prestador',
      'El rol consultado debe ser "solicitante" o "prestador".',
      400,
    );

    const receptor = await this.almacen.get(
      `usuarios/${destinoUid}`,
    );

    exigir(
      receptor && !estaSuspendido(receptor, this.reloj()),
      'El perfil no está disponible.',
      404,
    );

    if (uidConsulta !== destinoUid) {
      const bloqueoDelOtro = await this.almacen.get(
        `bloqueos/${destinoUid}_${uidConsulta}`,
      );
      exigir(
        !bloqueoDelOtro,
        'No puedes consultar este perfil.',
        403,
      );
    }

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
        rolConsultado,
      );
    } else {
      const lista = await this.almacen.list(
        'calificaciones',
        'destinoUid',
        destinoUid,
      );
      const delRol = lista.datos.filter(
        (item) => (item.rolDestino || 'prestador') === rolConsultado,
      );
      const ordenadas = [...delRol].sort((a, b) => {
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

    // Carga agrupada de fotografías públicas de autores activos en la página actual
    // (sin consultas repetitivas por reseña y respetando anonimización de eliminados).
    const uidsAutores = [
      ...new Set(
        pagina.datos
          .filter(
            (item) =>
              item.autorUid &&
              item.autorEliminado !== true &&
              item.autorNombre !== 'Usuario eliminado',
          )
          .map((item) => item.autorUid),
      ),
    ];

    const fotosAutores = new Map();
    if (uidsAutores.length > 0) {
      const perfilesAutores = await Promise.all(
        uidsAutores.map((u) => this.almacen.get(`usuarios/${u}`)),
      );
      uidsAutores.forEach((u, indice) => {
        const p = perfilesAutores[indice];
        if (p && !estaSuspendido(p, this.reloj())) {
          fotosAutores.set(u, {
            fotoUrl: p.fotoUrl ?? '',
            fotoBase64: p.fotoBase64 ?? '',
          });
        }
      });
    }

    // Expone únicamente campos públicos; nunca expone teléfonos, correos ni UIDs privados
    const resenasPublicas = pagina.datos.map((item) => {
      const eliminado =
        item.autorEliminado === true ||
        item.autorNombre === 'Usuario eliminado' ||
        !item.autorUid;
      const fotoAutor = !eliminado ? fotosAutores.get(item.autorUid) : null;

      return {
        id: item.id,
        solicitudId: item.solicitudId,
        rolDestino: item.rolDestino || 'prestador',
        autorNombre: eliminado
          ? 'Usuario eliminado'
          : item.autorNombre ||
            (rolConsultado === 'solicitante' ? 'Prestador' : 'Solicitante'),
        autorFotoUrl: fotoAutor?.fotoUrl ?? '',
        autorFotoBase64: fotoAutor?.fotoBase64 ?? '',
        estrellas: item.estrellas,
        comentario: item.comentario ?? '',
        tituloSolicitud: item.tituloSolicitud ?? '',
        categoria: item.categoria ?? '',
        creada: item.creada ?? null,
      };
    });

    const promedio =
      rolConsultado === 'solicitante'
        ? (receptor.promedioSolicitante ?? null)
        : (receptor.promedioPrestador ?? receptor.promedio ?? null);
    const totalCalificaciones =
      rolConsultado === 'solicitante'
        ? (receptor.totalCalificacionesSolicitante ?? 0)
        : (receptor.totalCalificacionesPrestador ??
          receptor.totalCalificaciones ??
          0);

    return {
      rol: rolConsultado,
      promedio,
      totalCalificaciones,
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

    // 2. Elimina todas las notificaciones y tokens de dispositivos asociados al UID
    const [notificacionesUsuario, dispositivosUsuario] =
      await Promise.all([
        this.listarTodo('notificaciones', 'uid', uid),
        this.listarTodo('dispositivos', 'uid', uid),
      ]);

    if (typeof this.almacen.delete === 'function') {
      for (const notif of notificacionesUsuario) {
        if (notif.id) {
          await this.almacen.delete(`notificaciones/${notif.id}`);
        }
      }
      for (const disp of dispositivosUsuario) {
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
    opciones = {},
  ) {
    const id = opciones.id ?? randomUUID();
    const registro = {
      id,
      adminUid: admin.uid,
      adminCorreo: admin.correo ?? null,
      accion,
      objetivoTipo,
      objetivoId,
      detalle,
      creada: opciones.creada ?? this.reloj().toISOString(),
    };

    if (opciones.transaccion) {
      opciones.transaccion.set(`acciones_admin/${id}`, registro);
      return registro;
    }

    await this.almacen.set(`acciones_admin/${id}`, registro);
    return registro;
  }

  /**
   * Consulta las preferencias privadas de notificaciones de solicitudes cercanas
   * del usuario autenticado (nunca expone coordenadas de terceros).
   */
  async obtenerPreferenciasNotificaciones(uid) {
    const usuario = (await this.almacen.get(`usuarios/${uid}`)) || {};
    const prefs = usuario.preferenciasNotificaciones;
    if (!prefs || typeof prefs !== 'object') {
      return {
        datos: {
          habilitadas: false,
          latitud: null,
          longitud: null,
          radioKm: 5,
          ultimaActualizacion: null,
        },
      };
    }

    return {
      datos: {
        habilitadas: prefs.habilitadas === true,
        latitud:
          typeof prefs.latitud === 'number' && Number.isFinite(prefs.latitud)
            ? prefs.latitud
            : null,
        longitud:
          typeof prefs.longitud === 'number' && Number.isFinite(prefs.longitud)
            ? prefs.longitud
            : null,
        radioKm: [2, 5, 10, 25, 50, 100].includes(Number(prefs.radioKm))
          ? Number(prefs.radioKm)
          : 5,
        ultimaActualizacion: prefs.ultimaActualizacion ?? null,
      },
    };
  }

  /**
   * Actualiza de forma segura y atómica las preferencias privadas de avisos
   * cercanos del usuario autenticado. Si `habilitadas === false`, elimina las
   * coordenadas remotas y desactiva el índice de búsqueda de destinatarios.
   */
  async actualizarPreferenciasNotificaciones(uid, datos = {}) {
    exigir(
      datos && typeof datos === 'object',
      'Faltan las preferencias de notificaciones.',
      400,
    );

    const radiosValidos = [2, 5, 10, 25, 50, 100];
    const fechaServidor = this.reloj().toISOString();

    return this.almacen.atomic(async (transaccion) => {
      const usuario = (await transaccion.get(`usuarios/${uid}`)) || {};
      exigir(
        !estaSuspendido(usuario, this.reloj()),
        'Esta cuenta está suspendida.',
        403,
      );

      const previas =
        usuario.preferenciasNotificaciones &&
        typeof usuario.preferenciasNotificaciones === 'object'
          ? usuario.preferenciasNotificaciones
          : {};

      const habilitadas =
        datos.habilitadas !== undefined
          ? datos.habilitadas
          : previas.habilitadas === true;
      exigir(
        typeof habilitadas === 'boolean',
        'El estado de notificaciones cercanas debe ser verdadero o falso.',
        400,
      );

      const radioValor =
        datos.radioKm !== undefined
          ? Number(datos.radioKm)
          : radiosValidos.includes(Number(previas.radioKm))
            ? Number(previas.radioKm)
            : 5;
      exigir(
        Number.isInteger(radioValor) && radiosValidos.includes(radioValor),
        'El radio de búsqueda debe ser 2, 5, 10, 25, 50 o 100 km.',
        400,
      );

      let latitud = null;
      let longitud = null;

      if (habilitadas) {
        const latRaw =
          datos.latitud !== undefined ? datos.latitud : previas.latitud;
        const lngRaw =
          datos.longitud !== undefined ? datos.longitud : previas.longitud;

        exigir(
          typeof latRaw === 'number' &&
            Number.isFinite(latRaw) &&
            latRaw >= -90 &&
            latRaw <= 90,
          'La latitud de referencia no es válida.',
          400,
        );
        exigir(
          typeof lngRaw === 'number' &&
            Number.isFinite(lngRaw) &&
            lngRaw >= -180 &&
            lngRaw <= 180,
          'La longitud de referencia no es válida.',
          400,
        );
        exigir(
          !(latRaw === 0 && lngRaw === 0),
          'Selecciona una ubicación de referencia válida.',
          400,
        );

        latitud = latRaw;
        longitud = lngRaw;
      }

      const preferenciasNotificaciones = {
        habilitadas,
        latitud,
        longitud,
        radioKm: radioValor,
        ultimaActualizacion: fechaServidor,
      };

      const actualizado = {
        ...usuario,
        uid: usuario.uid ?? uid,
        preferenciasNotificaciones,
        avisosCercanosActivos: habilitadas && latitud !== null && longitud !== null,
        fechaActualizacion: fechaServidor,
      };

      transaccion.set(`usuarios/${uid}`, actualizado);

      return { datos: preferenciasNotificaciones };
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
      creada: this.reloj().toISOString(),
      ...extra,
    });
  }

  /**
   * Notifica a prestadores elegibles por distancia geográfica exacta (Haversine),
   * radio configurado, categorías profesionales, disponibilidad, bloqueos y
   * solicitudes ocultas, con idempotencia atómica `notif_zona_<solicitudId>_<uid>`.
   *
   * Nota de política de roles: los usuarios con ambos roles que sean prestadores
   * aprobados (o administradores) con disponibilidad y avisos activos reciben
   * oportunidades de trabajo aunque su pestaña activa actual sea Solicitante.
   */
  async notificarPrestadoresZona(solicitud) {
    const ahora = this.reloj();
    const resumen = { notificadas: 0, omitidas: 0, erroresPush: 0 };

    // 14. La solicitud debe estar publicada, vigente y con coordenadas válidas.
    if (!solicitud || !solicitud.id || solicitud.estado !== 'Publicada') {
      return resumen;
    }
    const fechaServicio = Date.parse(solicitud.fechaServicio ?? '');
    if (Number.isFinite(fechaServicio) && fechaServicio <= ahora.getTime()) {
      return resumen;
    }
    const ubicacionSol = solicitud.ubicacion;
    if (
      !ubicacionSol ||
      typeof ubicacionSol.latitud !== 'number' ||
      typeof ubicacionSol.longitud !== 'number' ||
      !Number.isFinite(ubicacionSol.latitud) ||
      !Number.isFinite(ubicacionSol.longitud) ||
      ubicacionSol.latitud < -90 ||
      ubicacionSol.latitud > 90 ||
      ubicacionSol.longitud < -180 ||
      ubicacionSol.longitud > 180
    ) {
      return resumen;
    }

    const radiosValidos = new Set([2, 5, 10, 25, 50, 100]);

    // Consulta paginada exclusivamente de usuarios con avisos cercanos activos
    // (sin filtro por ciudad ni recorte arbitrario de 200 candidatos).
    const [candidatos, bloqueosDelSol, bloqueosAlSol, ocultasSolicitud] =
      await Promise.all([
        this.listarTodo('usuarios', 'avisosCercanosActivos', true),
        this.listarTodo('bloqueos', 'uid', solicitud.solicitanteUid),
        this.listarTodo('bloqueos', 'destino', solicitud.solicitanteUid),
        this.listarTodo('ocultas', 'solicitudId', solicitud.id),
      ]);

    const bloqueadosPorSolicitante = new Set(
      bloqueosDelSol.map((b) => b.destino).filter(Boolean),
    );
    const bloquearonAlSolicitante = new Set(
      bloqueosAlSol.map((b) => b.uid).filter(Boolean),
    );
    const ocultaronSolicitud = new Set(
      ocultasSolicitud.map((o) => o.uid).filter(Boolean),
    );

    const elegibles = [];

    for (const u of candidatos) {
      const uidDestino = u.id ?? u.uid;
      if (!uidDestino || uidDestino === solicitud.solicitanteUid) {
        resumen.omitidas += 1;
        continue;
      }
      if (u.eliminado === true) {
        resumen.omitidas += 1;
        continue;
      }
      if (!(esProveedorAprobado(u) || u.esAdmin === true)) {
        resumen.omitidas += 1;
        continue;
      }
      if (!estaDisponibleParaTrabajar(u)) {
        resumen.omitidas += 1;
        continue;
      }
      if (estaSuspendido(u, ahora)) {
        resumen.omitidas += 1;
        continue;
      }
      if (
        bloqueadosPorSolicitante.has(uidDestino) ||
        bloquearonAlSolicitante.has(uidDestino) ||
        ocultaronSolicitud.has(uidDestino)
      ) {
        resumen.omitidas += 1;
        continue;
      }

      const prefs = u.preferenciasNotificaciones;
      if (!prefs || prefs.habilitadas !== true) {
        resumen.omitidas += 1;
        continue;
      }
      const radioKm = Number(prefs.radioKm);
      if (!Number.isInteger(radioKm) || !radiosValidos.has(radioKm)) {
        resumen.omitidas += 1;
        continue;
      }
      const lat = prefs.latitud;
      const lng = prefs.longitud;
      if (
        typeof lat !== 'number' ||
        typeof lng !== 'number' ||
        !Number.isFinite(lat) ||
        !Number.isFinite(lng) ||
        lat < -90 ||
        lat > 90 ||
        lng < -180 ||
        lng > 180 ||
        (lat === 0 && lng === 0)
      ) {
        resumen.omitidas += 1;
        continue;
      }

      // 8. Coincidencia de categoría profesional (independiente de filtros temporales).
      if (
        Array.isArray(u.categorias) &&
        u.categorias.length > 0 &&
        !u.categorias.includes(solicitud.categoria)
      ) {
        resumen.omitidas += 1;
        continue;
      }

      // 9. Distancia geográfica exacta (Haversine sin redondear).
      const distExactaKm = distanciaKm(
        { latitud: lat, longitud: lng },
        { latitud: ubicacionSol.latitud, longitud: ubicacionSol.longitud },
      );
      if (!Number.isFinite(distExactaKm) || distExactaKm > radioKm) {
        resumen.omitidas += 1;
        continue;
      }

      elegibles.push({ uid: uidDestino, distanciaKm: distExactaKm });
    }

    const montoUsd = ((Number(solicitud.montoCentavos) || 0) / 100)
      .toFixed(2)
      .replace('.', ',');
    const ahoraIso = ahora.toISOString();

    // 1. Registrar notificaciones internas de forma atómica e idempotente.
    const creadasParaPush = [];
    for (const { uid: uidDestino, distanciaKm: dist } of elegibles) {
      const notifId = `notif_zona_${solicitud.id}_${uidDestino}`;
      const ruta = `notificaciones/${notifId}`;
      const distMostrar = dist.toFixed(1).replace('.', ',');
      const mensaje = `${solicitud.titulo} · $${montoUsd} · A ${distMostrar} km`;

      const creada = await this.almacen.atomic(async (transaccion) => {
        const existente = await transaccion.get(ruta);
        if (existente) return null;

        const docNotif = {
          id: notifId,
          uid: uidDestino,
          destinatarioUid: uidDestino,
          solicitudId: solicitud.id,
          servicioTitulo: solicitud.titulo ?? '',
          categoria: solicitud.categoria ?? '',
          distanciaKm: Number(dist.toFixed(1)),
          tipo: 'nueva_solicitud_zona',
          titulo: 'Nueva solicitud cerca de ti',
          mensaje,
          leida: false,
          fechaLectura: null,
          pushEstado: 'pendiente',
          creada: ahoraIso,
        };
        transaccion.set(ruta, docNotif);
        return docNotif;
      });

      if (!creada) {
        resumen.omitidas += 1;
        continue;
      }

      resumen.notificadas += 1;
      creadasParaPush.push({ ruta, creada });
    }

    // 2. Entrega push acotada por lotes (concurrencia máxima 10) si hay enviador inyectado.
    if (this.notificadorPush && creadasParaPush.length > 0) {
      const tamanoLote = 10;
      for (let i = 0; i < creadasParaPush.length; i += tamanoLote) {
        const lote = creadasParaPush.slice(i, i + tamanoLote);
        await Promise.allSettled(
          lote.map(async ({ ruta, creada }) => {
            try {
              const enviado = await this.notificadorPush(creada);
              if (enviado === true) {
                await this.almacen.set(ruta, {
                  ...creada,
                  pushEstado: 'enviada',
                });
              }
            } catch (errorPush) {
              resumen.erroresPush += 1;
              await this.almacen
                .set(ruta, {
                  ...creada,
                  pushEstado: 'error',
                  pushError: String(
                    errorPush?.message ?? 'Error de entrega push',
                  ),
                })
                .catch(() => {});
            }
          }),
        );
      }
    }

    return resumen;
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

  // ---------------------------------------------------------------------------
  // Reclamos de servicios (etapa básica: creación, consulta y resolución)
  // ---------------------------------------------------------------------------

  async crearReclamo(uid, solicitudId, datos = {}) {
    await this.perfil(uid);

    exigir(
      datos && typeof datos === 'object',
      'Faltan los datos del reclamo.',
      400,
    );

    const motivo =
      typeof datos.motivo === 'string' ? datos.motivo.trim() : '';
    exigir(
      SET_MOTIVOS_RECLAMO_VALIDOS.has(motivo),
      'Selecciona un motivo de reclamo válido.',
      400,
    );

    const descripcion = texto(datos.descripcion, 'Descripción', 15, 1000);
    const ahoraIso = this.reloj().toISOString();

    return this.almacen.atomic(async (transaccion) => {
      const solicitud = await transaccion.get(`solicitudes/${solicitudId}`);
      exigir(solicitud, 'La solicitud no existe.', 404);

      exigir(
        typeof solicitud.prestadorUid === 'string' &&
          solicitud.prestadorUid.trim().length > 0,
        'Solo puedes reclamar un servicio con un prestador asignado.',
        409,
      );

      exigir(
        typeof solicitud.solicitanteUid === 'string' &&
          solicitud.solicitanteUid.trim().length > 0,
        'Este servicio no tiene una contraparte identificable.',
        409,
      );

      exigir(
        ESTADOS_SERVICIO_RECLAMABLES.has(solicitud.estado),
        'Este servicio no se encuentra en un estado que permita reclamos.',
        409,
      );

      const esSolicitante = solicitud.solicitanteUid === uid;
      const esPrestador = solicitud.prestadorUid === uid;

      exigir(
        esSolicitante || esPrestador,
        'Solo los participantes del servicio pueden presentar un reclamo.',
        403,
      );

      const claveActivo = `reclamos_activos/${solicitudId}_${uid}`;
      const activo = await transaccion.get(claveActivo);
      exigir(
        !activo,
        'Ya tienes un reclamo abierto para este servicio.',
        409,
      );

      const id = randomUUID();
      const reclamo = {
        id,
        solicitudId,
        autorUid: uid,
        rolAutor: esSolicitante ? 'solicitante' : 'prestador',
        solicitanteUid: solicitud.solicitanteUid,
        prestadorUid: solicitud.prestadorUid,
        motivo,
        descripcion,
        estado: 'abierto',
        justificacionAdmin: null,
        atendidoPor: null,
        creadoEn: ahoraIso,
        actualizadoEn: ahoraIso,
        atendidoEn: null,
      };

      transaccion.set(`reclamos/${id}`, reclamo);
      transaccion.set(claveActivo, {
        reclamoId: id,
        solicitudId,
        autorUid: uid,
        creadoEn: ahoraIso,
      });

      return { datos: vistaReclamoAutor(reclamo) };
    });
  }

  async listarMisReclamosDeServicio(uid, solicitudId) {
    await this.perfil(uid);

    const solicitud = await this.almacen.get(`solicitudes/${solicitudId}`);
    exigir(solicitud, 'La solicitud no existe.', 404);

    const esParticipante =
      solicitud.solicitanteUid === uid || solicitud.prestadorUid === uid;
    exigir(
      esParticipante,
      'No tienes autorización para consultar los reclamos de este servicio.',
      403,
    );

    const todos = await this.listarTodo('reclamos', 'solicitudId', solicitudId);
    const propios = todos
      .filter((reclamo) => reclamo.autorUid === uid)
      .sort((a, b) => {
        const cmpFecha = String(b.creadoEn || '').localeCompare(
          String(a.creadoEn || ''),
        );
        if (cmpFecha !== 0) return cmpFecha;
        return String(b.id || '').localeCompare(String(a.id || ''));
      })
      .map(vistaReclamoAutor);

    return { datos: propios };
  }

  async _enriquecerReclamosAdmin(lista) {
    if (!lista.length) return [];

    const solicitudIds = [...new Set(lista.map((r) => r.solicitudId).filter(Boolean))];
    const userUids = [
      ...new Set(
        lista
          .flatMap((r) => [r.solicitanteUid, r.prestadorUid, r.autorUid])
          .filter(Boolean),
      ),
    ];

    const [solicitudesArr, usuariosArr] = await Promise.all([
      Promise.all(
        solicitudIds.map(async (id) => [
          id,
          await this.almacen.get(`solicitudes/${id}`),
        ]),
      ),
      Promise.all(
        userUids.map(async (uid) => [
          uid,
          await this.almacen.get(`usuarios/${uid}`),
        ]),
      ),
    ]);

    const solicitudes = new Map(solicitudesArr);
    const usuarios = new Map(usuariosArr);

    return lista.map((reclamo) => {
      const solicitud = solicitudes.get(reclamo.solicitudId) ?? null;
      const solicitante = usuarios.get(reclamo.solicitanteUid) ?? null;
      const prestador = usuarios.get(reclamo.prestadorUid) ?? null;
      const autor = usuarios.get(reclamo.autorUid) ?? null;

      return {
        ...reclamo,
        solicitanteNombre: solicitante?.nombre ?? null,
        prestadorNombre: prestador?.nombre ?? null,
        autorNombre: autor?.nombre ?? null,
        servicioTitulo: solicitud?.titulo ?? null,
        servicioEstado: solicitud?.estado ?? null,
        comisionEstado: solicitud?.comisionEstado ?? null,
        comisionRetenidaCentavos: solicitud?.comisionRetenidaCentavos ?? 0,
        servicio: solicitud
          ? {
              id: solicitud.id ?? reclamo.solicitudId,
              titulo: solicitud.titulo ?? null,
              categoria: solicitud.categoria ?? null,
              estado: solicitud.estado ?? null,
              montoCentavos: solicitud.montoCentavos ?? null,
              fechaServicio: solicitud.fechaServicio ?? null,
              finalizacionSolicitada: solicitud.finalizacionSolicitada === true,
              comisionEstado: solicitud.comisionEstado ?? null,
              comisionRetenidaCentavos: solicitud.comisionRetenidaCentavos ?? 0,
            }
          : null,
      };
    });
  }

  async obtenerReclamo(uid, reclamoId, opciones = {}) {
    const esAdmin = opciones.esAdmin === true;
    if (!esAdmin) {
      await this.perfil(uid);
    }

    const reclamo = await this.almacen.get(`reclamos/${reclamoId}`);
    exigir(reclamo, 'El reclamo no existe.', 404);

    exigir(
      esAdmin || reclamo.autorUid === uid,
      'No tienes autorización para consultar este reclamo.',
      403,
    );

    if (esAdmin) {
      const [enriquecido] = await this._enriquecerReclamosAdmin([reclamo]);
      return { datos: enriquecido };
    }

    return { datos: vistaReclamoAutor(reclamo) };
  }

  async listarReclamosAdmin(filtros = {}) {
    const estado =
      filtros.estado == null || String(filtros.estado).trim() === ''
        ? 'abierto'
        : String(filtros.estado).trim();

    exigir(
      ESTADOS_RECLAMO.has(estado),
      'El estado del filtro de reclamos no es válido.',
      400,
    );

    const limite =
      filtros.limite == null || String(filtros.limite).trim() === ''
        ? 20
        : Number(filtros.limite);

    exigir(
      Number.isInteger(limite) && limite >= 1 && limite <= 50,
      'El límite de paginación no es válido.',
      400,
    );

    let cursorNormalizado = null;
    let cursorFecha = null;
    let cursorId = null;

    if (filtros.cursor != null && String(filtros.cursor).trim() !== '') {
      const partes = String(filtros.cursor).split('|');
      exigir(
        partes.length === 2 && partes[0] && partes[1],
        'El cursor de paginación no es válido.',
        400,
      );
      cursorFecha = partes[0];
      cursorId = partes[1];
      cursorNormalizado = `${cursorFecha}|${cursorId}`;
    }

    let pagina;
    let siguienteCursor;

    if (typeof this.almacen.listReclamosAdmin === 'function') {
      const resultado = await this.almacen.listReclamosAdmin(
        estado,
        cursorNormalizado,
        limite,
      );
      pagina = resultado.datos || [];
      siguienteCursor = resultado.siguienteCursor ?? null;
    } else {
      const todos = (await this.listarTodo('reclamos', 'estado', estado)).sort(
        (a, b) => {
          const cmpFecha = String(b.creadoEn || '').localeCompare(
            String(a.creadoEn || ''),
          );
          if (cmpFecha !== 0) return cmpFecha;
          return String(b.id || '').localeCompare(String(a.id || ''));
        },
      );

      let filtrados = todos;
      if (cursorFecha && cursorId) {
        filtrados = todos.filter(
          (item) =>
            String(item.creadoEn || '') < cursorFecha ||
            (String(item.creadoEn || '') === cursorFecha &&
              String(item.id || '') < cursorId),
        );
      }

      pagina = filtrados.slice(0, limite);
      const ultimo = pagina.at(-1);
      siguienteCursor =
        filtrados.length > limite && pagina.length === limite && ultimo
          ? `${ultimo.creadoEn}|${ultimo.id}`
          : null;
    }

    const datos = await this._enriquecerReclamosAdmin(pagina);
    return { datos, siguienteCursor };
  }

  async atenderReclamoAdmin(admin, reclamoId, datos = {}) {
    exigir(
      datos && typeof datos === 'object',
      'Faltan los datos para atender el reclamo.',
      400,
    );

    const estado =
      typeof datos.estado === 'string' ? datos.estado.trim() : '';
    exigir(
      ESTADOS_RECLAMO_CERRADO.has(estado),
      'El estado del reclamo debe ser "resuelto" o "rechazado".',
      400,
    );

    const justificacion = texto(
      datos.justificacionAdmin ?? datos.justificacion,
      'Justificación administrativa',
      10,
      1000,
    );

    const requiereOperativaExplicita =
      datos.requiereResolucionOperativa === true ||
      datos.cerrarServicio === true ||
      datos.liberarComision === true ||
      datos.modificarComision === true ||
      (datos.accionComision != null &&
        String(datos.accionComision).trim() !== '' &&
        String(datos.accionComision).trim() !== 'ninguna');

    exigir(
      !requiereOperativaExplicita,
      'Este reclamo requiere cerrar un servicio o modificar una comisión; debe permanecer abierto hasta la siguiente etapa.',
      409,
    );

    const ahoraIso = this.reloj().toISOString();

    const actualizado = await this.almacen.atomic(async (transaccion) => {
      const actual = await transaccion.get(`reclamos/${reclamoId}`);
      exigir(actual, 'El reclamo no existe.', 404);
      exigir(
        actual.estado === 'abierto',
        'Este reclamo ya fue atendido.',
        409,
      );

      const solicitud = await transaccion.get(
        `solicitudes/${actual.solicitudId}`,
      );

      if (
        estado === 'resuelto' &&
        solicitud &&
        solicitud.estado === 'En Proceso' &&
        solicitud.finalizacionSolicitada === true
      ) {
        throw new ErrorHelpi(
          409,
          'El servicio continúa bloqueado pendiente de resolución operativa; el reclamo debe permanecer abierto.',
        );
      }

      const nuevo = {
        ...actual,
        estado,
        justificacionAdmin: justificacion,
        atendidoPor: admin.uid,
        atendidoEn: ahoraIso,
        actualizadoEn: ahoraIso,
      };

      transaccion.set(`reclamos/${reclamoId}`, nuevo);
      transaccion.delete(
        `reclamos_activos/${actual.solicitudId}_${actual.autorUid}`,
      );

      await this.registrarAccionAdmin(
        admin,
        estado === 'resuelto' ? 'reclamo_resuelto' : 'reclamo_rechazado',
        'reclamo',
        reclamoId,
        {
          reclamoId,
          solicitudId: actual.solicitudId,
          decision: estado,
          justificacionAdmin: justificacion,
          motivo: actual.motivo,
          autorUid: actual.autorUid,
          rolAutor: actual.rolAutor,
        },
        {
          transaccion,
          id: `accion_reclamo_${reclamoId}`,
          creada: ahoraIso,
        },
      );

      return nuevo;
    });

    return { correcto: true, datos: actualizado };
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
  // Chat entre solicitante y prestador
  //
  // Un chat por servicio y por prestador: chats/{solicitudId}_{prestadorUid}.
  // Así, si el servicio se republica y lo toma otro prestador, empieza un chat
  // nuevo y el anterior no se mezcla. Se guardan los últimos 300 mensajes.
  // ---------------------------------------------------------------------------

  /** Valida que el usuario participe en el servicio y devuelve el contexto del chat. */
  async contextoChat(uid, solicitudId) {
    await this.perfil(uid);

    const solicitud = await this.almacen.get(`solicitudes/${solicitudId}`);
    exigir(solicitud, 'La solicitud no existe.', 404);

    const esSolicitante = solicitud.solicitanteUid === uid;
    const esPrestador = Boolean(solicitud.prestadorUid) && solicitud.prestadorUid === uid;
    exigir(esSolicitante || esPrestador, 'No participas en este servicio.', 403);

    exigir(
      Boolean(solicitud.prestadorUid),
      'El chat se habilita cuando un prestador acepta la solicitud.',
      409,
    );

    return {
      solicitud,
      chatId: `${solicitud.id ?? solicitudId}_${solicitud.prestadorUid}`,
      otroUid: esSolicitante ? solicitud.prestadorUid : solicitud.solicitanteUid,
      puedeEscribir: ESTADOS_CHAT_ABIERTO.has(solicitud.estado),
    };
  }

  async obtenerChat(uid, solicitudId, consulta = {}) {
    const contexto = await this.contextoChat(uid, solicitudId);
    const chat = (await this.almacen.get(`chats/${contexto.chatId}`)) ?? {};
    const mensajes = Array.isArray(chat.mensajes) ? chat.mensajes : [];

    // Para consultar cada pocos segundos: solo los mensajes nuevos.
    const desde = String(consulta.desde ?? '').trim();
    const fechaDesde = desde ? new Date(desde) : null;
    const nuevos =
      fechaDesde && !Number.isNaN(fechaDesde.getTime())
        ? mensajes.filter((m) => new Date(m.creadoEn) > fechaDesde)
        : mensajes;

    const datos = {
      solicitudId: contexto.solicitud.id ?? solicitudId,
      titulo: contexto.solicitud.titulo ?? 'Servicio',
      estado: contexto.solicitud.estado,
      puedeEscribir: contexto.puedeEscribir,
      otroUid: contexto.otroUid,
      noLeidos: chat.noLeidos?.[uid] ?? 0,
      mensajes: nuevos,
    };

    if (!fechaDesde) {
      const otro = await this.almacen.get(`usuarios/${contexto.otroUid}`);
      datos.otroNombre = otro?.nombre ?? 'Usuario de Helpi';
      datos.otroFoto = otro?.fotoUrl ?? otro?.foto ?? null;
    }

    return { datos };
  }

  async enviarMensajeChat(uid, solicitudId, datos = {}) {
    const contenido = texto(datos.texto, 'El mensaje', 1, 1000);
    const contexto = await this.contextoChat(uid, solicitudId);

    exigir(
      contexto.puedeEscribir,
      contexto.solicitud.estado === 'Cancelada'
        ? 'El chat está cerrado porque el servicio se canceló.'
        : 'El chat está cerrado porque el servicio ya terminó.',
      409,
    );

    const [bloqueoMio, bloqueoDelOtro] = await Promise.all([
      this.almacen.get(`bloqueos/${uid}_${contexto.otroUid}`),
      this.almacen.get(`bloqueos/${contexto.otroUid}_${uid}`),
    ]);
    exigir(
      !bloqueoMio && !bloqueoDelOtro,
      'No puedes enviar mensajes porque uno de los dos bloqueó al otro.',
      403,
    );

    const ahora = this.reloj();
    const ahoraIso = ahora.toISOString();
    const mensaje = {
      id: `msg_${randomUUID()}`,
      autorUid: uid,
      texto: contenido,
      creadoEn: ahoraIso,
    };

    let estabaAlDia = false;

    await this.almacen.atomic(async (t) => {
      const chat = (await t.get(`chats/${contexto.chatId}`)) ?? {};
      const mensajes = Array.isArray(chat.mensajes) ? chat.mensajes : [];

      // Antispam: máximo 10 mensajes en 20 segundos por persona.
      const recientes = mensajes.filter(
        (m) =>
          m.autorUid === uid &&
          ahora.getTime() - new Date(m.creadoEn).getTime() < 20000,
      );
      exigir(recientes.length < 10, 'Estás enviando mensajes muy rápido. Espera unos segundos.', 429);

      const noLeidos = { ...(chat.noLeidos ?? {}) };
      estabaAlDia = !(noLeidos[contexto.otroUid] > 0);
      noLeidos[contexto.otroUid] = (noLeidos[contexto.otroUid] ?? 0) + 1;
      noLeidos[uid] = 0;

      t.set(`chats/${contexto.chatId}`, {
        id: contexto.chatId,
        solicitudId: contexto.solicitud.id ?? solicitudId,
        titulo: contexto.solicitud.titulo ?? 'Servicio',
        solicitanteUid: contexto.solicitud.solicitanteUid,
        prestadorUid: contexto.solicitud.prestadorUid,
        creadoEn: chat.creadoEn ?? ahoraIso,
        actualizadoEn: ahoraIso,
        totalMensajes: (chat.totalMensajes ?? mensajes.length) + 1,
        mensajes: [...mensajes, mensaje].slice(-MAXIMO_MENSAJES_CHAT),
        noLeidos,
        ultimoMensaje: {
          texto: contenido.slice(0, 120),
          autorUid: uid,
          creadoEn: ahoraIso,
        },
      });
    });

    // Un aviso (y push) por tanda: solo si el otro tenía todo leído.
    if (estabaAlDia) {
      const autor = await this.almacen.get(`usuarios/${uid}`);
      await this.notificar(
        contexto.otroUid,
        'mensaje_chat',
        `Mensaje de ${autor?.nombre ?? 'tu contraparte'}`,
        contenido.length > 100 ? `${contenido.slice(0, 100)}…` : contenido,
        {
          solicitudId: contexto.solicitud.id ?? solicitudId,
          servicioTitulo: contexto.solicitud.titulo ?? null,
        },
      );
    }

    return { datos: mensaje };
  }

  async marcarChatLeido(uid, solicitudId) {
    const contexto = await this.contextoChat(uid, solicitudId);

    await this.almacen.atomic(async (t) => {
      const chat = await t.get(`chats/${contexto.chatId}`);
      if (!chat || !(chat.noLeidos?.[uid] > 0)) return;
      t.set(`chats/${contexto.chatId}`, {
        ...chat,
        noLeidos: { ...chat.noLeidos, [uid]: 0 },
      });
    });

    return { correcto: true };
  }

  /** Conversaciones del usuario, la más reciente primero. */
  async misChats(uid) {
    await this.perfil(uid);

    const [comoSolicitante, comoPrestador] = await Promise.all([
      this.listarTodo('chats', 'solicitanteUid', uid),
      this.listarTodo('chats', 'prestadorUid', uid),
    ]);

    const vistos = new Set();
    const chats = [...comoSolicitante, ...comoPrestador]
      .filter((c) => c.id && !vistos.has(c.id) && vistos.add(c.id))
      .sort((a, b) => String(b.actualizadoEn ?? '').localeCompare(String(a.actualizadoEn ?? '')));

    const nombres = new Map();
    for (const chat of chats) {
      const otro = chat.solicitanteUid === uid ? chat.prestadorUid : chat.solicitanteUid;
      if (otro && !nombres.has(otro)) {
        nombres.set(otro, (await this.almacen.get(`usuarios/${otro}`))?.nombre ?? 'Usuario de Helpi');
      }
    }

    const datos = chats.map((chat) => {
      const otroUid = chat.solicitanteUid === uid ? chat.prestadorUid : chat.solicitanteUid;
      return {
        solicitudId: chat.solicitudId,
        titulo: chat.titulo ?? 'Servicio',
        otroUid,
        otroNombre: nombres.get(otroUid) ?? 'Usuario de Helpi',
        miRol: chat.solicitanteUid === uid ? 'solicitante' : 'prestador',
        ultimoMensaje: chat.ultimoMensaje ?? null,
        noLeidos: chat.noLeidos?.[uid] ?? 0,
        actualizadoEn: chat.actualizadoEn ?? null,
      };
    });

    return {
      datos,
      totalNoLeidos: datos.reduce((suma, c) => suma + (c.noLeidos || 0), 0),
    };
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
    const acreditadas = recargas
      .filter((r) => r.estado === 'acreditada')
      .sort((a, b) =>
        String(b.acreditadaEn || b.creada || '').localeCompare(
          String(a.acreditadaEn || a.creada || ''),
        ),
      );
    const ultimaAcreditada = acreditadas[0]
      ? {
          id: acreditadas[0].id,
          montoCentavos:
            acreditadas[0].montoPagadoCentavos ?? acreditadas[0].montoCentavos ?? 0,
          acreditadaEn: acreditadas[0].acreditadaEn ?? acreditadas[0].creada ?? null,
        }
      : null;

    return {
      disponibleCentavos: billetera.disponibleCentavos ?? 0,
      retenidoCentavos: billetera.retenidoCentavos ?? 0,
      totalRecargadoCentavos: billetera.totalRecargadoCentavos ?? 0,
      totalComisionesCentavos: billetera.totalComisionesCentavos ?? 0,
      comisionPorcentaje: (await this.configuracion()).comisionPorcentaje,
      recargaMinimaCentavos: RECARGA_MINIMA_CENTAVOS,
      recargaMaximaCentavos: RECARGA_MAXIMA_CENTAVOS,
      recargasPendientes: recargas.filter(
        (r) => r.estado === 'pendiente' || r.estado === 'en_procesamiento',
      ).length,
      ultimaRecargaAcreditada: ultimaAcreditada,
      movimientos,
    };
  }

  /**
   * Prepara una sesión de Stripe Checkout (modo de prueba) para recargar saldo.
   * El saldo se acredita únicamente cuando Stripe confirma el pago.
   */
  async crearRecarga(
    uid,
    montoCentavos,
    pasarela,
    { appUrl, servidorUrl, correo, plataforma = 'web' } = {},
  ) {
    exigir(
      pasarela,
      'Las recargas no están disponibles en este momento.',
      503,
    );
    exigir(
      Number.isInteger(montoCentavos) &&
        montoCentavos >= RECARGA_MINIMA_CENTAVOS &&
        montoCentavos <= RECARGA_MAXIMA_CENTAVOS,
      `La recarga debe ser entre ${dolares(RECARGA_MINIMA_CENTAVOS)} y ${dolares(RECARGA_MAXIMA_CENTAVOS)}.`,
    );

    await this.perfil(uid);

    const origenPlataforma =
      String(plataforma || 'web').trim().toLowerCase() === 'android'
        ? 'android'
        : 'web';
    const servidor = String(servidorUrl || 'http://localhost:3000').replace(/\/+$/, '');

    // Identificador único de transacción para conciliar la recarga.
    const id = `HLP${Date.now().toString(36)}${randomUUID().slice(0, 6)}`.toUpperCase();
    const cancelacionUrl = `${servidor}/api/stripe/cancelado?clientTransactionId=${encodeURIComponent(id)}`;

    const pago = await pasarela.preparar({
      clientTransactionId: id,
      montoCentavos,
      responseUrl: `${servidor}/api/stripe/respuesta`,
      cancellationUrl: cancelacionUrl,
      referencia: 'Recarga de saldo Helpi',
      correo: correo ?? null,
      uid,
      plataforma: origenPlataforma,
    });

    exigir(pago?.url, 'La pasarela de pago no devolvió el enlace de pago.', 502);

    const ahoraIso = this.reloj().toISOString();
    await this.almacen.set(`recargas/${id}`, {
      id,
      uid,
      montoCentavos,
      moneda: 'usd',
      plataforma: origenPlataforma,
      pasarela: pasarela.modo ?? 'stripe',
      paymentId: pago.paymentId ?? null,
      sessionId: pago.paymentId ?? null,
      estado: 'pendiente',
      creada: ahoraIso,
      actualizadaEn: ahoraIso,
    });

    return {
      id,
      sessionId: pago.paymentId ?? null,
      plataforma: origenPlataforma,
      url: pago.url,
      urlApp: pago.urlApp ?? null,
    };
  }

  /**
   * Función única de evaluación y acreditación idempotente de recargas de Stripe.
   * Reutilizada por el retorno del navegador, el webhook oficial y la sincronización manual.
   */
  async procesarEstadoRecargaDesdeStripe(
    clientTransactionId,
    respuesta,
    { pasarela = null, origen = 'retorno' } = {},
  ) {
    const id = String(clientTransactionId || '').trim();
    if (!id || !respuesta) {
      return { acreditada: false, motivo: 'datos_invalidos', estado: null };
    }

    const recarga = await this.almacen.get(`recargas/${id}`);
    if (!recarga) {
      return { acreditada: false, motivo: 'no_existe', estado: null };
    }

    if (recarga.estado === 'acreditada') {
      return {
        acreditada: false,
        motivo: 'ya_acreditada',
        estado: 'acreditada',
        recargaId: id,
        plataforma: recarga.plataforma ?? 'web',
      };
    }

    const ahoraIso = this.reloj().toISOString();
    const sessionIdRegistrada = recarga.sessionId ?? recarga.paymentId ?? null;
    const sessionIdRecibida = respuesta.sessionId ? String(respuesta.sessionId) : null;

    // 1) Validar que la sesión corresponda a la recarga (si ya tenemos sessionId registrada).
    if (
      sessionIdRegistrada &&
      sessionIdRecibida &&
      sessionIdRegistrada !== sessionIdRecibida
    ) {
      await this.almacen.set(`recargas/${id}`, {
        ...recarga,
        estado: 'requiere_revision',
        mensajePasarela: 'Identificador de sesión no coincide con la recarga.',
        actualizadaEn: ahoraIso,
      });
      return {
        acreditada: false,
        motivo: 'sesion_no_coincide',
        estado: 'requiere_revision',
        recargaId: id,
        plataforma: recarga.plataforma ?? 'web',
      };
    }

    // 2) Validar clientTransactionId y propietario.
    if (
      respuesta.clientTransactionId &&
      String(respuesta.clientTransactionId) !== id
    ) {
      await this.almacen.set(`recargas/${id}`, {
        ...recarga,
        estado: 'requiere_revision',
        mensajePasarela: 'Referencia de recarga no coincide.',
        actualizadaEn: ahoraIso,
      });
      return {
        acreditada: false,
        motivo: 'referencia_no_coincide',
        estado: 'requiere_revision',
        recargaId: id,
        plataforma: recarga.plataforma ?? 'web',
      };
    }

    if (respuesta.uidMetadata && String(respuesta.uidMetadata) !== recarga.uid) {
      await this.almacen.set(`recargas/${id}`, {
        ...recarga,
        estado: 'requiere_revision',
        mensajePasarela: 'El propietario de la sesión no coincide.',
        actualizadaEn: ahoraIso,
      });
      return {
        acreditada: false,
        motivo: 'usuario_no_coincide',
        estado: 'requiere_revision',
        recargaId: id,
        plataforma: recarga.plataforma ?? 'web',
      };
    }

    // 3) Nunca acreditar pagos en modo producción (livemode=true).
    if (respuesta.livemode === true) {
      await this.almacen.set(`recargas/${id}`, {
        ...recarga,
        estado: 'requiere_revision',
        mensajePasarela: 'Se bloqueó una sesión fuera del modo de prueba.',
        actualizadaEn: ahoraIso,
      });
      return {
        acreditada: false,
        motivo: 'entorno_no_permitido',
        estado: 'requiere_revision',
        recargaId: id,
        plataforma: recarga.plataforma ?? 'web',
      };
    }

    // Determinar estado real informado por Stripe.
    const estadoNormalizado =
      respuesta.estadoNormalizado ??
      (respuesta.statusCode === 3 && respuesta.transactionStatus === 'Approved'
        ? 'acreditable'
        : respuesta.transactionStatus === 'Pending'
        ? 'en_procesamiento'
        : respuesta.transactionStatus === 'Expired'
        ? 'vencida'
        : 'rechazada');

    if (estadoNormalizado === 'pendiente' || estadoNormalizado === 'en_procesamiento') {
      const nuevoEstado =
        estadoNormalizado === 'en_procesamiento' ? 'en_procesamiento' : 'pendiente';
      if (recarga.estado !== nuevoEstado) {
        await this.almacen.set(`recargas/${id}`, {
          ...recarga,
          estado: nuevoEstado,
          sessionId: sessionIdRecibida ?? sessionIdRegistrada,
          mensajePasarela: respuesta.message ?? null,
          actualizadaEn: ahoraIso,
        });
      }
      return {
        acreditada: false,
        motivo: nuevoEstado === 'en_procesamiento' ? 'en_procesamiento' : 'pendiente',
        estado: nuevoEstado,
        recargaId: id,
        plataforma: recarga.plataforma ?? 'web',
      };
    }

    if (estadoNormalizado === 'vencida' || estadoNormalizado === 'rechazada') {
      const nuevoEstado = estadoNormalizado === 'vencida' ? 'vencida' : 'rechazada';
      await this.almacen.set(`recargas/${id}`, {
        ...recarga,
        estado: nuevoEstado,
        sessionId: sessionIdRecibida ?? sessionIdRegistrada,
        transaccionId: respuesta.transactionId ?? sessionIdRecibida ?? null,
        mensajePasarela: respuesta.message ?? respuesta.transactionStatus ?? null,
        actualizadaEn: ahoraIso,
      });
      return {
        acreditada: false,
        motivo: nuevoEstado === 'vencida' ? 'vencida' : 'no_aprobada',
        estado: nuevoEstado,
        recargaId: id,
        plataforma: recarga.plataforma ?? 'web',
      };
    }

    // 4) Para acreditar: validar moneda USD y monto exacto.
    const moneda = String(respuesta.currency || 'usd').toLowerCase();
    if (moneda !== 'usd') {
      await this.almacen.set(`recargas/${id}`, {
        ...recarga,
        estado: 'requiere_revision',
        mensajePasarela: `Moneda inválida recibida desde Stripe: ${moneda}.`,
        actualizadaEn: ahoraIso,
      });
      return {
        acreditada: false,
        motivo: 'moneda_invalida',
        estado: 'requiere_revision',
        recargaId: id,
        plataforma: recarga.plataforma ?? 'web',
      };
    }

    const monto = Number(respuesta.amount);
    if (!Number.isInteger(monto) || monto <= 0 || monto !== recarga.montoCentavos) {
      await this.almacen.set(`recargas/${id}`, {
        ...recarga,
        estado: 'requiere_revision',
        mensajePasarela: 'El monto pagado en Stripe no coincide con el monto solicitado.',
        actualizadaEn: ahoraIso,
      });
      return {
        acreditada: false,
        motivo: 'monto_no_coincide',
        estado: 'requiere_revision',
        recargaId: id,
        plataforma: recarga.plataforma ?? 'web',
      };
    }

    // 5) Acreditación atómica e idempotente en Firestore.
    return this.almacen
      .atomic(async (t) => {
        const actual = await t.get(`recargas/${id}`);
        if (actual?.estado === 'acreditada') {
          return {
            acreditada: false,
            motivo: 'ya_acreditada',
            estado: 'acreditada',
            recargaId: id,
            plataforma: (actual ?? recarga).plataforma ?? 'web',
          };
        }

        const billetera =
          (await t.get(`billeteras/${recarga.uid}`)) ?? billeteraVacia(recarga.uid);
        const instanteIso = this.reloj().toISOString();
        const nombrePasarela = pasarela?.nombre ?? 'Stripe';

        this.registrarMovimientoBilletera(t, billetera, {
          tipo: 'recarga',
          idMovimiento: `recarga_${id}`,
          referencia: id,
          autorizacion: respuesta.authorizationCode ?? null,
          medioPago: respuesta.cardBrand
            ? `${respuesta.cardBrand} •••• ${respuesta.lastDigits ?? ''}`.trim()
            : nombrePasarela,
          disponible: monto,
          recargado: monto,
          montoCentavos: monto,
          descripcion: `Recarga de saldo con ${nombrePasarela}${
            respuesta.cardBrand
              ? ` (${respuesta.cardBrand} ${respuesta.lastDigits ?? ''})`.replace(' )', ')')
              : ''
          }`,
          ahoraIso: instanteIso,
        });

        t.set(`recargas/${id}`, {
          ...(actual ?? recarga),
          estado: 'acreditada',
          montoPagadoCentavos: monto,
          moneda: 'usd',
          sessionId: sessionIdRecibida ?? sessionIdRegistrada,
          transaccionId: respuesta.transactionId ?? sessionIdRecibida ?? null,
          autorizacion: respuesta.authorizationCode ?? null,
          origenConfirmacion: origen,
          acreditadaEn: instanteIso,
          actualizadaEn: instanteIso,
        });

        return {
          acreditada: true,
          montoCentavos: monto,
          recargaId: id,
          estado: 'acreditada',
          plataforma: (actual ?? recarga).plataforma ?? 'web',
        };
      })
      .then((resultado) => {
        if (resultado.acreditada) {
          const nombrePasarela = pasarela?.nombre ?? 'Stripe';
          this.correoAUsuario(
            recarga.uid,
            'Comprobante de recarga',
            `<p>Recargaste <b>${dolares(monto)}</b> a tu saldo de Helpi.</p>` +
              `<p>N.º de comprobante: ${id}<br>Autorización: ${respuesta.authorizationCode ?? '—'}<br>` +
              `Medio de pago: ${respuesta.cardBrand ?? nombrePasarela} ${respuesta.lastDigits ?? ''}</p>`,
          );
        }
        return resultado;
      });
  }

  /**
   * Stripe redirige aquí después del pago con `id` (sesión Checkout) y
   * `clientTransactionId`. Se consulta directamente a Stripe y se acredita
   * de forma atómica e idempotente.
   */
  async confirmarRecarga(
    idTransaccion,
    clientTransactionId,
    pasarela,
    { origen = 'retorno' } = {},
  ) {
    const id = String(clientTransactionId || '').trim();
    const texto = String(idTransaccion ?? '').trim();
    const idValido =
      typeof pasarela?.idTransaccionValido === 'function'
        ? pasarela.idTransaccionValido(texto)
        : /^cs_test_[A-Za-z0-9_]+$/.test(texto);

    if (!pasarela || !id || !idValido) {
      return { acreditada: false, motivo: 'datos_invalidos', estado: null };
    }

    const recarga = await this.almacen.get(`recargas/${id}`);
    if (!recarga) {
      return { acreditada: false, motivo: 'no_existe', estado: null };
    }
    if (recarga.estado === 'acreditada') {
      return {
        acreditada: false,
        motivo: 'ya_acreditada',
        estado: 'acreditada',
        recargaId: id,
        plataforma: recarga.plataforma ?? 'web',
      };
    }

    const respuesta = await pasarela.confirmar(texto, id);
    return this.procesarEstadoRecargaDesdeStripe(id, respuesta, {
      pasarela,
      origen,
    });
  }

  /**
   * Marca una recarga como cancelada cuando el usuario cancela explícitamente en Stripe,
   * verificando primero en Stripe que no haya sido pagada.
   */
  async marcarRecargaCancelada(clientTransactionId, pasarela = null) {
    const id = String(clientTransactionId || '').trim();
    if (!id) return { estado: 'cancelada', plataforma: 'web', recargaId: null };

    const recarga = await this.almacen.get(`recargas/${id}`);
    if (!recarga) {
      return { estado: 'cancelada', plataforma: 'web', recargaId: id };
    }
    if (recarga.estado === 'acreditada') {
      return {
        estado: 'acreditada',
        plataforma: recarga.plataforma ?? 'web',
        recargaId: id,
      };
    }

    const sessionId = recarga.sessionId ?? recarga.paymentId ?? null;
    if (pasarela && sessionId) {
      try {
        const verificacion = await this.confirmarRecarga(sessionId, id, pasarela, {
          origen: 'cancelacion_verificada',
        });
        if (verificacion.acreditada || verificacion.estado === 'acreditada') {
          return {
            estado: 'acreditada',
            plataforma: recarga.plataforma ?? 'web',
            recargaId: id,
          };
        }
      } catch (_) {
        // Si no se puede consultar Stripe en este instante, igual registramos la cancelación.
      }
    }

    const ahoraIso = this.reloj().toISOString();
    await this.almacen.set(`recargas/${id}`, {
      ...recarga,
      estado: 'cancelada',
      canceladaEn: ahoraIso,
      actualizadaEn: ahoraIso,
    });

    return {
      estado: 'cancelada',
      plataforma: recarga.plataforma ?? 'web',
      recargaId: id,
    };
  }

  /**
   * Procesa un evento oficial ya verificado criptográficamente del webhook de Stripe.
   */
  async procesarEventoWebhookStripe(evento, pasarela = null) {
    const tipo = String(evento?.type || '');
    const sesion = evento?.data?.object;
    if (!sesion || typeof sesion !== 'object') {
      return { ignorado: true, tipo };
    }

    const recargaId = String(
      sesion.client_reference_id || sesion.metadata?.clientTransactionId || '',
    ).trim();
    if (!recargaId) {
      return { ignorado: true, tipo, motivo: 'sin_referencia' };
    }

    if (
      tipo === 'checkout.session.completed' ||
      tipo === 'checkout.session.async_payment_succeeded'
    ) {
      const normalizada =
        typeof pasarela?.normalizarSesion === 'function'
          ? pasarela.normalizarSesion(sesion, recargaId)
          : {
              sessionId: sesion.id,
              clientTransactionId: recargaId,
              uidMetadata: sesion.metadata?.uid ?? null,
              amount: sesion.amount_total,
              currency: String(sesion.currency || 'usd').toLowerCase(),
              livemode: Boolean(sesion.livemode),
              estadoNormalizado:
                sesion.payment_status === 'paid'
                  ? 'acreditable'
                  : 'en_procesamiento',
              transactionId:
                typeof sesion.payment_intent === 'string'
                  ? sesion.payment_intent
                  : sesion.payment_intent?.id ?? sesion.id,
            };

      return this.procesarEstadoRecargaDesdeStripe(recargaId, normalizada, {
        pasarela,
        origen: `webhook:${tipo}`,
      });
    }

    if (tipo === 'checkout.session.async_payment_failed') {
      return this.procesarEstadoRecargaDesdeStripe(
        recargaId,
        {
          sessionId: sesion.id,
          clientTransactionId: recargaId,
          uidMetadata: sesion.metadata?.uid ?? null,
          livemode: Boolean(sesion.livemode),
          estadoNormalizado: 'rechazada',
          message: 'El pago asíncrono falló en Stripe.',
        },
        { pasarela, origen: `webhook:${tipo}` },
      );
    }

    if (tipo === 'checkout.session.expired') {
      return this.procesarEstadoRecargaDesdeStripe(
        recargaId,
        {
          sessionId: sesion.id,
          clientTransactionId: recargaId,
          uidMetadata: sesion.metadata?.uid ?? null,
          livemode: Boolean(sesion.livemode),
          estadoNormalizado: 'vencida',
          message: 'La sesión de Stripe Checkout venció.',
        },
        { pasarela, origen: `webhook:${tipo}` },
      );
    }

    return { ignorado: true, tipo };
  }

  /**
   * Consulta en Stripe el estado real de las recargas pendientes o en procesamiento
   * del usuario y devuelve el saldo y resumen actualizados.
   * Nunca marca una recarga con sesión de Stripe como vencida solo por tiempo
   * sin consultar primero a Stripe.
   */
  async sincronizarRecargas(uid, pasarela = null) {
    const recargas = await this.listarTodo('recargas', 'uid', uid);
    const resumen = {
      revisadas: 0,
      acreditadasAhora: 0,
      enProceso: 0,
      canceladas: 0,
      rechazadas: 0,
      vencidas: 0,
    };

    const limiteLegado = this.reloj().getTime() - 24 * 60 * 60 * 1000;

    for (const recarga of recargas) {
      if (recarga.estado !== 'pendiente' && recarga.estado !== 'en_procesamiento') {
        continue;
      }

      const sessionId = recarga.sessionId ?? recarga.paymentId ?? null;
      if (pasarela && sessionId && pasarela.idTransaccionValido?.(sessionId)) {
        resumen.revisadas += 1;
        try {
          const resultado = await this.confirmarRecarga(
            sessionId,
            recarga.id,
            pasarela,
            { origen: 'sincronizacion' },
          );
          if (resultado.acreditada) {
            resumen.acreditadasAhora += 1;
          } else if (
            resultado.estado === 'pendiente' ||
            resultado.estado === 'en_procesamiento'
          ) {
            resumen.enProceso += 1;
          } else if (resultado.estado === 'cancelada') {
            resumen.canceladas += 1;
          } else if (resultado.estado === 'rechazada') {
            resumen.rechazadas += 1;
          } else if (resultado.estado === 'vencida') {
            resumen.vencidas += 1;
          }
        } catch (error) {
          // Error temporal de red al consultar Stripe: no marcar como fallida ni vencida.
          resumen.enProceso += 1;
        }
      } else if (!sessionId && new Date(recarga.creada).getTime() < limiteLegado) {
        // Solo registros históricos antiguos sin sesión de Stripe asociada (>24h).
        await this.almacen.set(`recargas/${recarga.id}`, {
          ...recarga,
          estado: 'vencida',
          actualizadaEn: this.reloj().toISOString(),
        });
        resumen.vencidas += 1;
      } else {
        resumen.enProceso += 1;
      }
    }

    const billetera = await this.obtenerBilletera(uid);
    return {
      ...billetera,
      resumenSincronizacion: resumen,
    };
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
    await borrarDe('chats', 'solicitanteUid');
    await borrarDe('chats', 'prestadorUid');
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
  estaDisponibleParaTrabajar,
  ORDENES_SOLICITUD_VALIDOS,
  MOTIVOS_RECLAMO_VALIDOS,
  ESTADOS_RECLAMO,
  ESTADOS_RECLAMO_CERRADO,
  ESTADOS_SERVICIO_RECLAMABLES,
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
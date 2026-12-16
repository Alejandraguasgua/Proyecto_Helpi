'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');

const { crearAplicacion } = require('../src/aplicacion');
const { ServicioHelpi, ErrorHelpi, distanciaKm } = require('../src/dominio');
const { AlmacenEnMemoria } = require('./almacen_memoria_prueba');

const TERMINOS_VIGENTES = {
  documentoId: 'terminos_condiciones_helpi',
  versionTerminos: 'v1.0',
  avisoPrivacidadId: 'aviso_privacidad_helpi',
  versionPrivacidad: 'v1.0',
  fechaAceptacion: '2026-11-01T10:00:00.000Z',
};

// Origen en Riobamba (-1.6636, -78.6546).
// 1 grado de latitud ≈ 111.1949 km.
const ORIGEN = { latitud: -1.6636, longitud: -78.6546 };
function puntoANorteKm(km) {
  return {
    latitud: ORIGEN.latitud + km / 111.19492664455873,
    longitud: ORIGEN.longitud,
  };
}

async function crearUsuario(almacen, uid, extra = {}) {
  await almacen.set(`usuarios/${uid}`, {
    uid,
    nombre: extra.nombre ?? `Usuario ${uid}`,
    rol: extra.rol ?? 'prestador',
    estadoProveedor:
      extra.estadoProveedor !== undefined ? extra.estadoProveedor : 'aprobado',
    ciudad: extra.ciudad ?? 'Riobamba',
    disponibleParaTrabajar:
      extra.disponibleParaTrabajar !== undefined
        ? extra.disponibleParaTrabajar
        : true,
    categorias: extra.categorias ?? ['Soporte técnico'],
    perfilCompleto: true,
    suspendido: extra.suspendido ?? false,
    terminosAceptados: TERMINOS_VIGENTES,
    ...extra,
  });
}

test('Notificaciones por distancia: radios, límites exactos, categorías, bloqueos, disponibilidad, ciudades vecinas y privacidad', async () => {
  const almacen = new AlmacenEnMemoria();
  const ahora = () => new Date('2026-11-15T12:00:00.000Z');
  const servicio = new ServicioHelpi(almacen, ahora);

  await crearUsuario(almacen, 'u_sol', {
    rol: 'solicitante',
    estadoProveedor: 'ninguno',
    avisosCercanosActivos: false,
  });

  // 1. Dentro del radio (1.9 km con radio 5 km)
  await crearUsuario(almacen, 'p_dentro', {
    ciudad: 'Guano', // 27. Ciudad diferente pero dentro del radio!
    avisosCercanosActivos: true,
    preferenciasNotificaciones: {
      habilitadas: true,
      ...puntoANorteKm(1.9),
      radioKm: 5,
    },
  });

  // 3. Exactamente en el límite (<= 5 km -> 4.999 km)
  await crearUsuario(almacen, 'p_limite', {
    rol: 'solicitante', // Usuario dual aprobado con pestaña solicitante
    estadoProveedor: 'aprobado',
    avisosCercanosActivos: true,
    preferenciasNotificaciones: {
      habilitadas: true,
      ...puntoANorteKm(4.999),
      radioKm: 5,
    },
  });

  // 4. Ligeramente fuera del límite (5.05 km con radio 5 km)
  await crearUsuario(almacen, 'p_fuera_limite', {
    avisosCercanosActivos: true,
    preferenciasNotificaciones: {
      habilitadas: true,
      ...puntoANorteKm(5.05),
      radioKm: 5,
    },
  });

  // 2 y 5. Radios diferentes: a 8 km -> radio 10 km sí recibe, radio 2 km no recibe
  await crearUsuario(almacen, 'p_radio_10', {
    avisosCercanosActivos: true,
    preferenciasNotificaciones: {
      habilitadas: true,
      ...puntoANorteKm(8.0),
      radioKm: 10,
    },
  });
  await crearUsuario(almacen, 'p_radio_2', {
    avisosCercanosActivos: true,
    preferenciasNotificaciones: {
      habilitadas: true,
      ...puntoANorteKm(8.0),
      radioKm: 2,
    },
  });

  // 6, 7, 8. Sin coordenadas, coordenadas inválidas, radio inválido
  await crearUsuario(almacen, 'p_sin_coords', {
    avisosCercanosActivos: true,
    preferenciasNotificaciones: { habilitadas: true, radioKm: 5 },
  });
  await crearUsuario(almacen, 'p_coords_inv', {
    avisosCercanosActivos: true,
    preferenciasNotificaciones: {
      habilitadas: true,
      latitud: 120,
      longitud: -200,
      radioKm: 5,
    },
  });
  await crearUsuario(almacen, 'p_radio_inv', {
    avisosCercanosActivos: true,
    preferenciasNotificaciones: {
      habilitadas: true,
      ...puntoANorteKm(1),
      radioKm: 7,
    },
  });

  // 9, 10, 11, 12. No disponible, no aprobado, suspendido, avisos desactivados
  await crearUsuario(almacen, 'p_no_disp', {
    disponibleParaTrabajar: false,
    avisosCercanosActivos: true,
    preferenciasNotificaciones: {
      habilitadas: true,
      ...puntoANorteKm(1),
      radioKm: 5,
    },
  });
  await crearUsuario(almacen, 'p_no_aprob', {
    estadoProveedor: 'pendiente',
    avisosCercanosActivos: true,
    preferenciasNotificaciones: {
      habilitadas: true,
      ...puntoANorteKm(1),
      radioKm: 5,
    },
  });
  await crearUsuario(almacen, 'p_susp', {
    suspendido: true,
    avisosCercanosActivos: true,
    preferenciasNotificaciones: {
      habilitadas: true,
      ...puntoANorteKm(1),
      radioKm: 5,
    },
  });
  await crearUsuario(almacen, 'p_desact', {
    avisosCercanosActivos: false,
    preferenciasNotificaciones: {
      habilitadas: false,
      latitud: null,
      longitud: null,
      radioKm: 5,
    },
  });

  // 14. Categoría incompatible
  await crearUsuario(almacen, 'p_cat_otra', {
    categorias: ['Mascotas'],
    avisosCercanosActivos: true,
    preferenciasNotificaciones: {
      habilitadas: true,
      ...puntoANorteKm(1),
      radioKm: 5,
    },
  });

  // 16 y 17. Bloqueos bidireccionales
  await crearUsuario(almacen, 'p_bloq_sol', {
    avisosCercanosActivos: true,
    preferenciasNotificaciones: {
      habilitadas: true,
      ...puntoANorteKm(1),
      radioKm: 5,
    },
  });
  await almacen.set('bloqueos/p_bloq_sol_u_sol', {
    uid: 'p_bloq_sol',
    destino: 'u_sol',
  });

  await crearUsuario(almacen, 'p_bloq_por_sol', {
    avisosCercanosActivos: true,
    preferenciasNotificaciones: {
      habilitadas: true,
      ...puntoANorteKm(1),
      radioKm: 5,
    },
  });
  await almacen.set('bloqueos/u_sol_p_bloq_por_sol', {
    uid: 'u_sol',
    destino: 'p_bloq_por_sol',
  });

  // 26. Usuario legado sin preferencias sincronizadas (misma ciudad, sin coords)
  await crearUsuario(almacen, 'p_legado', {
    ciudad: 'Riobamba',
  });

  // 15. El mismo solicitante también es prestador aprobado con avisos activos -> nunca se autonotifica
  await almacen.set('usuarios/u_sol', {
    ...(await almacen.get('usuarios/u_sol')),
    estadoProveedor: 'aprobado',
    avisosCercanosActivos: true,
    preferenciasNotificaciones: {
      habilitadas: true,
      ...ORIGEN,
      radioKm: 10,
    },
  });

  const solicitud = await servicio.crear(
    'u_sol',
    {
      titulo: 'Mantenimiento de computadora',
      descripcion: 'Limpieza interna de ventilador y revisión térmica.',
      categoria: 'Soporte técnico',
      ciudad: 'Riobamba',
      sector: 'ESPOCH',
      horario: '14:00',
      fechaServicio: '2026-11-20T14:00:00.000Z',
      montoCentavos: 2500,
      ubicacion: ORIGEN,
    },
    'clave_idemp_zona_1',
  );

  // Espera corta por la ejecución disparada tras crear()
  await new Promise((r) => setTimeout(r, 30));

  // Verificar destinatarios que SÍ deben recibir
  for (const uidOk of ['p_dentro', 'p_limite', 'p_radio_10']) {
    const lista = await servicio.listarNotificaciones(uidOk);
    const aviso = lista.datos.find(
      (n) => n.tipo === 'nueva_solicitud_zona' && n.solicitudId === solicitud.id,
    );
    assert.ok(aviso, `${uidOk} debía recibir notificación cercana`);
    assert.equal(aviso.titulo, 'Nueva solicitud cerca de ti');
    assert.ok(aviso.mensaje.includes('Mantenimiento de computadora'));
    assert.ok(aviso.mensaje.includes('$25,00'));
    assert.ok(aviso.mensaje.includes('km'));
    // 29. Nunca expone coordenadas en la notificación
    assert.ok(!aviso.mensaje.includes('-1.66'));
    assert.ok(!aviso.mensaje.includes('-78.65'));
  }

  // Verificar destinatarios que NO deben recibir
  const excluidos = [
    'u_sol',
    'p_fuera_limite',
    'p_radio_2',
    'p_sin_coords',
    'p_coords_inv',
    'p_radio_inv',
    'p_no_disp',
    'p_no_aprob',
    'p_susp',
    'p_desact',
    'p_cat_otra',
    'p_bloq_sol',
    'p_bloq_por_sol',
    'p_legado',
  ];
  for (const uidNo of excluidos) {
    const docDirecto = await almacen.get(
      `notificaciones/notif_zona_${solicitud.id}_${uidNo}`,
    );
    assert.equal(docDirecto, null, `${uidNo} NO debía recibir notificación`);
  }

  // 29. Perfil público nunca expone coordenadas privadas ni preferenciasNotificaciones
  const perfilPublico = await servicio.obtenerPerfilPublico('u_sol', 'p_dentro', {
    rol: 'prestador',
  });
  assert.equal(perfilPublico.preferenciasNotificaciones, undefined);
  assert.equal(perfilPublico.latitud, undefined);
  assert.equal(perfilPublico.longitud, undefined);
  assert.equal(perfilPublico.avisosCercanosActivos, undefined);

  // 21, 22, 23. Idempotencia: reintentos y ejecuciones simultáneas nunca duplican
  await Promise.all([
    servicio.notificarPrestadoresZona(solicitud),
    servicio.notificarPrestadoresZona(solicitud),
    servicio.crear(
      'u_sol',
      {
        titulo: 'Mantenimiento de computadora',
        descripcion: 'Limpieza interna de ventilador y revisión térmica.',
        categoria: 'Soporte técnico',
        ciudad: 'Riobamba',
        sector: 'ESPOCH',
        horario: '14:00',
        fechaServicio: '2026-11-20T14:00:00.000Z',
        montoCentavos: 2500,
        ubicacion: ORIGEN,
      },
      'clave_idemp_zona_1',
    ),
  ]);
  const listaTrasReintentos = await servicio.listarNotificaciones('p_dentro');
  assert.equal(
    listaTrasReintentos.datos.filter((n) => n.solicitudId === solicitud.id).length,
    1,
  );
});

test('Notificaciones por distancia: estados inválidos, fallo FCM, más de 200 candidatos y seguridad HTTP de preferencias', async () => {
  const almacen = new AlmacenEnMemoria();
  const ahora = () => new Date('2026-11-15T12:00:00.000Z');
  let llamadasPush = 0;

  // 24. Fallo simulado de FCM: conserva notificación interna y no falla publicación
  const servicio = new ServicioHelpi(almacen, ahora, {
    notificadorPush: async () => {
      llamadasPush += 1;
      throw new Error('FCM no disponible temporalmente');
    },
  });

  await crearUsuario(almacen, 'u_sol', { rol: 'solicitante', estadoProveedor: 'ninguno' });

  // 28. Más de 200 candidatos (215 prestadores dentro del radio) -> ninguno excluido arbitrariamente
  for (let i = 1; i <= 215; i++) {
    await crearUsuario(almacen, `p_${i}`, {
      avisosCercanosActivos: true,
      preferenciasNotificaciones: {
        habilitadas: true,
        ...puntoANorteKm(1.5),
        radioKm: 5,
      },
    });
  }

  // 18, 19, 20. Solicitudes expiradas, canceladas o ya aceptadas no notifican
  const resExpirada = await servicio.notificarPrestadoresZona({
    id: 'sol_exp',
    solicitanteUid: 'u_sol',
    estado: 'Publicada',
    categoria: 'Soporte técnico',
    titulo: 'Vencida',
    montoCentavos: 1000,
    fechaServicio: '2026-11-10T10:00:00.000Z',
    ubicacion: ORIGEN,
  });
  assert.equal(resExpirada.notificadas, 0);

  const resCancelada = await servicio.notificarPrestadoresZona({
    id: 'sol_canc',
    solicitanteUid: 'u_sol',
    estado: 'Cancelada',
    categoria: 'Soporte técnico',
    titulo: 'Cancelada',
    montoCentavos: 1000,
    fechaServicio: '2026-11-20T10:00:00.000Z',
    ubicacion: ORIGEN,
  });
  assert.equal(resCancelada.notificadas, 0);

  const resAceptada = await servicio.notificarPrestadoresZona({
    id: 'sol_acep',
    solicitanteUid: 'u_sol',
    estado: 'Aceptada',
    categoria: 'Soporte técnico',
    titulo: 'Aceptada',
    montoCentavos: 1000,
    fechaServicio: '2026-11-20T10:00:00.000Z',
    ubicacion: ORIGEN,
  });
  assert.equal(resAceptada.notificadas, 0);

  // Solicitud válida notifica a los 215 prestadores y tolera fallo FCM
  const resumen = await servicio.notificarPrestadoresZona({
    id: 'sol_215',
    solicitanteUid: 'u_sol',
    estado: 'Publicada',
    categoria: 'Soporte técnico',
    titulo: 'Soporte masivo',
    montoCentavos: 1500,
    fechaServicio: '2026-11-20T10:00:00.000Z',
    ubicacion: ORIGEN,
  });
  assert.equal(resumen.notificadas, 215);
  assert.equal(resumen.erroresPush, 215);
  assert.equal(llamadasPush, 215);

  const notif215 = await almacen.get('notificaciones/notif_zona_sol_215_p_215');
  assert.ok(notif215);
  assert.equal(notif215.pushEstado, 'error');

  // 25. Conservación de notificaciones de servicios activos cuando prestador no está disponible
  await servicio.notificar(
    'p_1',
    'servicio_completado',
    'Servicio completado',
    'Tu servicio activo finalizó.',
    { solicitudId: 'sol_activa_1' },
  );
  const notifsP1 = await servicio.listarNotificaciones('p_1');
  assert.ok(notifsP1.datos.some((n) => n.tipo === 'servicio_completado'));

  // 30. Validaciones y seguridad HTTP: no permite modificar preferencias de otra cuenta
  await assert.rejects(
    () =>
      servicio.actualizarPreferenciasNotificaciones('p_1', {
        habilitadas: true,
        latitud: 999,
        longitud: -78.6,
        radioKm: 5,
      }),
    (e) => e instanceof ErrorHelpi && e.estado === 400,
  );

  // Desactivar avisos elimina coordenadas remotas
  const desactivado = await servicio.actualizarPreferenciasNotificaciones('p_1', {
    habilitadas: false,
    radioKm: 5,
  });
  assert.equal(desactivado.datos.habilitadas, false);
  assert.equal(desactivado.datos.latitud, null);
  assert.equal(desactivado.datos.longitud, null);
  assert.equal((await almacen.get('usuarios/p_1')).avisosCercanosActivos, false);

  // Prueba HTTP real sobre /api/notificaciones/preferencias ignorando uid externo
  const app = crearAplicacion({
    almacen,
    reloj: ahora,
    auth: {
      verifyIdToken: async (token) => ({
        uid: token === 'tok_p1' ? 'p_1' : 'p_2',
        admin: false,
      }),
    },
  });

  const servidor = http.createServer(app);
  await new Promise((r) => servidor.listen(0, '127.0.0.1', r));
  const { port } = servidor.address();
  try {
    const resp = await fetch(
      `http://127.0.0.1:${port}/api/notificaciones/preferencias`,
      {
        method: 'PATCH',
        headers: {
          Authorization: 'Bearer tok_p1',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          uid: 'p_2', // Intento de suplantación: debe ignorarse
          habilitadas: true,
          latitud: -1.66,
          longitud: -78.65,
          radioKm: 25,
        }),
      },
    );
    assert.equal(resp.status, 200);
    const p1 = await almacen.get('usuarios/p_1');
    const p2 = await almacen.get('usuarios/p_2');
    assert.equal(p1.preferenciasNotificaciones.radioKm, 25);
    assert.equal(p2.preferenciasNotificaciones.radioKm, 5); // Intacto
  } finally {
    await new Promise((r) => servidor.close(r));
  }

  // Verificar distancia Haversine exacta sin redondeo
  assert.ok(distanciaKm(ORIGEN, puntoANorteKm(5)) <= 5.001);
});

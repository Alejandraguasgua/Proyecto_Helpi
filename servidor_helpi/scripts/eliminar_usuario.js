'use strict';

// Elimina a un usuario y TODO lo relacionado con él: perfil, solicitudes,
// notificaciones, reportes, fotos de cédula, permisos de administrador y su
// cuenta de inicio de sesión. Sirve también para limpiar usuarios que se
// borraron a mano desde la consola de Firebase y dejaron datos sueltos.
//
// Uso (dentro de servidor_helpi):
//   node scripts/eliminar_usuario.js correo@gmail.com              -> solo muestra qué hará
//   node scripts/eliminar_usuario.js correo@gmail.com --confirmar  -> elimina
//   (en lugar del correo también se puede usar el UID)

require('dotenv').config();

const { initializeApp, applicationDefault } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore, FieldPath } = require('firebase-admin/firestore');

const { AlmacenFirestore } = require('../src/almacen_firestore');
const { ServicioHelpi } = require('../src/dominio');

const objetivo = process.argv[2];
const confirmar = process.argv.includes('--confirmar');

if (!objetivo) {
  console.error('Indica el correo o el UID: node scripts/eliminar_usuario.js correo@gmail.com');
  process.exit(1);
}

initializeApp({
  credential: applicationDefault(),
  projectId: process.env.FIREBASE_PROJECT_ID || 'helpi-95e83',
});

(async () => {
  const auth = getAuth();
  const db = getFirestore();
  const servicio = new ServicioHelpi(new AlmacenFirestore(db, FieldPath.documentId));

  // Busca el UID: por correo en Authentication, o lo toma tal cual.
  let uid = objetivo;
  let cuenta = null;

  try {
    cuenta = objetivo.includes('@')
      ? await auth.getUserByEmail(objetivo)
      : await auth.getUser(objetivo);
    uid = cuenta.uid;
  } catch (error) {
    if (objetivo.includes('@')) {
      console.error('No existe una cuenta con ese correo en Authentication.');
      process.exit(1);
    }
  }

  const perfil = (await db.doc(`usuarios/${uid}`).get()).data();

  console.log('UID:            ', uid);
  console.log('Correo:         ', cuenta?.email ?? perfil?.correo ?? '(sin cuenta)');
  console.log('Nombre:         ', perfil?.nombre ?? '(sin perfil en Firestore)');
  console.log('Administrador:  ', cuenta?.customClaims?.admin === true ? 'sí' : 'no');

  if (!confirmar) {
    console.log('\nNo se borró nada. Para eliminar, repite el comando agregando --confirmar');
    process.exit(0);
  }

  const resumen = await servicio.limpiarDatosDeUsuario(uid);

  if (cuenta) {
    await auth.deleteUser(uid);
  }

  console.log('\nListo. Resumen:', {
    ...resumen,
    cuentaDeAccesoEliminada: Boolean(cuenta),
  });
  process.exit(0);
})().catch((error) => {
  console.error('Error:', error.message);
  process.exit(1);
});

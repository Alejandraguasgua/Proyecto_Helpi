'use strict';

// Uso (dentro de servidor_helpi), UNA sola vez:
//   node scripts/migrar_proveedores.js
//
// Desde ahora solo puede ser prestador quien tenga estadoProveedor = 'aprobado'.
// Este script marca como aprobados a los usuarios que YA eran prestadores
// antes del cambio, para que no pierdan el acceso. Usa las mismas
// credenciales que el servidor (applicationDefault).

require('dotenv').config();

const { initializeApp, applicationDefault } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');

initializeApp({
  credential: applicationDefault(),
  projectId: process.env.FIREBASE_PROJECT_ID || 'helpi-95e83',
});

(async () => {
  const db = getFirestore();
  const instantanea = await db
    .collection('usuarios')
    .where('rol', '==', 'prestador')
    .get();

  let migrados = 0;

  for (const documento of instantanea.docs) {
    const datos = documento.data();
    if (datos.estadoProveedor) continue;

    await documento.ref.update({
      estadoProveedor: 'aprobado',
      proveedorAprobadoEn: new Date().toISOString(),
      proveedorMigrado: true,
    });

    migrados += 1;
    console.log(`Aprobado: ${datos.nombre || documento.id}`);
  }

  console.log(`Listo. ${migrados} prestador(es) existente(s) quedaron aprobados.`);
  process.exit(0);
})().catch((error) => {
  console.error('Error:', error.message);
  process.exit(1);
});

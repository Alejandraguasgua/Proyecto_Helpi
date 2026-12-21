'use strict';

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const ITERACIONES_PBKDF2 = 310000;
const CLAVE_BYTES = 32;
const SALT_BYTES = 16;
const IV_BYTES = 12;

function leerPasswordDeStdin() {
  return new Promise((resolve, reject) => {
    const chunks = [];
    process.stdin.on('data', (chunk) => chunks.push(chunk));
    process.stdin.on('end', () => {
      const raw = Buffer.concat(chunks).toString('utf8');
      const pass = raw.replace(/\r?\n$/, '');
      resolve(pass);
    });
    process.stdin.on('error', reject);
  });
}

function parsearArgs(argv) {
  const res = { modo: argv[0] || '', root: '', file: '', force: false, checkOnly: false };
  for (let i = 1; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === '--root' && argv[i + 1]) {
      res.root = argv[++i];
    } else if (arg === '--file' && argv[i + 1]) {
      res.file = argv[++i];
    } else if (arg === '--force') {
      res.force = true;
    } else if (arg === '--check-only') {
      res.checkOnly = true;
    }
  }
  return res;
}

function recolectarCredenciales(rootDir) {
  const rootAbs = path.resolve(rootDir);
  const archivos = [];
  const vistos = new Set();

  function agregarArchivo(rutaAbs, etiquetaRel) {
    const norm = path.resolve(rutaAbs);
    if (vistos.has(norm) || !fs.existsSync(norm) || !fs.statSync(norm).isFile()) {
      return;
    }
    vistos.add(norm);
    const contenido = fs.readFileSync(norm);
    if (fs.lstatSync(norm).isSymbolicLink()) throw Error('No se admiten enlaces.');
    archivos.push({
      rutaRelativa: etiquetaRel.replace(/\\/g, '/'),
      sha256: crypto.createHash('sha256').update(contenido).digest('hex'),
      contenidoBase64: contenido.toString('base64'),
    });
  }

  const candidatosFijos = [
    'aplicacion_helpi/.env.mapbox',
    'aplicacion_helpi/servidor_helpi/.env',
    'aplicacion_helpi/android/key.properties',
    'aplicacion_helpi/android/app/google-services.json',
    'aplicacion_helpi/firebase.json',
    'aplicacion_helpi/lib/firebase_options.dart',
    'aplicacion_helpi/lib/nucleo/servicios/configuracion_push.dart',
    'aplicacion_helpi/web/firebase-messaging-sw.js',
    'servidor_helpi/.env',
  ];

  for (const rel of candidatosFijos) {
    const abs = path.join(rootAbs, rel);
    agregarArchivo(abs, rel);
    if (rel.endsWith('.env') && fs.existsSync(abs)) {
      const texto = fs.readFileSync(abs, 'utf8');
      const linea = texto
        .split(/\r?\n/)
        .find((l) => l.trim().startsWith('GOOGLE_APPLICATION_CREDENTIALS='));
      if (linea) {
        const valor = linea
          .split('=')
          .slice(1)
          .join('=')
          .trim()
          .replace(/^["']|["']$/g, '');
        if (valor) {
          const absCred = path.isAbsolute(valor)
            ? valor
            : path.resolve(path.dirname(abs), valor);
          if (!fs.existsSync(absCred) || !fs.statSync(absCred).isFile()) {
            throw Error('Falta el archivo de Firebase Admin configurado.');
          }
          if (JSON.parse(fs.readFileSync(absCred, 'utf8')).type === 'service_account') {
            const relCalc = path.relative(rootAbs, absCred);
            const relCred =
              relCalc.startsWith('..') || path.isAbsolute(relCalc)
                ? path.join('credenciales_externas', path.basename(absCred))
                : relCalc;
            agregarArchivo(absCred, relCred);
          }
        }
      }
    }
  }

  const directoriosEscaneo = [
    'aplicacion_helpi',
    'aplicacion_helpi/servidor_helpi',
    'aplicacion_helpi/servidor_helpi/credenciales',
    'aplicacion_helpi/android',
    'aplicacion_helpi/android/app',
    'servidor_helpi',
    'servidor_helpi/credenciales',
  ];
  const patronSensible =
    /(?:adminsdk.*\.json$|^firebase-admin\.json$|^serviceAccount.*\.json$|^credenciales.*\.json$|\.jks$|\.keystore$|^key\.properties$)/i;

  for (const dirRel of directoriosEscaneo) {
    const dirAbs = path.join(rootAbs, dirRel);
    if (!fs.existsSync(dirAbs) || !fs.statSync(dirAbs).isDirectory()) continue;
    for (const nombre of fs.readdirSync(dirAbs)) {
      const esCarpetaCred = dirRel.endsWith('credenciales');
      if (esCarpetaCred || patronSensible.test(nombre)) {
        agregarArchivo(path.join(dirAbs, nombre), path.join(dirRel, nombre));
      }
    }
  }

  return archivos;
}

async function ejecutarBackup(rootDir, outFile, pass) {
  if (!pass || pass.length < 8) {
    console.error('Error: la contraseña debe tener al menos 8 caracteres.');
    process.exit(1);
  }

  const archivos = recolectarCredenciales(rootDir);
  if (archivos.length === 0) {
    console.error('No se encontraron archivos de credenciales para respaldar.');
    process.exit(1);
  }

  const payload = Buffer.from(
    JSON.stringify({
      version: 1,
      creadoEn: new Date().toISOString(),
      archivos,
    }),
    'utf8',
  );

  const salt = crypto.randomBytes(SALT_BYTES);
  const iv = crypto.randomBytes(IV_BYTES);
  const key = crypto.pbkdf2Sync(
    pass,
    salt,
    ITERACIONES_PBKDF2,
    CLAVE_BYTES,
    'sha256',
  );
  const cipher = crypto.createCipheriv('aes-256-gcm', key, iv);
  const cifrado = Buffer.concat([cipher.update(payload), cipher.final()]);
  const tag = cipher.getAuthTag();

  const paquete = {
    algoritmo: 'AES-256-GCM',
    kdf: 'PBKDF2-SHA256',
    iteraciones: ITERACIONES_PBKDF2,
    salt: salt.toString('base64'),
    iv: iv.toString('base64'),
    tag: tag.toString('base64'),
    datos: cifrado.toString('base64'),
  };

  fs.mkdirSync(path.dirname(path.resolve(outFile)), { recursive: true });
  fs.writeFileSync(outFile, JSON.stringify(paquete, null, 2), { flag: 'wx', mode: 0o600 });
  // Restauración aislada con el mismo descifrador y el mismo control de rutas.
  const aislado = new Map();
  await ejecutarRestore(rootDir, outFile, pass, { aislado });
  if (aislado.size !== archivos.length) throw Error('Inventario incompleto.');
  for (const item of archivos) {
    if (!aislado.get(item.rutaRelativa)?.equals(Buffer.from(item.contenidoBase64, 'base64'))) {
      throw Error('Verificación fallida.');
    }
  }
  console.log('Restauración aislada verificada byte a byte.');

  console.log('Respaldo cifrado creado correctamente en:', path.resolve(outFile));
  console.log('Archivos incluidos (' + archivos.length + '):');
  for (const a of archivos) {
    console.log('  - ' + a.rutaRelativa);
  }
}

async function ejecutarRestore(rootDir, inFile, pass, { force, checkOnly, aislado }) {
  if (!fs.existsSync(inFile)) {
    console.error('Error: no se encontró el archivo cifrado:', inFile);
    process.exit(1);
  }

  let paquete;
  try {
    paquete = JSON.parse(fs.readFileSync(inFile, 'utf8'));
  } catch (_) {
    console.error('Error: el archivo cifrado no tiene un formato JSON válido.');
    process.exit(1);
  }

  let contenido;
  try {
    const salt = Buffer.from(paquete.salt, 'base64');
    const iv = Buffer.from(paquete.iv, 'base64');
    const tag = Buffer.from(paquete.tag, 'base64');
    const enc = Buffer.from(paquete.datos, 'base64');
    const iter = Number(paquete.iteraciones) || ITERACIONES_PBKDF2;
    if (tag.length !== 16 || iv.length !== IV_BYTES || salt.length !== SALT_BYTES ||
        iter !== ITERACIONES_PBKDF2 || paquete.algoritmo !== 'AES-256-GCM') throw Error();
    const key = crypto.pbkdf2Sync(pass, salt, iter, CLAVE_BYTES, 'sha256');
    const decipher = crypto.createDecipheriv('aes-256-gcm', key, iv);
    decipher.setAuthTag(tag);
    const dec = Buffer.concat([decipher.update(enc), decipher.final()]);
    contenido = JSON.parse(dec.toString('utf8'));
  } catch (_) {
    console.error('Error: contraseña incorrecta o archivo de respaldo dañado.');
    process.exit(3);
  }

  const rootAbs = path.resolve(rootDir);
  const lista = Array.isArray(contenido.archivos) ? contenido.archivos : [];
  if (!lista.length || contenido.version !== 1) throw Error();
  const existentes = [];
  const destinos = new Set();

  for (const item of lista) {
    const destino = path.resolve(rootAbs, item.rutaRelativa);
    if (!destino.startsWith(rootAbs + path.sep) && destino !== rootAbs) {
      console.error('Error: ruta inválida en el respaldo:', item.rutaRelativa);
      process.exit(1);
    }
    if (destinos.has(destino.toLowerCase()) || item.rutaRelativa.includes(':')) throw Error();
    destinos.add(destino.toLowerCase());
    for (let p = destino; p !== rootAbs; p = path.dirname(p)) {
      if (fs.existsSync(p) && fs.lstatSync(p).isSymbolicLink()) throw Error();
    }
    const bytes = Buffer.from(item.contenidoBase64, 'base64');
    if (crypto.createHash('sha256').update(bytes).digest('hex') !== item.sha256) throw Error();
    if (aislado) {
      aislado.set(item.rutaRelativa, bytes);
      continue;
    }
    if (fs.existsSync(destino) && !fs.readFileSync(destino).equals(bytes)) {
      existentes.push(item.rutaRelativa);
    }
  }

  if (aislado) return;
  if (checkOnly) {
    console.log(JSON.stringify({ total: lista.length, existentes }));
    return;
  }

  if (existentes.length > 0 && !force) {
    console.error(
      'Protección contra sobrescritura: los siguientes archivos ya existen y no se modificaron:',
    );
    for (const rel of existentes) {
      console.error('  - ' + rel);
    }
    console.error('Vuelve a ejecutar con -Forzar o autoriza la sobrescritura.');
    process.exit(2);
  }

  for (const item of lista) {
    const destino = path.resolve(rootAbs, item.rutaRelativa);
    const bytes = Buffer.from(item.contenidoBase64, 'base64');
    if (fs.existsSync(destino) && fs.readFileSync(destino).equals(bytes)) continue;
    fs.mkdirSync(path.dirname(destino), { recursive: true });
    fs.writeFileSync(destino, bytes, { flag: force ? 'w' : 'wx', mode: 0o600 });
    if (!fs.readFileSync(destino).equals(bytes)) throw Error();
    console.log('Restaurado:', item.rutaRelativa);
  }

  console.log('Restauración completada (' + lista.length + ' archivos verificados con SHA-256).');
}

(async () => {
  const args = parsearArgs(process.argv.slice(2));
  const pass = await leerPasswordDeStdin();

  if (args.modo === 'backup') {
    await ejecutarBackup(args.root, args.file, pass);
  } else if (args.modo === 'restore') {
    await ejecutarRestore(args.root, args.file, pass, {
      force: args.force,
      checkOnly: args.checkOnly,
    });
  } else {
    console.error('Uso: node helpi_crypto_respaldo.js <backup|restore> --root <dir> --file <archivo.enc> [--force]');
    process.exit(1);
  }
})().catch((err) => {
  console.error('No se completó la operación. Revisa las rutas, archivos existentes y permisos.');
  process.exit(1);
});

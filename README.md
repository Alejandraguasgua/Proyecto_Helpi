# Helpi

Helpi conecta a quienes solicitan servicios locales con prestadores. Incluye publicación y seguimiento de solicitudes, búsqueda por zona, rutas por calles, chat, calificaciones, avisos, billetera, recargas de prueba y administración.

## Entorno y estructura

| Herramienta | Versión de referencia |
| --- | --- |
| Flutter estable y Dart | Flutter 3.47.8 con Dart 3.13.7. El proyecto declara Dart ^3.13.7 |
| Node.js y npm | Node 22 o superior. Entorno probado con 24.22.2 y npm 11.19.1 |
| Android | SDK y Platform Tools, JDK 17, dispositivo con depuración USB o emulador |
| Web | Chrome con WebGL y permisos de ubicación |

Ejecuta `flutter doctor -v` y `flutter devices` para revisar el equipo.

- `lib/`, `assets/`, `android/` y `web/` contienen la aplicación Flutter, los recursos y las integraciones de cada plataforma.
- `servidor_helpi/` dentro del repositorio contiene la API Express, Firebase Admin, Firestore, FCM y Stripe Checkout.
- `test/` y `servidor_helpi/test/` contienen las pruebas.
- `herramientas/credenciales/` contiene los scripts de recuperación y el módulo Node. El archivo cifrado se distribuye por separado.

## Clonación e instalación

La rama oficial de integración y despliegue en Render es `master`. La rama `feature/mejoras-prestador` se conserva para desarrollo y respaldo. Usa una carpeta vacía para conservar la estructura de recuperación. Los comandos siguientes usan PowerShell.

```powershell
git clone --branch master https://github.com/Alejandraguasgua/Proyecto_Helpi.git aplicacion_helpi
Set-Location aplicacion_helpi
git branch --show-current
git rev-parse HEAD
flutter pub get
Push-Location servidor_helpi
npm ci
Pop-Location
```

## Configuración para administradores

### Recuperar una copia cifrada

1. Recibe el paquete privado por un canal autorizado y la contraseña por otro. Extrae el ZIP fuera del repositorio. Coloca `credenciales_helpi_actualizadas.enc` en la carpeta padre de `aplicacion_helpi`. Contrasta su SHA-256 con la huella recibida del administrador.
2. Desde la raíz del clon ejecuta los comandos siguientes. La entrada de contraseña está oculta. El script comprueba la integridad y pide confirmación antes de sobrescribir archivos diferentes. En un clon nuevo los archivos públicos idénticos se omiten.

```powershell
Get-FileHash ..\credenciales_helpi_actualizadas.enc -Algorithm SHA256
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\herramientas\credenciales\restaurar_credenciales_helpi.ps1 -Raiz .. -Entrada ..\credenciales_helpi_actualizadas.enc
```

3. En el equipo de destino, edita únicamente la copia restaurada de `servidor_helpi/.env`. Sustituye la ruta de la computadora anterior por `GOOGLE_APPLICATION_CREDENTIALS=../../servidor_helpi/credenciales/firebase-admin.json`. Esta ruta parte del directorio del backend dentro del clon. Comprueba desde la raíz con `Test-Path ..\servidor_helpi\credenciales\firebase-admin.json`.
4. El otro `../servidor_helpi/.env` corresponde a una configuración anterior. Consérvalo aparte. Arranca siempre el servidor del clon. Revisa las URLs y el entorno antes de iniciar.

Para actualizar el respaldo, ejecuta `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\herramientas\credenciales\respaldar_credenciales_helpi.ps1 -Raiz .. -Salida ..\helpi-nuevo.enc` con un nombre libre. El módulo usa AES-256-GCM, autentica el contenido y verifica la recuperación en memoria. Protege el archivo y conserva la contraseña por separado.

### Configuración manual

Si no usas el respaldo, solicita los valores al administrador. Desde la raíz del clon crea solo los archivos que falten.

```powershell
if (!(Test-Path .env.mapbox)) { Copy-Item .env.mapbox.example .env.mapbox }
if (!(Test-Path servidor_helpi/.env)) { Copy-Item servidor_helpi/.env.example servidor_helpi/.env }
```

- **Firebase**. Configura el mismo proyecto de Authentication, Firestore y Cloud Messaging en el cliente y el servidor. El cliente usa `lib/firebase_options.dart`, `android/app/google-services.json`, `web/firebase-messaging-sw.js` y la clave pública VAPID de `lib/nucleo/servicios/configuracion_push.dart`. Puedes sustituirla al compilar con `--dart-define=HELPI_FCM_VAPID_KEY=...`. El JSON de cuenta de servicio va fuera del clon y solo lo lee el backend.
- **Mapas**. Completa `.env.mapbox` con un token público de Mapbox. Ese archivo se empaqueta como recurso Flutter. Helpi Map usa el SDK nativo de Android y GL JS v3 en Web. El servidor usa `GEOAPIFY_API_KEY` para direcciones y `OSRM_URL` para rutas. Si no se define esta última, se usa el servidor público de demostración de OSRM para uso ligero. La pantalla de ruta admite OpenStreetMap como respaldo.
- **Pagos**. Usa únicamente claves de prueba de Stripe y `PAGOS_MODO=stripe`. Para desarrollo usa `APP_URL=http://localhost:5000` y `SERVER_URL=http://localhost:3000`. Web vuelve a la aplicación en la misma pestaña y Android recibe `helpi://billetera/resultado`. La billetera también sincroniza sesiones pendientes.
- **Integraciones**. Consulta [las variables del backend](servidor_helpi/.env.example) para correo, SMS y funciones opcionales. Sin proveedor de correo o SMS, el modo de prueba puede registrar mensajes o códigos en la consola. Restringe el acceso a los registros.

## Ejecución

Usa un entorno Firebase de pruebas para ensayos. Al iniciar, el servidor activa escuchas de notificaciones y recordatorios que pueden escribir en Firestore.

En la primera terminal, desde la raíz del clon, inicia el backend y comprueba su estado desde otra terminal.

```powershell
Set-Location servidor_helpi
npm start
```

```powershell
Invoke-RestMethod http://localhost:3000/api/estado
```

En la segunda terminal, desde la raíz del clon, ejecuta Chrome con el puerto autorizado en CORS.

```powershell
flutter run -d chrome --web-port=5000 --dart-define=HELPI_ENTORNO=local
```

Para un Android físico conectado por USB, sustituye el identificador por el obtenido con `flutter devices`. La URL explícita hace que la aplicación y el navegador del teléfono usen el túnel ADB.

```powershell
flutter devices
$idEquipo = Read-Host 'Identificador Android'
adb -s $idEquipo reverse tcp:3000 tcp:3000
adb -s $idEquipo reverse tcp:5000 tcp:5000
flutter run -d $idEquipo --dart-define=HELPI_API_BASE_URL=http://localhost:3000/api
```

En emulador, `--dart-define=HELPI_ENTORNO=local` resuelve el host como `10.0.2.2`. Sin parámetros de entorno, Flutter usa `https://servidor-helpi.onrender.com/api`. Confirma la versión desplegada antes de depender de ese servicio.

### Stripe en pruebas

Para el webhook local, inicia sesión con `stripe login` y ejecuta `stripe listen --forward-to http://localhost:3000/api/stripe/webhook`. Copia el secreto del listener en `STRIPE_WEBHOOK_SECRET` del backend y reinícialo. Usa el [catálogo de tarjetas de prueba de Stripe](https://docs.stripe.com/testing) para ensayar aprobación, rechazo y autenticación. Comprueba también la cancelación, el regreso a la billetera y que una misma sesión solo se acredite una vez.

## Pruebas y compilación

```powershell
flutter analyze --no-pub
flutter test
flutter test --no-pub -d chrome test/ruta_test.dart
flutter build web --no-pub
flutter build apk --debug
Push-Location servidor_helpi
node --test test/*.test.js
Pop-Location
```

La salida web queda en `build/web/` y el APK de depuración en `build/app/outputs/flutter-apk/app-debug.apk`. Comprueba el backend antes de generar una versión de entrega.

## Solución de problemas

| Síntoma | Comprobación |
| --- | --- |
| Firebase Admin no inicia | Revisa el archivo JSON, el proyecto y el directorio de trabajo de Node. |
| Chrome recibe 403 | Incluye el origen exacto con esquema y puerto en `CORS_ORIGINS`. |
| Android no conecta | Comprueba `adb reverse --list`, el puerto y la URL de API terminada en `/api`. |
| Stripe no vuelve o no sincroniza | Comprueba las dos URLs sin `/api`, la firma del webhook del entorno y el enlace profundo. |
| Sin mapa, GPS o recorrido | Revisa el token público, permisos, HTTPS o localhost, zona confirmada por cuenta y disponibilidad de OSRM. Una ruta ausente no genera tiempos inventados. |
| Error de restauración | Verifica SHA-256, contraseña y destino. Conserva los originales y prueba en una carpeta vacía. |

Para desplegar la API desde `master`, configura un servicio Node con directorio raíz `servidor_helpi`, compilación `npm ci` e inicio `npm start`. Consulta la [guía de despliegue en Render](GUIA_DESPLIEGUE_RENDER.md) y verifica el commit activo antes de cambiar el servicio remoto.

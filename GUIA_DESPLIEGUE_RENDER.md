# Despliegue de la API de Helpi en Render

Esta guía se aplica al servicio web Node.js. El frontend Flutter se compila y publica por separado. Antes de intervenir en el servicio, pide acceso al propietario y registra el commit activo, la rama, el estado de despliegue automático y el entorno de Firebase. Conserva la configuración anterior en el gestor privado del equipo para permitir la vuelta atrás.

## Servicio web

| Campo | Valor |
| --- | --- |
| Repositorio | `Alejandraguasgua/Proyecto_Helpi` |
| Branch oficial de despliegue | `master` |
| Language | Node |
| Root Directory | `servidor_helpi` |
| Build Command | `npm ci` |
| Start Command | `npm start` |
| Health Check Path | `/api/estado` |
| Auto-Deploy | Comprobar el ajuste existente y coordinar el primer despliegue manual con el responsable |

El backend está en el subdirectorio del repositorio. El servidor inicia escuchas de notificaciones y recordatorios con escritura en Firestore. Evita dos instancias de prueba conectadas al proyecto real. Usa un proyecto de pruebas para validar operaciones.

## Entorno y secretos

Configura las variables en el panel Environment. Evita importar sin revisión el archivo local, que contiene rutas del equipo y direcciones de desarrollo.

| Variable | Valor o criterio |
| --- | --- |
| `NODE_VERSION` | Fijar una versión compatible con Node >=22. La validación local usó 24.22.2 |
| `NODE_ENV` | `production` |
| `HOST` | `0.0.0.0` |
| `PORT` | Usar el valor inyectado por Render. El servidor lee `process.env.PORT` y en local usa 3000 por defecto |
| `FIREBASE_PROJECT_ID` | Proyecto autorizado, coincidente con Firebase Auth, Firestore y FCM del cliente |
| `GOOGLE_APPLICATION_CREDENTIALS` | `/etc/secrets/firebase-admin.json` |
| `SERVER_URL` | `https://servidor-helpi.onrender.com` si sigue siendo el dominio del servicio. Sin `/api` |
| `APP_URL` | Origen HTTPS del frontend Web al que volverá Checkout. Sin parámetros ni barra final |
| `CORS_ORIGINS` | Orígenes exactos de los frontends autorizados, separados por comas, sin rutas. Para ensayar Chrome local, autorizar temporalmente `http://localhost:5000` si procede |
| `CORS_ALLOW_LOCALHOST` | `false` en producción. Evitar comodines de localhost en la lista de orígenes |
| `PAGOS_MODO` | `stripe` |
| `STRIPE_SECRET_KEY` | Clave exclusivamente de prueba de la cuenta del equipo |
| `STRIPE_WEBHOOK_SECRET` | Secreto de firma del endpoint de prueba en Render, independiente del listener local |
| `HELPI_COMISION_PORCENTAJE` | Conservar el valor acordado del entorno. El ejemplo local usa 13 |
| `GEOAPIFY_API_KEY` | Clave de servidor para búsqueda, autocompletado y geocodificación inversa |
| `OSRM_URL` | Base del proveedor sin `/route/v1`. Si queda vacía se usa la instancia de demostración para uso ligero |
| `SENDGRID_API_KEY`, `SENDGRID_FROM`, `SOPORTE_CORREO` | Envío de correos y destino de soporte |
| `TWILIO_ACCOUNT_SID`, `TWILIO_AUTH_TOKEN`, `TWILIO_VERIFY_SERVICE_SID` | Verificación por SMS |
| `CLOUDINARY_CLOUD_NAME`, `CLOUDINARY_API_KEY`, `CLOUDINARY_API_SECRET` | Necesarios para las rutas de fotos de perfil que usan Cloudinary |
| `GOOGLE_MAPS_SERVER_KEY` | Solo para las integraciones de servidor de `/lugares` y `POST /rutas`. El botón de Google Maps y `GET /ruta` con OSRM funcionan sin esta clave |

En **Secret Files**, crea `firebase-admin.json` con la cuenta de servicio autorizada. El servidor usa Application Default Credentials. Comprueba los permisos para Auth, Firestore y FCM. Conserva el JSON y los secretos exclusivamente en canales privados. Sin SendGrid o Twilio el código tiene salidas de demostración en consola. Revisa esta condición antes de aceptar usuarios reales.

El token público de Mapbox, las configuraciones públicas de Firebase y VAPID corresponden al cliente. Para compilarlo contra este backend usa `--dart-define=HELPI_API_BASE_URL=https://servidor-helpi.onrender.com/api`.

## Stripe en modo de prueba

1. Registra `https://servidor-helpi.onrender.com/api/stripe/webhook` como destino de eventos del entorno de prueba. Si cambia el dominio, actualiza también `SERVER_URL`.
2. Suscribe `checkout.session.completed`, `checkout.session.async_payment_succeeded`, `checkout.session.async_payment_failed` y `checkout.session.expired`.
3. Guarda el secreto específico del endpoint en Render y despliega la configuración. La ruta POST usa el cuerpo original y valida la firma de Stripe.
4. Revisa los retornos GET `/api/stripe/respuesta` y `/api/stripe/cancelado`. En Web se vuelve a `APP_URL` y Android abre `helpi://billetera/resultado`. Completa una sesión de prueba, cancela otra y verifica la sincronización tras cerrar el navegador. Comprueba que la misma sesión genera como máximo una acreditación.

## Verificación y recuperación

- Antes de desplegar, revisa el resultado de `npm audit`, decide las correcciones con el responsable y ejecuta `npm ci` y `node --test test/*.test.js` en el directorio del servicio.
- Ejecuta `git fetch origin` y `git rev-parse origin/master` antes de desplegar. Registra ese SHA y compáralo con el que muestra Render al terminar. Si el despliegue falla, conserva los registros sin secretos y vuelve al último despliegue verificado con su configuración correspondiente.
- Ejecuta `Invoke-RestMethod https://servidor-helpi.onrender.com/api/estado`. La respuesta confirma que la API atiende solicitudes. No demuestra conectividad con Firestore ni identifica la revisión desplegada.
- Con cuentas de prueba comprueba acceso autenticado a perfil, servicios, chat, notificaciones y billetera. Verifica `GET /api/ruta`, búsqueda de direcciones, CORS desde el dominio autorizado y las recargas de prueba. Revisa la entrega de webhooks y los registros del servicio.
- En el código recibido ya existen dos registros de `GET /api/admin/estadisticas` con respuestas diferentes. El primero responde antes que el segundo. Verifica el panel antes de coordinar cambios en ese contrato.

Documentación de Render sobre [servicios web](https://render.com/docs/web-services), [archivos secretos](https://render.com/docs/configure-environment-variables), [versión de Node](https://render.com/docs/node-version) y [despliegues automáticos](https://render.com/docs/deploys).

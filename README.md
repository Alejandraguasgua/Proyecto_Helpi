# Helpi (`aplicacion_helpi`)

Aplicación multiplataforma de servicios locales (Flutter Android / Flutter Web + backend Node.js / Express / Firebase Firestore).

## Requisitos previos

- **Flutter SDK** 3.x (con soporte Android y Chrome/Web).
- **Node.js** 20 o superior y **npm**.
- **Google Chrome** (para ejecución web) y/o dispositivo/emulador **Android**.

## Configuraciones públicas incluidas en el repositorio

El repositorio conserva las configuraciones públicas necesarias para ejecutar el proyecto en otro equipo sin exponer secretos privados:

- `lib/firebase_options.dart` y `android/app/google-services.json` (configuración pública de Firebase).
- Clave pública VAPID de Firebase Cloud Messaging en `lib/nucleo/servicios/configuracion_push.dart` y `.vscode/launch.json`.
- URL del estilo personalizado **Helpi Map** (`mapbox://styles/mariafer1perez23/cmxmj1anj00ie01segousdb8h`) en `lib/nucleo/servicios/configuracion_mapbox.dart`.
- Plantillas de variables: `.env.mapbox.example` y `servidor_helpi/.env.example`.

## Instalación de dependencias

1. **Frontend Flutter** (desde `aplicacion_helpi/`):
   ```powershell
   flutter pub get
   ```

2. **Backend Node.js** (desde `aplicacion_helpi/servidor_helpi/`):
   ```powershell
   npm install
   ```

## Restauración de credenciales y configuraciones locales

Las credenciales privadas **no se suben a GitHub**. Para configurarlas en otra computadora tienes dos opciones:

### Opción A — Restaurar desde tu respaldo local cifrado (AES-256)

Si generaste el archivo `respaldo_credenciales_helpi.enc` (fuera del repositorio) con `respaldar_credenciales_helpi.ps1`:

1. Copia `respaldo_credenciales_helpi.enc` y `restaurar_credenciales_helpi.ps1` en la carpeta padre del repositorio (por ejemplo `C:\Users\TU_USUARIO\Desktop\Helpi\`).
2. Ejecuta en PowerShell:
   ```powershell
   .\restaurar_credenciales_helpi.ps1
   ```
3. Ingresa la contraseña del respaldo cuando se solicite. Se restaurarán automáticamente `aplicacion_helpi/.env.mapbox`, `aplicacion_helpi/servidor_helpi/.env` y la credencial de Firebase Admin.
4. Si cambió el nombre de usuario de Windows, verifica que la ruta `GOOGLE_APPLICATION_CREDENTIALS` dentro de `servidor_helpi/.env` apunte al archivo `.json` restaurado.

### Opción B — Configuración manual desde plantillas

1. **Mapbox (Flutter):** copia `.env.mapbox.example` como `.env.mapbox` en `aplicacion_helpi/` y coloca tu token público (`pk.`). Nunca utilices tokens privados (`sk.`) en Flutter.
2. **Backend (`servidor_helpi/.env`):** copia `servidor_helpi/.env.example` como `servidor_helpi/.env` y completa:
   - `FIREBASE_PROJECT_ID` y `GOOGLE_APPLICATION_CREDENTIALS` (ruta local al JSON de cuenta de servicio de Firebase Admin).
   - `GEOAPIFY_API_KEY` (clave de servidor para búsqueda y geocodificación de direcciones).
   - Credenciales opcionales según entorno: `PAYPHONE_TOKEN`, `PAYPHONE_STORE_ID`, `SENDGRID_API_KEY`, `SENDGRID_FROM`, `TWILIO_ACCOUNT_SID`, `TWILIO_AUTH_TOKEN`, `TWILIO_VERIFY_SERVICE_SID`.

## Ejecución local

1. **Iniciar el backend** (puerto `3000`):
   ```powershell
   cd servidor_helpi
   node src/servidor.js
   ```

2. **Ejecutar Flutter Web en Google Chrome** (puerto `5000`):
   ```powershell
   flutter run -d chrome --web-port=5000 --dart-define=HELPI_ENTORNO=local
   ```
   *(También disponible en VS Code mediante las configuraciones de `.vscode/launch.json`.)*

3. **Ejecutar en Android** (con dispositivo conectado):
   ```powershell
   flutter run -d <ID_DISPOSITIVO> --dart-define=HELPI_ENTORNO=local
   ```

## Pruebas automatizadas

- **Análisis estático y pruebas Flutter:**
  ```powershell
  flutter analyze
  flutter test
  ```
- **Pruebas del backend:**
  ```powershell
  cd servidor_helpi
  node --test test/*.test.js
  ```

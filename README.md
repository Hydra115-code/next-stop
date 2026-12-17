# NextStop

Aplicación móvil informativa de seguimiento de transporte público.  
Permite a pasajeros consultar rutas, ubicación aproximada de unidades, estado del servicio y estimaciones de llegada. Los choferes reportan su posición y gestionan el estado de su recorrido desde la misma app.

> **La ubicación se publica con un retraso intencional de 2 minutos y precisión reducida (~110 m) por motivos de seguridad.** El sistema no admite reservaciones, pagos ni ninguna función propia de plataformas de transporte privado.

---

## Tabla de contenidos

1. [Estructura del proyecto](#1-estructura-del-proyecto)
2. [Requisitos](#2-requisitos)
3. [Clonar el repositorio](#3-clonar-el-repositorio)
4. [Configurar y levantar el backend](#4-configurar-y-levantar-el-backend)
5. [Correr la app Flutter](#5-correr-la-app-flutter)
6. [Cuentas de prueba](#6-cuentas-de-prueba)
7. [Endpoints de la API](#7-endpoints-de-la-api)
8. [Arquitectura](#8-arquitectura)
9. [Variables de entorno](#9-variables-de-entorno)
10. [Flujo de la ubicación](#10-flujo-de-la-ubicación)
11. [Ramas del repositorio](#11-ramas-del-repositorio)

---

## 1. Estructura del proyecto

```
next-stop/
├── backend/                  # API REST en Node.js + Express
│   ├── src/
│   │   ├── index.js          # Punto de entrada del servidor
│   │   ├── db/
│   │   │   └── conexion.js   # Conexión SQLite (node:sqlite nativo)
│   │   ├── middleware/
│   │   │   └── autenticar.js # Verificación JWT y control de roles
│   │   ├── controllers/
│   │   │   ├── authController.js    # Login y registro
│   │   │   ├── publicoController.js # Rutas, unidades, ETA, avisos (sin auth)
│   │   │   ├── choferController.js  # Panel del chofer (rol: chofer)
│   │   │   ├── panelController.js   # Panel operador (rol: operador|admin)
│   │   │   └── adminController.js   # Gestión completa (rol: administrador)
│   │   └── routes/
│   │       ├── auth.js
│   │       ├── publico.js
│   │       ├── chofer.js
│   │       ├── panel.js
│   │       └── admin.js
│   ├── .env.example          # Plantilla de variables de entorno
│   └── package.json
│
├── mobile/                   # App Flutter
│   ├── lib/
│   │   ├── main.dart         # Punto de entrada + splash router
│   │   ├── core/
│   │   │   ├── constants/    # URLs base, claves de storage, intervalos
│   │   │   ├── theme/        # Colores, tipografía, temas claro/oscuro
│   │   │   ├── models/       # Modelos de datos (Usuario, Ruta, Unidad, ETA, Aviso)
│   │   │   └── services/     # ApiService (HTTP) y AuthService (almacenamiento seguro)
│   │   └── features/
│   │       ├── auth/screens/     # LoginScreen (tabs Iniciar sesión / Crear cuenta)
│   │       ├── chofer/screens/   # ChoferScreen (3 estados del recorrido)
│   │       ├── pasajero/screens/ # PasajeroScreen (mapa OSM + ETA + avisos)
│   │       └── shared/widgets/   # NextStopLogo, BusIllustration, MenuOverlay, AppBar
│   ├── pubspec.yaml
│   └── android/app/src/main/AndroidManifest.xml
│
├── esquema/
│   └── nextstop_esquema.sql  # Esquema SQLite completo con triggers y vistas
├── datos/
│   └── seed.sql              # Datos de prueba (rutas, unidades, choferes, avisos)
├── scripts/
│   └── crear_bd.mjs          # Script para crear/recrear la base de datos
├── consultas/
│   └── consultas_api.sql     # Consultas SQL documentadas por endpoint
├── diagramas/
│   └── diagrama_er.mmd       # Diagrama entidad-relación (Mermaid)
└── nextstop.db               # Base de datos SQLite (generada, no versionada)
```

---

## 2. Requisitos

| Herramienta | Versión mínima | Para qué |
|-------------|----------------|----------|
| Node.js | 22+ (recomendado 26) | Backend (usa `node:sqlite` nativo) |
| npm | 10+ | Dependencias del backend |
| Flutter SDK | 3.19+ | App móvil |
| Dart SDK | 3.3+ | Incluido con Flutter |
| Git | cualquier versión reciente | Control de versiones |
| Android Studio o VS Code con extensión Flutter | — | Desarrollo y emulador |

> El backend **no requiere instalar ningún cliente SQLite externo**. Usa el módulo `node:sqlite` integrado en Node 22+.

---

## 3. Clonar el repositorio

```bash
git clone https://github.com/Hydra115-code/next-stop.git
cd next-stop
git checkout db_manager
```

> La rama `db_manager` contiene el esquema de la base de datos, el backend y la app Flutter.  
> La rama `main` es la rama base del repositorio (solo tiene el README inicial).

---

## 4. Configurar y levantar el backend

### 4.1 Instalar dependencias

```bash
cd backend
npm install
```

### 4.2 Crear el archivo `.env`

```bash
cp .env.example .env
```

Edita `.env` si necesitas cambiar el puerto o la clave JWT:

```env
PORT=3000
DB_PATH=../nextstop.db
JWT_SECRET=cambia_esto_por_un_secreto_seguro
JWT_EXPIRES_IN=8h
NODE_ENV=development
```

### 4.3 Crear la base de datos

Desde la **raíz del repositorio** (no desde `backend/`):

```bash
# Solo esquema, sin datos
node scripts/crear_bd.mjs

# Con datos de prueba (rutas, unidades, choferes, avisos)
node scripts/crear_bd.mjs --con-datos
```

Esto genera `nextstop.db` en la raíz del proyecto.

### 4.4 Iniciar el servidor

```bash
# Desde la carpeta backend/

# Modo producción
npm start

# Modo desarrollo (recarga automática con nodemon)
npm run dev
```

La API queda disponible en `http://localhost:3000`.  
Verifica que esté corriendo:

```
GET http://localhost:3000/health
→ { "estado": "ok", "hora": "2026-12-05T..." }
```

En modo desarrollo, `npm run dev` actualiza las posiciones de demostración cada 15 segundos. La API pública publica la última posición con 2 minutos de retraso y una precisión aproximada de 110 metros. En la app del chofer, el GPS se envía cada 15 segundos mientras el recorrido está activo y NextStop permanece abierto. Al pasar a segundo plano se pausa el envío; el seguimiento continuo en segundo plano requiere una implementación nativa adicional.

---

## 5. Correr la app Flutter

### 5.1 Instalar dependencias

```bash
cd mobile
flutter pub get
```

### 5.2 Configurar la URL del backend

Abre `lib/core/constants/app_constants.dart` y ajusta `baseUrl` según dónde corras el backend:

| Escenario | URL |
|-----------|-----|
| Emulador Android | `http://10.0.2.2:3000` |
| Dispositivo físico en la misma red Wi-Fi | `http://192.168.X.X:3000` (IP local de tu PC) |
| Servidor desplegado | `https://tu-dominio.com` |

### 5.3 Correr en emulador o dispositivo

```bash
# Ver dispositivos disponibles
flutter devices

# Correr en el dispositivo conectado
flutter run

# Correr en un dispositivo específico
flutter run -d emulator-5554
```

Al iniciar sesión, la app abre el portal según el rol: pasajero, chofer o panel del personal. El chofer inicia/finaliza su recorrido y, con permiso GPS, comparte la ubicación. El estado no se cambia manualmente desde el panel. El administrador administra rutas, asigna unidad/chofer/hora de salida y gestiona avisos; el operador consulta unidades y gestiona avisos.

### 5.4 Compilar APK de debug para instalar en dispositivo

```bash
flutter build apk --debug
# El APK queda en: build/app/outputs/flutter-apk/app-debug.apk
```

### 5.5 Compilar APK de release

```bash
flutter build apk --release
```

---

## 6. Cuentas de prueba

Todas las cuentas usan la contraseña: **`nextstop2026`**

| Correo | Rol | Descripción |
|--------|-----|-------------|
| `admin@nextstop.test` | administrador | Acceso total al panel |
| `operador@nextstop.test` | operador | Gestión de unidades y avisos |
| `chofer1@nextstop.test` | chofer | Unidad U-01, en ruta (caso principal) |
| `chofer2@nextstop.test` | chofer | Unidad U-02, retrasada |
| `chofer3@nextstop.test` | chofer | Sin unidad asignada |
| `pasajero.demo@nextstop.test` | pasajero | Consulta de rutas y llegadas |

Las cuentas anteriores se crean con `node scripts/crear_bd.mjs --con-datos`. Ese comando **recrea la base de datos**. Detén el backend y haz una copia del archivo `nextstop.db` antes de ejecutarlo; no lo uses para iniciar normalmente el proyecto.

---

## 7. Endpoints de la API

### Autenticación

| Método | Ruta | Descripción |
|--------|------|-------------|
| POST | `/auth/login` | Inicia sesión. Body: `{ correo, contrasena }` |
| GET | `/auth/perfil` | Devuelve el perfil de la sesión autenticada |
| POST | `/auth/registro` | Crea cuenta de pasajero. Body: `{ nombre_completo, nombre_usuario, correo, contrasena, acepta_terminos: true }` |
| POST | `/auth/recuperar` | Solicita un código temporal por correo (10 minutos). |
| POST | `/auth/restablecer` | Cambia la contraseña con `{ correo, codigo, contrasena_nueva }`. |
| PATCH | `/auth/contrasena` | Cambia la contraseña autenticada con la clave actual. |
| DELETE | `/auth/cuenta` | Elimina la cuenta autenticada tras confirmar la contraseña. |

La recuperación admite Gmail SMTP o Resend. Para Gmail, activa la verificación en dos pasos de la cuenta, crea una contraseña de aplicación y configura `GMAIL_USER` y `GMAIL_APP_PASSWORD` en `backend/.env`. Para Resend, configura `RESEND_API_KEY` y `EMAIL_FROM` con un dominio verificado. En desarrollo, sin credenciales de correo, el código aparece en la terminal del backend.

### Público (sin token)

| Método | Ruta | Descripción |
|--------|------|-------------|
| GET | `/rutas` | Lista rutas activas con conteo de unidades en servicio |
| GET | `/rutas/:id` | Detalle de una ruta |
| GET | `/rutas/:id/trazo` | Polilínea del recorrido para el mapa |
| GET | `/rutas/:id/paradas` | Paradas ordenadas de la ruta |
| GET | `/rutas/:id/unidades` | Unidades activas con posición pública (con retraso) |
| GET | `/rutas/:id/avisos` | Avisos vigentes de la ruta |
| GET | `/unidades/:id` | Detalle de una unidad |
| GET | `/unidades/:id/eta?parada_id=X` | Estimación de llegada a una parada |
| GET | `/avisos` | Todos los avisos generales vigentes |

### Chofer (token + rol `chofer`)

| Método | Ruta | Descripción |
|--------|------|-------------|
| GET | `/chofer/unidad` | Unidad asignada al chofer autenticado |
| POST | `/chofer/posiciones` | Enviar posición GPS. Body: `{ latitud, longitud, capturada_en, velocidad_kmh? }` |
| PATCH | `/chofer/unidad/estado` | Inicia (`en_ruta`) o finaliza (`recorrido_finalizado`) el recorrido |

### Panel (token + rol `operador` o `administrador`)

| Método | Ruta | Descripción |
|--------|------|-------------|
| GET | `/panel/unidades` | Lista todas las unidades |
| GET | `/panel/avisos` | Lista todos los avisos con su situación |
| POST | `/panel/avisos` | Crear aviso (queda como borrador) |
| PATCH | `/panel/avisos/:id/publicacion` | Publicar / despublicar aviso |
| DELETE | `/panel/avisos/:id` | Eliminar aviso |

### Administrador (token + rol `administrador`)

| Método | Ruta | Descripción |
|--------|------|-------------|
| GET | `/admin/usuarios` | Lista todos los usuarios |
| POST | `/admin/usuarios` | Crear usuario con rol específico |
| PATCH | `/admin/usuarios/:usuario_destino_id` | Activar / desactivar usuario |
| GET | `/admin/choferes` | Lista choferes activos (para selects) |
| GET | `/admin/rutas` | Lista rutas activas e inactivas |
| POST | `/admin/rutas` | Crear ruta |
| PATCH | `/admin/rutas/:ruta_id/asignaciones` | Asignar unidad, chofer y hora `HH:mm`; deja al menos 31 minutos entre salidas de la misma ruta |
| PATCH | `/admin/rutas/:ruta_id/estado` | Retirar/reactivar la ruta; al retirarla libera sus unidades y choferes |
| DELETE | `/admin/rutas/:ruta_id` | Eliminar ruta y liberar asignaciones (no si hay unidades en recorrido) |
| DELETE | `/admin/rutas/:ruta_id/unidades/:unidad_id` | Liberar una unidad de la ruta |
| POST | `/admin/unidades` | Crear unidad con número económico, placa y serie |
| PATCH | `/admin/unidades/:unidad_id/identificacion` | Editar número económico, placa y serie |
| GET | `/admin/parametros` | Ver parámetros del sistema |
| PATCH | `/admin/parametros/:clave` | Modificar parámetro |
| GET | `/admin/bitacora` | Historial de cambios (últimos 200) |

---

## 8. Arquitectura

```
┌─────────────────────────────┐
│    App Flutter (mobile/)    │  ← pasajero o chofer
│  ApiService (HTTP + JWT)    │
└────────────┬────────────────┘
             │ HTTP REST JSON
┌────────────▼────────────────┐
│  Backend Node.js (backend/) │
│  Express · JWT · bcrypt     │
│  Rutas: /auth /publico      │
│          /chofer /panel     │
│          /admin             │
└────────────┬────────────────┘
             │ node:sqlite
┌────────────▼────────────────┐
│  nextstop.db  (SQLite)      │
│  Tablas: usuario, ruta,     │
│  parada, unidad, posicion,  │
│  aviso, bitacora, parametro │
│  Vistas: vista_posicion_    │
│  publica, vista_unidad_     │
│  publica, vista_aviso_      │
│  vigente                    │
└─────────────────────────────┘
```

**Capas de la app Flutter:**

```
main.dart (SplashRouter)
    ↓ decide por rol
LoginScreen ──→ ChoferScreen | PasajeroScreen
                    ↓               ↓
              ApiService      ApiService
              AuthService     AuthService
                    ↓               ↓
              core/models    core/models
```

---

## 9. Variables de entorno

Archivo `backend/.env` (nunca subir al repositorio):

| Variable | Valor por defecto | Descripción |
|----------|-------------------|-------------|
| `PORT` | `3000` | Puerto del servidor Express |
| `DB_PATH` | `../nextstop.db` | Ruta a la base de datos SQLite relativa a `backend/` |
| `JWT_SECRET` | — | Secreto para firmar tokens JWT. Usa una cadena larga y aleatoria en producción |
| `JWT_EXPIRES_IN` | `8h` | Duración del token |
| `NODE_ENV` | `development` | Entorno. En `production` los errores internos no revelan detalles |

---

## 10. Flujo de la ubicación

```
Chofer (GPS del teléfono)
    │  POST /chofer/posiciones
    │  { latitud, longitud, capturada_en }
    ▼
tabla posicion  ──── PRIVADA ────────────────────────────────────────
                                                                     │
                              vista_posicion_publica                 │
                              ┌─────────────────────────────┐       │
                              │ WHERE capturada_en ≤ ahora  │       │
                              │       - retraso_segundos    │◄──────┘
                              │                             │
                              │ ROUND(lat, 3 decimales)     │  ~110 m
                              │ ROUND(lng, 3 decimales)     │
                              └────────────┬────────────────┘
                                           │
                              GET /rutas/:id/unidades
                                           │
                                           ▼
                              Pasajero ve posición aproximada
                              con aviso "Ubicación aproximada por seguridad"
```

Los parámetros del retraso y precisión se ajustan en tiempo real desde `GET/PATCH /admin/parametros`.

Las ETAs son estimaciones simplificadas a partir de la distancia restante y la velocidad promedio configurada; no son una garantía de llegada. Para rutas simuladas, el movimiento es de demostración. La app muestra la razón cuando falta una posición o ya está desactualizada.

---

## 11. Ramas del repositorio

| Rama | Contenido |
|------|-----------|
| `main` | Rama base (README inicial) |
| `db_manager` | Esquema de BD, seed, backend completo y app Flutter |

El desarrollo continúa en `db_manager`. Para integrar cambios a `main`:

```bash
git checkout main
git merge db_manager
git push origin main
```

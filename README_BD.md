# Base de datos Nextstop

| Carpeta / archivo | Contenido |
|---|---|
| `esquema/nextstop_esquema.sql` | Tablas, triggers y vistas. Cada columna indica qué valores acepta. |
| `diagramas/diagrama_er.mmd` | Diagrama entidad-relación en Mermaid (para Lucidchart o GitHub). |
| `datos/seed.sql` | Datos de prueba simulados que cubren CA01-CA09. |
| `consultas/consultas_api.sql` | SQL de cada endpoint, con parámetros, permisos y errores esperados. |
| `scripts/crear_bd.mjs` | Borra y vuelve a crear `nextstop.db` desde el esquema. |
| `nextstop.db` | Base generada localmente. |

## Regenerar la base de datos

Requiere Node.js 22.5 o superior (SQLite >= 3.38). Ejecutar desde la raíz del repo:

```bash
node scripts/crear_bd.mjs              # solo estructura
node scripts/crear_bd.mjs --con-datos  # estructura + seed
```

Las fechas del seed son relativas al momento de carga. Recargar antes de cada sesión de pruebas o de la demo.

## Tablas y vistas principales

- **Tablas (`STRICT`)**: `parametro`, `usuario`, `restablecimiento_contrasena`, `ruta`, `ruta_trazo`, `parada`, `unidad`, `posicion` (privada), `aviso` y `bitacora`.
- **Vistas públicas**:
  - `vista_posicion_publica`: aplica retraso de publicación (120 s por defecto) y redondeo de coordenadas (3 decimales, ~110 m).
  - `vista_unidad_publica`: unidades con ruta activa, última posición pública y bandera `posicion_esta_desactualizada`.
  - `vista_aviso_vigente`: avisos publicados dentro de su ventana de vigencia.

## Cuentas de prueba

Contraseña de todas: `nextstop2026` (hash bcrypt, costo 10). Solo para entorno local.

| Correo | Rol | Notas |
|---|---|---|
| `admin@nextstop.test` | administrador | |
| `operador@nextstop.test` | operador | |
| `chofer1@nextstop.test` | chofer | Maneja U-01 (turno matutino) |
| `chofer2@nextstop.test` | chofer | Maneja U-02 (turno vespertino) |
| `chofer3@nextstop.test` | chofer | Sin unidad: no puede enviar posiciones |
| `operador.inactivo@nextstop.test` | operador | Inactivo: el login debe rechazarse |

## Escenario del seed

| Unidad | Ruta | Turno | Estado | Qué prueba |
|---|---|---|---|---|
| U-01 | R1 | matutino | en_ruta | Recorrido en curso. La última posición es de "ahora", pero se publica la de hace 120 s (CA03, CA04). |
| U-02 | R1 | vespertino | retrasada | Dejó de reportar hace 2 h -> desactualizada (CA08). Tiene aviso de retraso. |
| U-03 | R1 | - | fuera_de_servicio | Sin posiciones -> ubicación y ETA no disponibles (CA07). |
| U-04 | R2 | - | recorrido_finalizado | Terminó hace 30 min, posiciones del simulador. |
| U-05 | - | - | fuera_de_servicio | Sin ruta: no aparece en la app. |
| U-06 | R3 | - | en_ruta | Ruta inactiva: no aparece en la app. |

Avisos: 1, 2 y 3 visibles. El 4 es borrador, el 5 está vencido y el 6 está programado para mañana; ninguno de esos tres debe verse.

## Roles

| Rol | Inicia sesión | Qué puede hacer |
|---|---|---|
| Ciudadano / Pasajero | Opcional | Consultar rutas, unidades, posiciones públicas y avisos vigentes. |
| Chofer | Sí | Enviar posiciones y cambiar el estado solo de la unidad que tiene asignada. |
| Operador | Sí | Cambiar el estado de cualquier unidad, crear y publicar avisos. |
| Administrador | Sí | Todo lo anterior y gestionar usuarios, rutas, paradas, unidades y parámetros. |

## Acuerdos del equipo

**Backend**
- Las consultas de cada endpoint están en `consultas/consultas_api.sql`, separadas por `-- @consulta nombre`.
- `:usuario_id` sale siempre de la sesión, nunca del cuerpo de la petición.
- Por conexión: `PRAGMA foreign_keys = ON;` y `PRAGMA journal_mode = WAL;`
- Endpoints públicos leen solo `vista_unidad_publica`, `vista_posicion_publica` y `vista_aviso_vigente`.
- Toda escritura con sesión inserta su fila en `bitacora` dentro de la misma transacción.

**Frontend**
- Fechas en segundos Unix UTC; la conversión a hora local es del cliente.
- `latitud = NULL` en `vista_unidad_publica` -> "ubicación no disponible".
- `posicion_esta_desactualizada = 1` -> aviso de información desactualizada (CA08).
- `es_simulada = 1` -> rotular como datos de demostración.

**QA**: códigos de error que devuelve la BD

| Código | Cuándo |
|---|---|
| `POSICION_FUERA_DE_ORDEN` | Posición igual o más antigua que la última de esa unidad (CA03). |
| `CHOFER_NO_ASIGNADO_A_LA_UNIDAD` | Un chofer reporta una unidad que no es la suya. |
| `EL_USUARIO_NO_ES_CHOFER_ACTIVO` | Se asigna a una unidad un usuario que no es chofer o está inactivo. |
| `CHOFER_TIENE_UNIDAD_ASIGNADA` | Se cambia el rol de un chofer que aún tiene unidad. |

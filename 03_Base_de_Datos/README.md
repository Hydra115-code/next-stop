# 03_Base_de_Datos - Nextstop

Entregable de base de datos en SQLite (`STRICT`, requiere SQLite >= 3.38 / Node.js 22.5+), armado a partir de los commits reales del repositorio `Hydra115-code/next-stop`.

## Contenido

| Carpeta / archivo | Descripción |
|---|---|
| `Diccionario_de_Datos.pdf` | Diccionario de datos con las 10 entidades, atributos, tipos, longitudes/rangos, restricciones (`PK`, `FK`, `NOT NULL`, `UNIQUE`, `DEFAULT`, `CHECK`), vistas y triggers. |
| `diagrama_er/diagrama_er.pdf` | Diagrama entidad-relación final en PDF (exportado desde Lucidchart). |
| `diagrama_er/diagrama_er.svg` | Diagrama entidad-relación en SVG (Lucidchart). |
| `diagrama_er/diagrama_er.mmd` | Código fuente del diagrama entidad-relación en Mermaid. |
| `ddl/01_schema.sql` | Script DDL completo para crear la estructura desde cero (10 tablas, 9 índices, 12 triggers, 3 vistas públicas y catálogo inicial de `parametro`). |
| `dml/02_seed.sql` | Script DML con los 6 usuarios de prueba de `datos/seed.sql` y el escenario simulado CA01-CA09 (3 rutas, 14 paradas, 43 puntos de trazo, 6 unidades, 53 posiciones, 6 avisos y 6 registros de bitácora). |
| `dml/consultas_api.sql` | Catálogo SQL base de referencia del diseño inicial (`8244f58`, 32 consultas con `-- @consulta nombre`); el backend actual ejecuta sus consultas desde `backend/src/controllers/*.js`. |
| `respaldo/nextstop_respaldo.db` | Archivo SQLite listo para usar, generado desde `01_schema.sql` y `02_seed.sql` (sin datos personales reales). |
| `respaldo/nextstop_respaldo.sql` | Volcado SQL completo (estructura, datos, índices, triggers y vistas) del respaldo. |
| `respaldo/restaurar_bd.mjs` | Script en Node.js para recrear la BD desde `01_schema.sql` + `02_seed.sql` o restaurarla desde `nextstop_respaldo.sql`. |

## Evolución en commits reales

| Commit | Autor | Fecha | Cambios en la base de datos |
|---|---|---|---|
| `8244f58` | `Hydra115-code` | 2026-11-30 | Esquema inicial en SQLite (9 tablas, 10 triggers, 3 vistas públicas), `seed.sql`, `consultas_api.sql`, `diagrama_er.mmd` y `crear_bd.mjs`. |
| `4bd1588` | `franciscojmag` | 2026-12-07 | Agrega rol `'pasajero'` en `usuario`, actualiza hash de contraseña demo a `nextstop2026` en `seed.sql` y conecta el backend por `node:sqlite`. |
| `51f4c2a` | `franciscojmag` | 2026-12-07 | Actualiza `nextstop.db` con pruebas del backend. |
| `c592c5b` | `franciscojmag` | 2026-12-09 | Agrega `nombre_usuario`, `terminos_aceptados_en`, tabla `restablecimiento_contrasena`, y en `unidad` agrega `placa`, `numero_serie`, `turno` y (vía `conexion.js`) `hora_salida`, índice único por `(ruta_id, hora_salida)` y triggers contra nombres de ruta duplicados. |
| `4756eff` | `Hydra115-code` | 2026-12-14 | Agrega `README_BD.md` en `db_manager` con cuentas de prueba, escenarios y códigos de error. |

## Cómo recrear o restaurar la BD

Requiere Node.js 22.5 o superior (usa `node:sqlite`, sin instalar clientes externos):

```bash
# Recrear desde ddl/01_schema.sql + dml/02_seed.sql
node respaldo/restaurar_bd.mjs

# Recrear solo estructura (sin datos de prueba)
node respaldo/restaurar_bd.mjs --sin-datos

# Restaurar desde el volcado SQL
node respaldo/restaurar_bd.mjs --desde-respaldo

# Guardar en otra ruta (ej. en la raíz del proyecto)
node respaldo/restaurar_bd.mjs --salida=../nextstop.db
```

## Cuentas de prueba (`dml/02_seed.sql`)

Contraseña de todas: `nextstop2026` (hash bcrypt, costo 10).

| Correo | Usuario | Rol | Notas |
|---|---|---|---|
| `admin@nextstop.test` | `admin` | administrador | Acceso completo |
| `operador@nextstop.test` | `operador` | operador | Unidades y avisos |
| `chofer1@nextstop.test` | `chofer1` | chofer | U-01, R1, matutino (`06:00`) |
| `chofer2@nextstop.test` | `chofer2` | chofer | U-02, R1, vespertino (`14:00`) |
| `chofer3@nextstop.test` | `chofer3` | chofer | Sin unidad asignada |
| `operador.inactivo@nextstop.test` | `operador.inactivo` | operador | Inactivo (login rechazado) |

Las cuentas con rol `pasajero` se registran directamente desde la app (`POST /auth/registro`).

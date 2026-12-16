-- Respaldo SQL completo de Nextstop (SQLite >= 3.38)
-- Generado desde ddl/01_schema.sql + dml/02_seed.sql

PRAGMA foreign_keys = OFF;
BEGIN TRANSACTION;

CREATE TABLE parametro (
    clave        TEXT PRIMARY KEY,
    valor        TEXT NOT NULL,        -- se guarda como texto, castear al leer
    descripcion  TEXT NOT NULL
) STRICT;

CREATE TABLE usuario (
    usuario_id             INTEGER PRIMARY KEY,
    nombre_completo        TEXT    NOT NULL CHECK (length(trim(nombre_completo)) > 0),
    nombre_usuario         TEXT    COLLATE NOCASE,
    correo                 TEXT    NOT NULL UNIQUE COLLATE NOCASE
                                   CHECK (correo LIKE '%_@_%._%'),
    terminos_aceptados_en  TEXT,
    hash_contrasena        TEXT    NOT NULL,      -- bcrypt
    rol                    TEXT    NOT NULL
                                   CHECK (rol IN ('administrador', 'operador', 'chofer', 'pasajero')),
    esta_activo            INTEGER NOT NULL DEFAULT 1 CHECK (esta_activo IN (0, 1)),
                                   -- 0 bloquea el login y libera la unidad si es chofer
    creado_en              INTEGER NOT NULL DEFAULT (unixepoch()),
    actualizado_en         INTEGER NOT NULL DEFAULT (unixepoch())
) STRICT;

CREATE TABLE restablecimiento_contrasena (
    restablecimiento_id  INTEGER PRIMARY KEY,
    usuario_id           INTEGER NOT NULL REFERENCES usuario (usuario_id) ON DELETE CASCADE,
    codigo_hash          TEXT    NOT NULL,
    expira_en            INTEGER NOT NULL,
    intentos             INTEGER NOT NULL DEFAULT 0 CHECK (intentos BETWEEN 0 AND 5),
    usado_en             INTEGER,
    enviado_en           INTEGER,
    creado_en            INTEGER NOT NULL DEFAULT (unixepoch())
) STRICT;

CREATE TABLE ruta (
    ruta_id         INTEGER PRIMARY KEY,
    clave           TEXT    NOT NULL UNIQUE,   -- etiqueta corta en UI, ej. 'R1'
    nombre          TEXT    NOT NULL,
    descripcion     TEXT,
    es_simulada     INTEGER NOT NULL DEFAULT 1 CHECK (es_simulada IN (0, 1)),
                    -- 1 obliga al front a rotular la ruta como demostracion
    esta_activa     INTEGER NOT NULL DEFAULT 1 CHECK (esta_activa IN (0, 1)),
                    -- 0 la oculta de las vistas publicas
    creado_en       INTEGER NOT NULL DEFAULT (unixepoch()),
    actualizado_en  INTEGER NOT NULL DEFAULT (unixepoch())
) STRICT;

CREATE TABLE ruta_trazo (
    ruta_id    INTEGER NOT NULL REFERENCES ruta (ruta_id) ON DELETE CASCADE,
    secuencia  INTEGER NOT NULL CHECK (secuencia >= 1),
    latitud    REAL    NOT NULL CHECK (latitud  BETWEEN  -90 AND  90),
    longitud   REAL    NOT NULL CHECK (longitud BETWEEN -180 AND 180),
    PRIMARY KEY (ruta_id, secuencia)
) STRICT;

CREATE TABLE parada (
    parada_id                     INTEGER PRIMARY KEY,
    ruta_id                       INTEGER NOT NULL REFERENCES ruta (ruta_id) ON DELETE CASCADE,
    orden                         INTEGER NOT NULL CHECK (orden >= 1),
    nombre                        TEXT    NOT NULL,
    latitud                       REAL    NOT NULL CHECK (latitud  BETWEEN  -90 AND  90),
    longitud                      REAL    NOT NULL CHECK (longitud BETWEEN -180 AND 180),
    distancia_desde_inicio_metros REAL    NOT NULL DEFAULT 0
                                          CHECK (distancia_desde_inicio_metros >= 0),
                                          -- acumulada sobre el trazo; la parada 1 vale 0
    UNIQUE (ruta_id, orden)               -- cubre tambien las busquedas por ruta
) STRICT;

CREATE TABLE unidad (
    unidad_id              INTEGER PRIMARY KEY,
    numero_economico       TEXT    NOT NULL UNIQUE,
    placa                  TEXT    COLLATE NOCASE,
    numero_serie           TEXT    COLLATE NOCASE,
    ruta_id                INTEGER REFERENCES ruta (ruta_id) ON DELETE SET NULL,
                                   -- NULL: sin ruta, no aparece en vistas publicas
    turno                  TEXT    CHECK (turno IS NULL OR turno IN ('matutino', 'vespertino')),
    hora_salida            TEXT,   -- formato HH:MM, usado para evitar choques de salida
    chofer_asignado_id     INTEGER UNIQUE REFERENCES usuario (usuario_id) ON DELETE SET NULL,
                                   -- un chofer por unidad y una unidad por chofer;
                                   -- trigger exige rol chofer y cuenta activa
    estado                 TEXT    NOT NULL DEFAULT 'fuera_de_servicio'
                                   CHECK (estado IN ('en_ruta',
                                                     'retrasada',
                                                     'fuera_de_servicio',
                                                     'recorrido_finalizado')),
    estado_actualizado_en  INTEGER NOT NULL DEFAULT (unixepoch()),   -- mantenido por trigger
    es_simulada            INTEGER NOT NULL DEFAULT 1 CHECK (es_simulada IN (0, 1)),
    creado_en              INTEGER NOT NULL DEFAULT (unixepoch())
) STRICT;

CREATE TABLE posicion (
    posicion_id            INTEGER PRIMARY KEY,
    unidad_id              INTEGER NOT NULL REFERENCES unidad (unidad_id) ON DELETE CASCADE,
    latitud                REAL    NOT NULL CHECK (latitud  BETWEEN  -90 AND  90),
    longitud               REAL    NOT NULL CHECK (longitud BETWEEN -180 AND 180),
    capturada_en           INTEGER NOT NULL,
                           -- reloj del emisor; estrictamente creciente por unidad (trigger)
    recibida_en            INTEGER NOT NULL DEFAULT (unixepoch()),
    velocidad_kmh          REAL    CHECK (velocidad_kmh IS NULL OR velocidad_kmh BETWEEN 0 AND 150),
    es_simulada            INTEGER NOT NULL DEFAULT 1 CHECK (es_simulada IN (0, 1)),
    enviada_por_usuario_id INTEGER REFERENCES usuario (usuario_id) ON DELETE SET NULL,
                           -- chofer emisor; NULL = simulador
    CHECK (capturada_en <= recibida_en + 60)   -- tolerancia de 60 s al desfase de relojes
) STRICT;

CREATE TABLE aviso (
    aviso_id        INTEGER PRIMARY KEY,
    tipo            TEXT    NOT NULL
                            CHECK (tipo IN ('retraso', 'horario', 'suspension', 'incidencia')),
    titulo          TEXT    NOT NULL CHECK (length(titulo)  BETWEEN 1 AND 80),
    mensaje         TEXT    NOT NULL CHECK (length(mensaje) BETWEEN 1 AND 500),
    ruta_id         INTEGER REFERENCES ruta   (ruta_id)   ON DELETE CASCADE,
    unidad_id       INTEGER REFERENCES unidad (unidad_id) ON DELETE CASCADE,
    esta_publicado  INTEGER NOT NULL DEFAULT 0 CHECK (esta_publicado IN (0, 1)),
                            -- 0 = borrador, visible solo en el panel
    vigente_desde   INTEGER NOT NULL,
    vigente_hasta   INTEGER,                    -- NULL = indefinido
    creado_por      INTEGER NOT NULL REFERENCES usuario (usuario_id),
    creado_en       INTEGER NOT NULL DEFAULT (unixepoch()),
    actualizado_en  INTEGER NOT NULL DEFAULT (unixepoch()),
    CHECK (vigente_hasta IS NULL OR vigente_hasta > vigente_desde)
) STRICT;

CREATE TABLE bitacora (
    bitacora_id     INTEGER PRIMARY KEY,
    usuario_id      INTEGER REFERENCES usuario (usuario_id) ON DELETE SET NULL,
    tabla_afectada  TEXT    NOT NULL
                            CHECK (tabla_afectada IN ('usuario', 'ruta', 'ruta_trazo', 'parada',
                                                      'unidad', 'aviso', 'parametro')),
    registro_id     INTEGER NOT NULL,
    accion          TEXT    NOT NULL
                            CHECK (accion IN ('crear', 'modificar', 'eliminar',
                                              'cambiar_estado', 'publicar', 'despublicar')),
    valor_anterior  TEXT,                       -- JSON; NULL en 'crear'
    valor_nuevo     TEXT,                       -- JSON; NULL en 'eliminar'
    realizado_en    INTEGER NOT NULL DEFAULT (unixepoch()),
    CHECK (valor_anterior IS NULL OR json_valid(valor_anterior)),
    CHECK (valor_nuevo    IS NULL OR json_valid(valor_nuevo))
) STRICT;

INSERT INTO "parametro" ("clave", "valor", "descripcion") VALUES ('retraso_publicacion_segundos', '120', 'Antiguedad minima de una posicion para publicarse (CA04).');
INSERT INTO "parametro" ("clave", "valor", "descripcion") VALUES ('decimales_precision', '3', 'Decimales de la coordenada publicada. 3 = ~110 m.');
INSERT INTO "parametro" ("clave", "valor", "descripcion") VALUES ('antiguedad_maxima_segundos', '600', 'A partir de esta antiguedad la posicion publicada se marca desactualizada (CA08).');
INSERT INTO "parametro" ("clave", "valor", "descripcion") VALUES ('velocidad_promedio_kmh', '20', 'Velocidad usada para convertir distancia restante en minutos de ETA (CA07).');

INSERT INTO "usuario" ("usuario_id", "nombre_completo", "nombre_usuario", "correo", "terminos_aceptados_en", "hash_contrasena", "rol", "esta_activo", "creado_en", "actualizado_en") VALUES (1, 'Administrador Prueba', 'admin', 'admin@nextstop.test', NULL, '$2b$10$Jrrw6Fle8CEFcDnOvTkmFugrqYCbjwvxJzRt5LcSTPmBYb5vWh7LW', 'administrador', 1, 1797381862, 1797381862);
INSERT INTO "usuario" ("usuario_id", "nombre_completo", "nombre_usuario", "correo", "terminos_aceptados_en", "hash_contrasena", "rol", "esta_activo", "creado_en", "actualizado_en") VALUES (2, 'Operador Prueba', 'operador', 'operador@nextstop.test', NULL, '$2b$10$Jrrw6Fle8CEFcDnOvTkmFugrqYCbjwvxJzRt5LcSTPmBYb5vWh7LW', 'operador', 1, 1797381862, 1797381862);
INSERT INTO "usuario" ("usuario_id", "nombre_completo", "nombre_usuario", "correo", "terminos_aceptados_en", "hash_contrasena", "rol", "esta_activo", "creado_en", "actualizado_en") VALUES (3, 'Chofer Uno', 'chofer1', 'chofer1@nextstop.test', NULL, '$2b$10$Jrrw6Fle8CEFcDnOvTkmFugrqYCbjwvxJzRt5LcSTPmBYb5vWh7LW', 'chofer', 1, 1797381862, 1797381862);
INSERT INTO "usuario" ("usuario_id", "nombre_completo", "nombre_usuario", "correo", "terminos_aceptados_en", "hash_contrasena", "rol", "esta_activo", "creado_en", "actualizado_en") VALUES (4, 'Chofer Dos', 'chofer2', 'chofer2@nextstop.test', NULL, '$2b$10$Jrrw6Fle8CEFcDnOvTkmFugrqYCbjwvxJzRt5LcSTPmBYb5vWh7LW', 'chofer', 1, 1797381862, 1797381862);
INSERT INTO "usuario" ("usuario_id", "nombre_completo", "nombre_usuario", "correo", "terminos_aceptados_en", "hash_contrasena", "rol", "esta_activo", "creado_en", "actualizado_en") VALUES (5, 'Chofer Sin Unidad', 'chofer3', 'chofer3@nextstop.test', NULL, '$2b$10$Jrrw6Fle8CEFcDnOvTkmFugrqYCbjwvxJzRt5LcSTPmBYb5vWh7LW', 'chofer', 1, 1797381862, 1797381862);
INSERT INTO "usuario" ("usuario_id", "nombre_completo", "nombre_usuario", "correo", "terminos_aceptados_en", "hash_contrasena", "rol", "esta_activo", "creado_en", "actualizado_en") VALUES (6, 'Operador Inactivo', 'operador.inactivo', 'operador.inactivo@nextstop.test', NULL, '$2b$10$Jrrw6Fle8CEFcDnOvTkmFugrqYCbjwvxJzRt5LcSTPmBYb5vWh7LW', 'operador', 0, 1797381862, 1797381862);
INSERT INTO "usuario" ("usuario_id", "nombre_completo", "nombre_usuario", "correo", "terminos_aceptados_en", "hash_contrasena", "rol", "esta_activo", "creado_en", "actualizado_en") VALUES (7, 'Pasajero Prueba', 'pasajero', 'pasajero@nextstop.test', NULL, '$2b$10$Jrrw6Fle8CEFcDnOvTkmFugrqYCbjwvxJzRt5LcSTPmBYb5vWh7LW', 'pasajero', 1, 1797381862, 1797381862);

INSERT INTO "ruta" ("ruta_id", "clave", "nombre", "descripcion", "es_simulada", "esta_activa", "creado_en", "actualizado_en") VALUES (1, 'R1', 'Centro - Universidad', 'Ruta de demostracion, recorrido norte a sur.', 1, 1, 1797381862, 1797381862);
INSERT INTO "ruta" ("ruta_id", "clave", "nombre", "descripcion", "es_simulada", "esta_activa", "creado_en", "actualizado_en") VALUES (2, 'R2', 'Poniente - Oriente', 'Ruta corta de demostracion.', 1, 1, 1797381862, 1797381862);
INSERT INTO "ruta" ("ruta_id", "clave", "nombre", "descripcion", "es_simulada", "esta_activa", "creado_en", "actualizado_en") VALUES (3, 'R3', 'Base Norte', 'Ruta dada de baja.', 1, 0, 1797381862, 1797381862);

INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 1, 19.427, -99.1677);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 2, 19.424067, -99.168007);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 3, 19.421133, -99.168313);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 4, 19.4182, -99.16862);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 5, 19.415267, -99.168927);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 6, 19.412333, -99.169233);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 7, 19.4094, -99.16954);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 8, 19.406467, -99.169847);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 9, 19.403667, -99.1704);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 10, 19.401, -99.1712);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 11, 19.398333, -99.172);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 12, 19.395667, -99.1728);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 13, 19.393, -99.1736);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 14, 19.390333, -99.1744);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 15, 19.387667, -99.1752);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 16, 19.385, -99.176);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 17, 19.381667, -99.1764);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 18, 19.378333, -99.1768);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 19, 19.375, -99.1772);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 20, 19.371667, -99.1776);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 21, 19.368333, -99.178);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 22, 19.365, -99.1784);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 23, 19.361667, -99.1788);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 24, 19.358133, -99.179267);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 25, 19.3544, -99.1798);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 26, 19.350667, -99.180333);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 27, 19.346933, -99.180867);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 28, 19.3432, -99.1814);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 29, 19.339467, -99.181933);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 30, 19.335733, -99.182467);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (1, 31, 19.332, -99.183);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (2, 1, 19.4, -99.15);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (2, 2, 19.4005, -99.14625);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (2, 3, 19.401, -99.1425);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (2, 4, 19.4015, -99.13875);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (2, 5, 19.402, -99.135);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (2, 6, 19.4015, -99.13125);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (2, 7, 19.401, -99.1275);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (2, 8, 19.4005, -99.12375);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (2, 9, 19.4, -99.12);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (3, 1, 19.44, -99.14);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (3, 2, 19.4425, -99.135);
INSERT INTO "ruta_trazo" ("ruta_id", "secuencia", "latitud", "longitud") VALUES (3, 3, 19.445, -99.13);

INSERT INTO "parada" ("parada_id", "ruta_id", "orden", "nombre", "latitud", "longitud", "distancia_desde_inicio_metros") VALUES (1, 1, 1, 'Terminal Centro', 19.427, -99.1677, 0);
INSERT INTO "parada" ("parada_id", "ruta_id", "orden", "nombre", "latitud", "longitud", "distancia_desde_inicio_metros") VALUES (2, 1, 2, 'Plaza Principal', 19.415267, -99.168927, 1311);
INSERT INTO "parada" ("parada_id", "ruta_id", "orden", "nombre", "latitud", "longitud", "distancia_desde_inicio_metros") VALUES (3, 1, 3, 'Hospital General', 19.403667, -99.1704, 2611);
INSERT INTO "parada" ("parada_id", "ruta_id", "orden", "nombre", "latitud", "longitud", "distancia_desde_inicio_metros") VALUES (4, 1, 4, 'Mercado Municipal', 19.393, -99.1736, 3844);
INSERT INTO "parada" ("parada_id", "ruta_id", "orden", "nombre", "latitud", "longitud", "distancia_desde_inicio_metros") VALUES (5, 1, 5, 'Parque Central', 19.381667, -99.1764, 5141);
INSERT INTO "parada" ("parada_id", "ruta_id", "orden", "nombre", "latitud", "longitud", "distancia_desde_inicio_metros") VALUES (6, 1, 6, 'Biblioteca Publica', 19.368333, -99.178, 6633);
INSERT INTO "parada" ("parada_id", "ruta_id", "orden", "nombre", "latitud", "longitud", "distancia_desde_inicio_metros") VALUES (7, 1, 7, 'Facultades', 19.350667, -99.180333, 8613);
INSERT INTO "parada" ("parada_id", "ruta_id", "orden", "nombre", "latitud", "longitud", "distancia_desde_inicio_metros") VALUES (8, 1, 8, 'Terminal Universidad', 19.332, -99.183, 10707);
INSERT INTO "parada" ("parada_id", "ruta_id", "orden", "nombre", "latitud", "longitud", "distancia_desde_inicio_metros") VALUES (9, 2, 1, 'Estacion Poniente', 19.4, -99.15, 0);
INSERT INTO "parada" ("parada_id", "ruta_id", "orden", "nombre", "latitud", "longitud", "distancia_desde_inicio_metros") VALUES (10, 2, 2, 'Deportivo', 19.4015, -99.13875, 1192);
INSERT INTO "parada" ("parada_id", "ruta_id", "orden", "nombre", "latitud", "longitud", "distancia_desde_inicio_metros") VALUES (11, 2, 3, 'Clinica Familiar', 19.401, -99.1275, 2383);
INSERT INTO "parada" ("parada_id", "ruta_id", "orden", "nombre", "latitud", "longitud", "distancia_desde_inicio_metros") VALUES (12, 2, 4, 'Estacion Oriente', 19.4, -99.12, 3178);
INSERT INTO "parada" ("parada_id", "ruta_id", "orden", "nombre", "latitud", "longitud", "distancia_desde_inicio_metros") VALUES (13, 3, 1, 'Base Norte', 19.44, -99.14, 0);
INSERT INTO "parada" ("parada_id", "ruta_id", "orden", "nombre", "latitud", "longitud", "distancia_desde_inicio_metros") VALUES (14, 3, 2, 'Base Norte Final', 19.445, -99.13, 1187);

INSERT INTO "unidad" ("unidad_id", "numero_economico", "placa", "numero_serie", "ruta_id", "turno", "hora_salida", "chofer_asignado_id", "estado", "estado_actualizado_en", "es_simulada", "creado_en") VALUES (1, 'U-01', NULL, NULL, 1, 'matutino', '06:00', 3, 'en_ruta', 1797381862, 1, 1797381862);
INSERT INTO "unidad" ("unidad_id", "numero_economico", "placa", "numero_serie", "ruta_id", "turno", "hora_salida", "chofer_asignado_id", "estado", "estado_actualizado_en", "es_simulada", "creado_en") VALUES (2, 'U-02', NULL, NULL, 1, 'vespertino', '14:00', 4, 'retrasada', 1797381862, 1, 1797381862);
INSERT INTO "unidad" ("unidad_id", "numero_economico", "placa", "numero_serie", "ruta_id", "turno", "hora_salida", "chofer_asignado_id", "estado", "estado_actualizado_en", "es_simulada", "creado_en") VALUES (3, 'U-03', NULL, NULL, 1, NULL, NULL, NULL, 'fuera_de_servicio', 1797381862, 1, 1797381862);
INSERT INTO "unidad" ("unidad_id", "numero_economico", "placa", "numero_serie", "ruta_id", "turno", "hora_salida", "chofer_asignado_id", "estado", "estado_actualizado_en", "es_simulada", "creado_en") VALUES (4, 'U-04', NULL, NULL, 2, NULL, NULL, NULL, 'recorrido_finalizado', 1797381862, 1, 1797381862);
INSERT INTO "unidad" ("unidad_id", "numero_economico", "placa", "numero_serie", "ruta_id", "turno", "hora_salida", "chofer_asignado_id", "estado", "estado_actualizado_en", "es_simulada", "creado_en") VALUES (5, 'U-05', NULL, NULL, NULL, NULL, NULL, NULL, 'fuera_de_servicio', 1797381862, 1, 1797381862);
INSERT INTO "unidad" ("unidad_id", "numero_economico", "placa", "numero_serie", "ruta_id", "turno", "hora_salida", "chofer_asignado_id", "estado", "estado_actualizado_en", "es_simulada", "creado_en") VALUES (6, 'U-06', NULL, NULL, 3, NULL, NULL, NULL, 'en_ruta', 1797381862, 1, 1797381862);

INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (1, 1, 19.427, -99.1677, 1797380962, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (2, 1, 19.424067, -99.168007, 1797380992, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (3, 1, 19.421133, -99.168313, 1797381022, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (4, 1, 19.4182, -99.16862, 1797381052, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (5, 1, 19.415267, -99.168927, 1797381082, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (6, 1, 19.412333, -99.169233, 1797381112, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (7, 1, 19.4094, -99.16954, 1797381142, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (8, 1, 19.406467, -99.169847, 1797381172, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (9, 1, 19.403667, -99.1704, 1797381202, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (10, 1, 19.401, -99.1712, 1797381232, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (11, 1, 19.398333, -99.172, 1797381262, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (12, 1, 19.395667, -99.1728, 1797381292, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (13, 1, 19.393, -99.1736, 1797381322, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (14, 1, 19.390333, -99.1744, 1797381352, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (15, 1, 19.387667, -99.1752, 1797381382, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (16, 1, 19.385, -99.176, 1797381412, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (17, 1, 19.381667, -99.1764, 1797381442, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (18, 1, 19.378333, -99.1768, 1797381472, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (19, 1, 19.375, -99.1772, 1797381502, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (20, 1, 19.371667, -99.1776, 1797381532, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (21, 1, 19.368333, -99.178, 1797381562, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (22, 1, 19.365, -99.1784, 1797381592, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (23, 1, 19.361667, -99.1788, 1797381622, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (24, 1, 19.358133, -99.179267, 1797381652, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (25, 1, 19.3544, -99.1798, 1797381682, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (26, 1, 19.350667, -99.180333, 1797381712, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (27, 1, 19.346933, -99.180867, 1797381742, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (28, 1, 19.3432, -99.1814, 1797381772, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (29, 1, 19.339467, -99.181933, 1797381802, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (30, 1, 19.335733, -99.182467, 1797381832, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (31, 1, 19.332, -99.183, 1797381862, 1797381862, 28, 1, 3);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (32, 2, 19.427, -99.1677, 1797374122, 1797381862, 12, 1, 4);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (33, 2, 19.424067, -99.168007, 1797374182, 1797381862, 12, 1, 4);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (34, 2, 19.421133, -99.168313, 1797374242, 1797381862, 12, 1, 4);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (35, 2, 19.4182, -99.16862, 1797374302, 1797381862, 12, 1, 4);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (36, 2, 19.415267, -99.168927, 1797374362, 1797381862, 12, 1, 4);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (37, 2, 19.412333, -99.169233, 1797374422, 1797381862, 12, 1, 4);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (38, 2, 19.4094, -99.16954, 1797374482, 1797381862, 12, 1, 4);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (39, 2, 19.406467, -99.169847, 1797374542, 1797381862, 12, 1, 4);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (40, 2, 19.403667, -99.1704, 1797374602, 1797381862, 12, 1, 4);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (41, 2, 19.401, -99.1712, 1797374662, 1797381862, 12, 1, 4);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (42, 4, 19.4, -99.15, 1797379582, 1797381862, 22, 1, NULL);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (43, 4, 19.4005, -99.14625, 1797379642, 1797381862, 22, 1, NULL);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (44, 4, 19.401, -99.1425, 1797379702, 1797381862, 22, 1, NULL);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (45, 4, 19.4015, -99.13875, 1797379762, 1797381862, 22, 1, NULL);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (46, 4, 19.402, -99.135, 1797379822, 1797381862, 22, 1, NULL);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (47, 4, 19.4015, -99.13125, 1797379882, 1797381862, 22, 1, NULL);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (48, 4, 19.401, -99.1275, 1797379942, 1797381862, 22, 1, NULL);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (49, 4, 19.4005, -99.12375, 1797380002, 1797381862, 22, 1, NULL);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (50, 4, 19.4, -99.12, 1797380062, 1797381862, 22, 1, NULL);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (51, 6, 19.44, -99.14, 1797381442, 1797381862, 20, 1, NULL);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (52, 6, 19.4425, -99.135, 1797381502, 1797381862, 20, 1, NULL);
INSERT INTO "posicion" ("posicion_id", "unidad_id", "latitud", "longitud", "capturada_en", "recibida_en", "velocidad_kmh", "es_simulada", "enviada_por_usuario_id") VALUES (53, 6, 19.445, -99.13, 1797381562, 1797381862, 20, 1, NULL);

INSERT INTO "aviso" ("aviso_id", "tipo", "titulo", "mensaje", "ruta_id", "unidad_id", "esta_publicado", "vigente_desde", "vigente_hasta", "creado_por", "creado_en", "actualizado_en") VALUES (1, 'incidencia', 'Datos de demostracion', 'Las rutas y unidades mostradas son simuladas para fines academicos.', NULL, NULL, 1, 1797295462, NULL, 1, 1797381862, 1797381862);
INSERT INTO "aviso" ("aviso_id", "tipo", "titulo", "mensaje", "ruta_id", "unidad_id", "esta_publicado", "vigente_desde", "vigente_hasta", "creado_por", "creado_en", "actualizado_en") VALUES (2, 'retraso', 'U-02 con retraso', 'La unidad U-02 reporta retraso por trafico en la zona de Hospital General.', 1, 2, 1, 1797380062, 1797385462, 2, 1797381862, 1797381862);
INSERT INTO "aviso" ("aviso_id", "tipo", "titulo", "mensaje", "ruta_id", "unidad_id", "esta_publicado", "vigente_desde", "vigente_hasta", "creado_por", "creado_en", "actualizado_en") VALUES (3, 'horario', 'Horario de R1', 'Servicio de lunes a viernes de 6:00 a 22:00.', 1, NULL, 1, 1797295462, 1797986662, 2, 1797381862, 1797381862);
INSERT INTO "aviso" ("aviso_id", "tipo", "titulo", "mensaje", "ruta_id", "unidad_id", "esta_publicado", "vigente_desde", "vigente_hasta", "creado_por", "creado_en", "actualizado_en") VALUES (4, 'suspension', 'Suspension parcial R2', 'Borrador pendiente de revision.', 2, NULL, 0, 1797381862, NULL, 2, 1797381862, 1797381862);
INSERT INTO "aviso" ("aviso_id", "tipo", "titulo", "mensaje", "ruta_id", "unidad_id", "esta_publicado", "vigente_desde", "vigente_hasta", "creado_por", "creado_en", "actualizado_en") VALUES (5, 'incidencia', 'Cierre vial resuelto', 'Cierre en Mercado Municipal, ya liberado.', 1, NULL, 1, 1797374662, 1797378262, 2, 1797381862, 1797381862);
INSERT INTO "aviso" ("aviso_id", "tipo", "titulo", "mensaje", "ruta_id", "unidad_id", "esta_publicado", "vigente_desde", "vigente_hasta", "creado_por", "creado_en", "actualizado_en") VALUES (6, 'horario', 'Cambio de horario R2', 'A partir de manana el servicio inicia a las 5:30.', 2, NULL, 1, 1797468262, NULL, 1, 1797381862, 1797381862);

INSERT INTO "bitacora" ("bitacora_id", "usuario_id", "tabla_afectada", "registro_id", "accion", "valor_anterior", "valor_nuevo", "realizado_en") VALUES (1, 1, 'ruta', 1, 'crear', NULL, '{"clave":"R1","nombre":"Centro - Universidad"}', 1797209062);
INSERT INTO "bitacora" ("bitacora_id", "usuario_id", "tabla_afectada", "registro_id", "accion", "valor_anterior", "valor_nuevo", "realizado_en") VALUES (2, 1, 'unidad', 1, 'crear', NULL, '{"numero_economico":"U-01","ruta_id":1}', 1797209862);
INSERT INTO "bitacora" ("bitacora_id", "usuario_id", "tabla_afectada", "registro_id", "accion", "valor_anterior", "valor_nuevo", "realizado_en") VALUES (3, 1, 'unidad', 1, 'modificar', '{"chofer_asignado_id":null}', '{"chofer_asignado_id":3}', 1797210862);
INSERT INTO "bitacora" ("bitacora_id", "usuario_id", "tabla_afectada", "registro_id", "accion", "valor_anterior", "valor_nuevo", "realizado_en") VALUES (4, 3, 'unidad', 1, 'cambiar_estado', '{"estado":"fuera_de_servicio"}', '{"estado":"en_ruta"}', 1797380932);
INSERT INTO "bitacora" ("bitacora_id", "usuario_id", "tabla_afectada", "registro_id", "accion", "valor_anterior", "valor_nuevo", "realizado_en") VALUES (5, 4, 'unidad', 2, 'cambiar_estado', '{"estado":"en_ruta"}', '{"estado":"retrasada"}', 1797379962);
INSERT INTO "bitacora" ("bitacora_id", "usuario_id", "tabla_afectada", "registro_id", "accion", "valor_anterior", "valor_nuevo", "realizado_en") VALUES (6, 2, 'aviso', 2, 'publicar', '{"esta_publicado":0}', '{"esta_publicado":1}', 1797380062);

CREATE INDEX indice_aviso_por_vigencia ON aviso (esta_publicado, vigente_desde, vigente_hasta);

CREATE INDEX indice_bitacora_por_registro ON bitacora (tabla_afectada, registro_id);

CREATE INDEX indice_posicion_por_unidad_y_fecha ON posicion (unidad_id, capturada_en DESC);

CREATE INDEX indice_restablecimiento_usuario
    ON restablecimiento_contrasena (usuario_id, creado_en DESC);

CREATE UNIQUE INDEX indice_unidad_numero_serie
    ON unidad (numero_serie COLLATE NOCASE) WHERE numero_serie IS NOT NULL AND trim(numero_serie) <> '';

CREATE UNIQUE INDEX indice_unidad_placa
    ON unidad (placa COLLATE NOCASE) WHERE placa IS NOT NULL AND trim(placa) <> '';

CREATE INDEX indice_unidad_por_ruta ON unidad (ruta_id);

CREATE UNIQUE INDEX indice_unidad_ruta_hora_salida
    ON unidad (ruta_id, hora_salida)
    WHERE ruta_id IS NOT NULL AND hora_salida IS NOT NULL AND chofer_asignado_id IS NOT NULL;

CREATE UNIQUE INDEX indice_usuario_nombre_usuario
    ON usuario (nombre_usuario COLLATE NOCASE)
    WHERE nombre_usuario IS NOT NULL;

CREATE TRIGGER actualizar_fecha_aviso
AFTER UPDATE ON aviso
WHEN NEW.actualizado_en = OLD.actualizado_en
BEGIN
    UPDATE aviso SET actualizado_en = unixepoch() WHERE aviso_id = NEW.aviso_id;
END;

CREATE TRIGGER actualizar_fecha_ruta
AFTER UPDATE ON ruta
WHEN NEW.actualizado_en = OLD.actualizado_en
BEGIN
    UPDATE ruta SET actualizado_en = unixepoch() WHERE ruta_id = NEW.ruta_id;
END;

CREATE TRIGGER actualizar_fecha_usuario
AFTER UPDATE ON usuario
WHEN NEW.actualizado_en = OLD.actualizado_en
BEGIN
    UPDATE usuario SET actualizado_en = unixepoch() WHERE usuario_id = NEW.usuario_id;
END;

CREATE TRIGGER impedir_cambio_de_rol_de_chofer_con_unidad
BEFORE UPDATE OF rol ON usuario
WHEN OLD.rol = 'chofer'
 AND NEW.rol <> 'chofer'
 AND EXISTS (SELECT 1 FROM unidad WHERE unidad.chofer_asignado_id = OLD.usuario_id)
BEGIN
    SELECT RAISE(ABORT, 'CHOFER_TIENE_UNIDAD_ASIGNADA');
END;

CREATE TRIGGER liberar_unidad_de_chofer_desactivado
AFTER UPDATE OF esta_activo ON usuario
WHEN NEW.esta_activo = 0
BEGIN
    UPDATE unidad
    SET chofer_asignado_id = NULL
    WHERE chofer_asignado_id = NEW.usuario_id;
END;

CREATE TRIGGER prevenir_nombre_ruta_duplicado_insert
BEFORE INSERT ON ruta
WHEN EXISTS (SELECT 1 FROM ruta WHERE lower(trim(nombre)) = lower(trim(NEW.nombre)))
BEGIN
    SELECT RAISE(ABORT, 'RUTA_NOMBRE_DUPLICADO');
END;

CREATE TRIGGER prevenir_nombre_ruta_duplicado_update
BEFORE UPDATE OF nombre ON ruta
WHEN EXISTS (
    SELECT 1 FROM ruta
    WHERE lower(trim(nombre)) = lower(trim(NEW.nombre)) AND ruta_id <> OLD.ruta_id
)
BEGIN
    SELECT RAISE(ABORT, 'RUTA_NOMBRE_DUPLICADO');
END;

CREATE TRIGGER rechazar_posicion_de_chofer_no_asignado
BEFORE INSERT ON posicion
WHEN NEW.enviada_por_usuario_id IS NOT NULL
 AND NOT EXISTS (
    SELECT 1
    FROM unidad
    WHERE unidad.unidad_id = NEW.unidad_id
      AND unidad.chofer_asignado_id = NEW.enviada_por_usuario_id
)
BEGIN
    SELECT RAISE(ABORT, 'CHOFER_NO_ASIGNADO_A_LA_UNIDAD');
END;

CREATE TRIGGER rechazar_posicion_fuera_de_orden
BEFORE INSERT ON posicion
WHEN NEW.capturada_en <= (
    SELECT MAX(capturada_en)
    FROM posicion
    WHERE posicion.unidad_id = NEW.unidad_id
)
BEGIN
    SELECT RAISE(ABORT, 'POSICION_FUERA_DE_ORDEN');
END;

CREATE TRIGGER registrar_hora_cambio_estado
AFTER UPDATE OF estado ON unidad
WHEN NEW.estado <> OLD.estado
BEGIN
    UPDATE unidad
    SET estado_actualizado_en = unixepoch()
    WHERE unidad_id = NEW.unidad_id;
END;

CREATE TRIGGER validar_chofer_al_asignar_unidad
BEFORE UPDATE OF chofer_asignado_id ON unidad
WHEN NEW.chofer_asignado_id IS NOT NULL
 AND NOT EXISTS (
    SELECT 1
    FROM usuario
    WHERE usuario.usuario_id = NEW.chofer_asignado_id
      AND usuario.rol = 'chofer'
      AND usuario.esta_activo = 1
)
BEGIN
    SELECT RAISE(ABORT, 'EL_USUARIO_NO_ES_CHOFER_ACTIVO');
END;

CREATE TRIGGER validar_chofer_al_crear_unidad
BEFORE INSERT ON unidad
WHEN NEW.chofer_asignado_id IS NOT NULL
 AND NOT EXISTS (
    SELECT 1
    FROM usuario
    WHERE usuario.usuario_id = NEW.chofer_asignado_id
      AND usuario.rol = 'chofer'
      AND usuario.esta_activo = 1
)
BEGIN
    SELECT RAISE(ABORT, 'EL_USUARIO_NO_ES_CHOFER_ACTIVO');
END;

CREATE VIEW vista_aviso_vigente AS
SELECT
    aviso.aviso_id,
    aviso.tipo,
    aviso.titulo,
    aviso.mensaje,
    aviso.ruta_id,
    aviso.unidad_id,
    aviso.vigente_desde,
    aviso.vigente_hasta
FROM aviso
WHERE aviso.esta_publicado = 1
  AND aviso.vigente_desde <= unixepoch()
  AND (aviso.vigente_hasta IS NULL OR aviso.vigente_hasta > unixepoch());

CREATE VIEW vista_posicion_publica AS
WITH configuracion AS (
    SELECT
        (SELECT CAST(valor AS INTEGER) FROM parametro
          WHERE clave = 'retraso_publicacion_segundos') AS retraso_segundos,
        (SELECT CAST(valor AS INTEGER) FROM parametro
          WHERE clave = 'decimales_precision')          AS decimales,
        (SELECT CAST(valor AS INTEGER) FROM parametro
          WHERE clave = 'antiguedad_maxima_segundos')   AS antiguedad_maxima
),
posiciones_con_retraso AS (
    SELECT
        posicion.unidad_id,
        posicion.latitud,
        posicion.longitud,
        posicion.capturada_en,
        ROW_NUMBER() OVER (
            PARTITION BY posicion.unidad_id
            ORDER BY posicion.capturada_en DESC
        ) AS numero_de_fila
    FROM posicion
    CROSS JOIN configuracion
    WHERE posicion.capturada_en <= unixepoch() - configuracion.retraso_segundos
)
SELECT
    posiciones_con_retraso.unidad_id,
    ROUND(posiciones_con_retraso.latitud,  configuracion.decimales) AS latitud,
    ROUND(posiciones_con_retraso.longitud, configuracion.decimales) AS longitud,
    posiciones_con_retraso.capturada_en,
    unixepoch() - posiciones_con_retraso.capturada_en              AS antiguedad_segundos,
    CASE
        WHEN unixepoch() - posiciones_con_retraso.capturada_en > configuracion.antiguedad_maxima
        THEN 1
        ELSE 0
    END                                                            AS esta_desactualizada
FROM posiciones_con_retraso
CROSS JOIN configuracion
WHERE posiciones_con_retraso.numero_de_fila = 1;

CREATE VIEW vista_unidad_publica AS
SELECT
    unidad.unidad_id,
    unidad.numero_economico,
    unidad.estado,
    unidad.estado_actualizado_en,
    unidad.es_simulada,
    ruta.ruta_id,
    ruta.clave                                   AS ruta_clave,
    ruta.nombre                                  AS ruta_nombre,
    vista_posicion_publica.latitud,
    vista_posicion_publica.longitud,
    vista_posicion_publica.capturada_en          AS posicion_capturada_en,
    vista_posicion_publica.antiguedad_segundos   AS posicion_antiguedad_segundos,
    vista_posicion_publica.esta_desactualizada   AS posicion_esta_desactualizada
FROM unidad
JOIN ruta
    ON ruta.ruta_id = unidad.ruta_id
LEFT JOIN vista_posicion_publica
    ON vista_posicion_publica.unidad_id = unidad.unidad_id
WHERE ruta.esta_activa = 1;

COMMIT;
PRAGMA foreign_keys = ON;

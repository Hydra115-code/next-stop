-- Nextstop - esquema SQLite (DDL completo)
-- Requiere SQLite >= 3.38 (STRICT, unixepoch()).
-- Nota: en SQLite la base se crea al abrir el archivo nextstop.db
-- (no usa sentencia CREATE DATABASE).
--
-- Convenciones
--   fechas        INTEGER, segundos Unix UTC. La conversion a hora local es del front.
--   booleanos     INTEGER 0/1.
--   coordenadas   REAL, grados decimales (WGS84).
--   distancias    REAL, metros.
--   enumerados    TEXT snake_case, cerrados con CHECK.
--
-- Por conexion: PRAGMA foreign_keys = ON; PRAGMA journal_mode = WAL;
-- Sin foreign_keys las FK no se validan.
--
-- Contenido
--   1. parametro
--   2. usuario y restablecimiento_contrasena
--   3. ruta, ruta_trazo, parada
--   4. unidad
--   5. posicion (privada)
--   6. aviso
--   7. bitacora
--   8. triggers
--   9. vistas publicas

PRAGMA foreign_keys = ON;


-- -----------------------------------------------------------------------------
-- 1. parametro
-- Valores de la regla de publicacion y calculo de ETA.
-- Se ajustan con UPDATE; las vistas los leen en cada consulta.
-- -----------------------------------------------------------------------------

CREATE TABLE parametro (
    clave        TEXT PRIMARY KEY,
    valor        TEXT NOT NULL,        -- se guarda como texto, castear al leer
    descripcion  TEXT NOT NULL
) STRICT;

INSERT INTO parametro (clave, valor, descripcion) VALUES
    ('retraso_publicacion_segundos', '120',
     'Antiguedad minima de una posicion para publicarse (CA04).'),
    ('decimales_precision', '3',
     'Decimales de la coordenada publicada. 3 = ~110 m.'),
    ('antiguedad_maxima_segundos', '600',
     'A partir de esta antiguedad la posicion publicada se marca desactualizada (CA08).'),
    ('velocidad_promedio_kmh', '20',
     'Velocidad usada para convertir distancia restante en minutos de ETA (CA07).');


-- -----------------------------------------------------------------------------
-- 2. usuario y restablecimiento_contrasena
-- Pasajeros consultan el servicio; el personal usa roles operativos.
--
-- Permisos por rol (los aplica la API, la BD solo restringe lo del chofer):
--   administrador   todo, incluidos usuarios, rutas, unidades y parametros
--   operador        estado de cualquier unidad; alta y publicacion de avisos
--   chofer          posiciones y estado de SU unidad (unidad.chofer_asignado_id)
--   pasajero        consulta la app sin permisos operativos
-- -----------------------------------------------------------------------------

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

CREATE INDEX indice_restablecimiento_usuario
    ON restablecimiento_contrasena (usuario_id, creado_en DESC);

CREATE UNIQUE INDEX indice_usuario_nombre_usuario
    ON usuario (nombre_usuario COLLATE NOCASE)
    WHERE nombre_usuario IS NOT NULL;


-- -----------------------------------------------------------------------------
-- 3. ruta, ruta_trazo, parada
-- -----------------------------------------------------------------------------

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


-- Polilinea del recorrido para el mapa, ordenada por secuencia.
CREATE TABLE ruta_trazo (
    ruta_id    INTEGER NOT NULL REFERENCES ruta (ruta_id) ON DELETE CASCADE,
    secuencia  INTEGER NOT NULL CHECK (secuencia >= 1),
    latitud    REAL    NOT NULL CHECK (latitud  BETWEEN  -90 AND  90),
    longitud   REAL    NOT NULL CHECK (longitud BETWEEN -180 AND 180),
    PRIMARY KEY (ruta_id, secuencia)
) STRICT;


-- Puntos de referencia del recorrido; base del calculo de ETA (CA07).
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


-- -----------------------------------------------------------------------------
-- 4. unidad
-- -----------------------------------------------------------------------------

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

CREATE INDEX indice_unidad_por_ruta ON unidad (ruta_id);

CREATE UNIQUE INDEX indice_unidad_placa
    ON unidad (placa COLLATE NOCASE) WHERE placa IS NOT NULL AND trim(placa) <> '';

CREATE UNIQUE INDEX indice_unidad_numero_serie
    ON unidad (numero_serie COLLATE NOCASE) WHERE numero_serie IS NOT NULL AND trim(numero_serie) <> '';

CREATE UNIQUE INDEX indice_unidad_ruta_hora_salida
    ON unidad (ruta_id, hora_salida)
    WHERE ruta_id IS NOT NULL AND hora_salida IS NOT NULL AND chofer_asignado_id IS NOT NULL;


-- -----------------------------------------------------------------------------
-- 5. posicion  (PRIVADA)
-- Coordenada original. Ningun endpoint publico la consulta: la salida al
-- ciudadano pasa por vista_posicion_publica. QA verifica esto en CA04.
-- -----------------------------------------------------------------------------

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

CREATE INDEX indice_posicion_por_unidad_y_fecha ON posicion (unidad_id, capturada_en DESC);


-- -----------------------------------------------------------------------------
-- 6. aviso
-- Alcance segun las FK:
--   ruta_id y unidad_id NULL   general
--   ruta_id                    una ruta
--   unidad_id                  una unidad
-- -----------------------------------------------------------------------------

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

CREATE INDEX indice_aviso_por_vigencia ON aviso (esta_publicado, vigente_desde, vigente_hasta);


-- -----------------------------------------------------------------------------
-- 7. bitacora
-- Una fila por cada escritura hecha con sesion (panel o app del chofer).
-- La API la inserta en la misma transaccion del cambio. Evidencia para CA09.
-- -----------------------------------------------------------------------------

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

CREATE INDEX indice_bitacora_por_registro ON bitacora (tabla_afectada, registro_id);


-- -----------------------------------------------------------------------------
-- 8. triggers
-- Los RAISE devuelven un codigo fijo en el mensaje de error; la API lo mapea
-- a su respuesta HTTP y QA lo usa como resultado esperado.
-- -----------------------------------------------------------------------------

-- CA03: las posiciones de una unidad llegan en orden temporal.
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


-- Un chofer solo reporta la unidad que tiene asignada.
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


-- chofer_asignado_id solo acepta usuarios con rol chofer y cuenta activa.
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


-- Para cambiar el rol de un chofer primero se le retira la unidad.
CREATE TRIGGER impedir_cambio_de_rol_de_chofer_con_unidad
BEFORE UPDATE OF rol ON usuario
WHEN OLD.rol = 'chofer'
 AND NEW.rol <> 'chofer'
 AND EXISTS (SELECT 1 FROM unidad WHERE unidad.chofer_asignado_id = OLD.usuario_id)
BEGIN
    SELECT RAISE(ABORT, 'CHOFER_TIENE_UNIDAD_ASIGNADA');
END;


-- Desactivar a un chofer libera su unidad.
CREATE TRIGGER liberar_unidad_de_chofer_desactivado
AFTER UPDATE OF esta_activo ON usuario
WHEN NEW.esta_activo = 0
BEGIN
    UPDATE unidad
    SET chofer_asignado_id = NULL
    WHERE chofer_asignado_id = NEW.usuario_id;
END;


-- Evitar nombres de ruta repetidos ignorando mayusculas y espacios laterales.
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


CREATE TRIGGER registrar_hora_cambio_estado
AFTER UPDATE OF estado ON unidad
WHEN NEW.estado <> OLD.estado
BEGIN
    UPDATE unidad
    SET estado_actualizado_en = unixepoch()
    WHERE unidad_id = NEW.unidad_id;
END;


-- actualizado_en automatico. Si el UPDATE ya lo trae, se respeta.
CREATE TRIGGER actualizar_fecha_usuario
AFTER UPDATE ON usuario
WHEN NEW.actualizado_en = OLD.actualizado_en
BEGIN
    UPDATE usuario SET actualizado_en = unixepoch() WHERE usuario_id = NEW.usuario_id;
END;

CREATE TRIGGER actualizar_fecha_ruta
AFTER UPDATE ON ruta
WHEN NEW.actualizado_en = OLD.actualizado_en
BEGIN
    UPDATE ruta SET actualizado_en = unixepoch() WHERE ruta_id = NEW.ruta_id;
END;

CREATE TRIGGER actualizar_fecha_aviso
AFTER UPDATE ON aviso
WHEN NEW.actualizado_en = OLD.actualizado_en
BEGIN
    UPDATE aviso SET actualizado_en = unixepoch() WHERE aviso_id = NEW.aviso_id;
END;


-- -----------------------------------------------------------------------------
-- 9. vistas publicas
-- Unica superficie de lectura para la app del ciudadano.
-- -----------------------------------------------------------------------------

-- Ultima posicion publicable por unidad: retraso minimo y precision reducida
-- segun parametro. La coordenada original nunca sale de aqui.
--   antiguedad_segundos   para el texto "ubicacion de hace X min" (CA08)
--   esta_desactualizada   1 si supera antiguedad_maxima_segundos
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


-- Pantalla de seguimiento: unidad + ruta + estado + ultima posicion publica.
-- Latitud/longitud NULL significa que no hay posicion publicable todavia;
-- el front muestra "ubicacion no disponible" y la ETA no se calcula (CA07).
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


-- Avisos publicados y dentro de su vigencia (CA06).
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

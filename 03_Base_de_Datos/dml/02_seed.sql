-- Nextstop - datos de prueba (DML)
-- Se carga sobre una BD recien creada desde ddl/01_schema.sql:
--   node respaldo/restaurar_bd.mjs
--
-- Todo es simulado (es_simulada = 1). Rutas, paradas y unidades son ficticias.
--
-- Las fechas se calculan con unixepoch() al momento de cargar, asi que los
-- casos "reciente", "desactualizada", "vigente" y "vencido" son relativos a esa
-- hora. U-01 queda desactualizada ~10 min despues de cargar; para pruebas o
-- demo se recarga el seed o se deja corriendo el simulador.
--
-- Cuentas: todas comparten la contrasena de prueba nextstop2026
-- (hash bcrypt, costo 10).
--
-- Casos cubiertos
--   CA01  R1 completa: 31 puntos de trazo, 8 paradas
--   CA02  U-01 asignada a R1 con chofer
--   CA03  U-01 con 31 posiciones en orden, una cada 30 s
--   CA04  U-01: posiciones de los ultimos 120 s existen pero no se publican
--   CA05  los cuatro estados repartidos en U-01..U-04
--   CA06  avisos publicados, borrador, vencido y programado
--   CA07  U-03 sin posiciones -> ETA no disponible
--   CA08  U-02 y U-04 con ultima posicion vieja -> desactualizada
--   CA09  operador inactivo; chofer sin unidad; choferes con unidad propia
--   Ocultos en vistas publicas: U-05 sin ruta, U-06 en R3 inactiva

BEGIN;


-- -----------------------------------------------------------------------------
-- usuario
-- -----------------------------------------------------------------------------

-- Contrasena de prueba para todos: nextstop2026
-- Hash bcrypt costo 10: $2b$10$Jrrw6Fle8CEFcDnOvTkmFugrqYCbjwvxJzRt5LcSTPmBYb5vWh7LW
INSERT INTO usuario (usuario_id, nombre_completo, nombre_usuario, correo, hash_contrasena, rol, esta_activo) VALUES
    (1, 'Administrador Prueba',    'admin',             'admin@nextstop.test',             '$2b$10$Jrrw6Fle8CEFcDnOvTkmFugrqYCbjwvxJzRt5LcSTPmBYb5vWh7LW', 'administrador', 1),
    (2, 'Operador Prueba',         'operador',          'operador@nextstop.test',          '$2b$10$Jrrw6Fle8CEFcDnOvTkmFugrqYCbjwvxJzRt5LcSTPmBYb5vWh7LW', 'operador',      1),
    (3, 'Chofer Uno',              'chofer1',           'chofer1@nextstop.test',           '$2b$10$Jrrw6Fle8CEFcDnOvTkmFugrqYCbjwvxJzRt5LcSTPmBYb5vWh7LW', 'chofer',        1),
    (4, 'Chofer Dos',              'chofer2',           'chofer2@nextstop.test',           '$2b$10$Jrrw6Fle8CEFcDnOvTkmFugrqYCbjwvxJzRt5LcSTPmBYb5vWh7LW', 'chofer',        1),
    (5, 'Chofer Sin Unidad',       'chofer3',           'chofer3@nextstop.test',           '$2b$10$Jrrw6Fle8CEFcDnOvTkmFugrqYCbjwvxJzRt5LcSTPmBYb5vWh7LW', 'chofer',        1),
    (6, 'Operador Inactivo',       'operador.inactivo', 'operador.inactivo@nextstop.test', '$2b$10$Jrrw6Fle8CEFcDnOvTkmFugrqYCbjwvxJzRt5LcSTPmBYb5vWh7LW', 'operador',      0),
    (7, 'Pasajero Prueba',         'pasajero',          'pasajero@nextstop.test',          '$2b$10$Jrrw6Fle8CEFcDnOvTkmFugrqYCbjwvxJzRt5LcSTPmBYb5vWh7LW', 'pasajero',      1);


-- -----------------------------------------------------------------------------
-- ruta
-- R1 principal de la demo, R2 secundaria, R3 inactiva (no debe verse en la app)
-- -----------------------------------------------------------------------------

INSERT INTO ruta (ruta_id, clave, nombre, descripcion, es_simulada, esta_activa) VALUES
    (1, 'R1', 'Centro - Universidad',  'Ruta de demostracion, recorrido norte a sur.', 1, 1),
    (2, 'R2', 'Poniente - Oriente',    'Ruta corta de demostracion.',                  1, 1),
    (3, 'R3', 'Base Norte',            'Ruta dada de baja.',                           1, 0);


INSERT INTO ruta_trazo (ruta_id, secuencia, latitud, longitud) VALUES
    (1,  1, 19.427000, -99.167700),
    (1,  2, 19.424067, -99.168007),
    (1,  3, 19.421133, -99.168313),
    (1,  4, 19.418200, -99.168620),
    (1,  5, 19.415267, -99.168927),
    (1,  6, 19.412333, -99.169233),
    (1,  7, 19.409400, -99.169540),
    (1,  8, 19.406467, -99.169847),
    (1,  9, 19.403667, -99.170400),
    (1, 10, 19.401000, -99.171200),
    (1, 11, 19.398333, -99.172000),
    (1, 12, 19.395667, -99.172800),
    (1, 13, 19.393000, -99.173600),
    (1, 14, 19.390333, -99.174400),
    (1, 15, 19.387667, -99.175200),
    (1, 16, 19.385000, -99.176000),
    (1, 17, 19.381667, -99.176400),
    (1, 18, 19.378333, -99.176800),
    (1, 19, 19.375000, -99.177200),
    (1, 20, 19.371667, -99.177600),
    (1, 21, 19.368333, -99.178000),
    (1, 22, 19.365000, -99.178400),
    (1, 23, 19.361667, -99.178800),
    (1, 24, 19.358133, -99.179267),
    (1, 25, 19.354400, -99.179800),
    (1, 26, 19.350667, -99.180333),
    (1, 27, 19.346933, -99.180867),
    (1, 28, 19.343200, -99.181400),
    (1, 29, 19.339467, -99.181933),
    (1, 30, 19.335733, -99.182467),
    (1, 31, 19.332000, -99.183000),

    (2,  1, 19.400000, -99.150000),
    (2,  2, 19.400500, -99.146250),
    (2,  3, 19.401000, -99.142500),
    (2,  4, 19.401500, -99.138750),
    (2,  5, 19.402000, -99.135000),
    (2,  6, 19.401500, -99.131250),
    (2,  7, 19.401000, -99.127500),
    (2,  8, 19.400500, -99.123750),
    (2,  9, 19.400000, -99.120000),

    (3,  1, 19.440000, -99.140000),
    (3,  2, 19.442500, -99.135000),
    (3,  3, 19.445000, -99.130000);


-- Coordenadas tomadas del trazo; distancias acumuladas sobre el trazo (haversine).
INSERT INTO parada (ruta_id, orden, nombre, latitud, longitud, distancia_desde_inicio_metros) VALUES
    (1, 1, 'Terminal Centro',      19.427000, -99.167700,     0),
    (1, 2, 'Plaza Principal',      19.415267, -99.168927,  1311),
    (1, 3, 'Hospital General',     19.403667, -99.170400,  2611),
    (1, 4, 'Mercado Municipal',    19.393000, -99.173600,  3844),
    (1, 5, 'Parque Central',       19.381667, -99.176400,  5141),
    (1, 6, 'Biblioteca Publica',   19.368333, -99.178000,  6633),
    (1, 7, 'Facultades',           19.350667, -99.180333,  8613),
    (1, 8, 'Terminal Universidad', 19.332000, -99.183000, 10707),

    (2, 1, 'Estacion Poniente',    19.400000, -99.150000,     0),
    (2, 2, 'Deportivo',            19.401500, -99.138750,  1192),
    (2, 3, 'Clinica Familiar',     19.401000, -99.127500,  2383),
    (2, 4, 'Estacion Oriente',     19.400000, -99.120000,  3178),

    (3, 1, 'Base Norte',           19.440000, -99.140000,     0),
    (3, 2, 'Base Norte Final',     19.445000, -99.130000,  1187);


-- -----------------------------------------------------------------------------
-- unidad
-- -----------------------------------------------------------------------------

INSERT INTO unidad (unidad_id, numero_economico, ruta_id, turno, hora_salida, chofer_asignado_id, estado, es_simulada) VALUES
    (1, 'U-01', 1,    'matutino',   '06:00', 3,    'en_ruta',              1),   -- caso principal de la demo
    (2, 'U-02', 1,    'vespertino', '14:00', 4,    'retrasada',            1),   -- posicion vieja
    (3, 'U-03', 1,    NULL,         NULL,    NULL, 'fuera_de_servicio',    1),   -- sin posiciones
    (4, 'U-04', 2,    NULL,         NULL,    NULL, 'recorrido_finalizado', 1),   -- termino hace 30 min
    (5, 'U-05', NULL, NULL,         NULL,    NULL, 'fuera_de_servicio',    1),   -- sin ruta: oculta
    (6, 'U-06', 3,    NULL,         NULL,    NULL, 'en_ruta',              1);   -- ruta inactiva: oculta


-- -----------------------------------------------------------------------------
-- posicion
-- Se generan sobre el trazo de cada ruta. El ORDER BY garantiza el orden
-- temporal que exige rechazar_posicion_fuera_de_orden.
-- -----------------------------------------------------------------------------

-- U-01: 31 posiciones, una cada 30 s; la ultima es "ahora".
-- Publicable: la de hace 120 s (secuencia 27). Las de secuencia 28-31 no deben salir.
INSERT INTO posicion (unidad_id, latitud, longitud, capturada_en, velocidad_kmh, es_simulada, enviada_por_usuario_id)
SELECT 1,
       ruta_trazo.latitud,
       ruta_trazo.longitud,
       unixepoch() - (31 - ruta_trazo.secuencia) * 30,
       28,
       1,
       3
FROM ruta_trazo
WHERE ruta_trazo.ruta_id = 1
ORDER BY ruta_trazo.secuencia;

-- U-02: avanzo hasta la secuencia 10 y dejo de reportar hace 2 h.
INSERT INTO posicion (unidad_id, latitud, longitud, capturada_en, velocidad_kmh, es_simulada, enviada_por_usuario_id)
SELECT 2,
       ruta_trazo.latitud,
       ruta_trazo.longitud,
       unixepoch() - 7200 - (10 - ruta_trazo.secuencia) * 60,
       12,
       1,
       4
FROM ruta_trazo
WHERE ruta_trazo.ruta_id = 1
  AND ruta_trazo.secuencia <= 10
ORDER BY ruta_trazo.secuencia;

-- U-04: recorrido completo de R2 desde el simulador, terminado hace 30 min.
INSERT INTO posicion (unidad_id, latitud, longitud, capturada_en, velocidad_kmh, es_simulada, enviada_por_usuario_id)
SELECT 4,
       ruta_trazo.latitud,
       ruta_trazo.longitud,
       unixepoch() - 1800 - (9 - ruta_trazo.secuencia) * 60,
       22,
       1,
       NULL
FROM ruta_trazo
WHERE ruta_trazo.ruta_id = 2
ORDER BY ruta_trazo.secuencia;

-- U-06: tiene posiciones validas, pero su ruta esta inactiva.
INSERT INTO posicion (unidad_id, latitud, longitud, capturada_en, velocidad_kmh, es_simulada, enviada_por_usuario_id)
SELECT 6,
       ruta_trazo.latitud,
       ruta_trazo.longitud,
       unixepoch() - 300 - (3 - ruta_trazo.secuencia) * 60,
       20,
       1,
       NULL
FROM ruta_trazo
WHERE ruta_trazo.ruta_id = 3
ORDER BY ruta_trazo.secuencia;


-- -----------------------------------------------------------------------------
-- aviso
-- Visibles en vista_aviso_vigente: 1, 2 y 3.
-- -----------------------------------------------------------------------------

INSERT INTO aviso (aviso_id, tipo, titulo, mensaje, ruta_id, unidad_id, esta_publicado, vigente_desde, vigente_hasta, creado_por) VALUES
    (1, 'incidencia', 'Datos de demostracion',
        'Las rutas y unidades mostradas son simuladas para fines academicos.',
        NULL, NULL, 1, unixepoch() - 86400, NULL, 1),

    (2, 'retraso', 'U-02 con retraso',
        'La unidad U-02 reporta retraso por trafico en la zona de Hospital General.',
        1, 2, 1, unixepoch() - 1800, unixepoch() + 3600, 2),

    (3, 'horario', 'Horario de R1',
        'Servicio de lunes a viernes de 6:00 a 22:00.',
        1, NULL, 1, unixepoch() - 86400, unixepoch() + 604800, 2),

    (4, 'suspension', 'Suspension parcial R2',
        'Borrador pendiente de revision.',
        2, NULL, 0, unixepoch(), NULL, 2),                                  -- borrador

    (5, 'incidencia', 'Cierre vial resuelto',
        'Cierre en Mercado Municipal, ya liberado.',
        1, NULL, 1, unixepoch() - 7200, unixepoch() - 3600, 2),             -- vencido

    (6, 'horario', 'Cambio de horario R2',
        'A partir de manana el servicio inicia a las 5:30.',
        2, NULL, 1, unixepoch() + 86400, NULL, 1);                          -- programado


-- -----------------------------------------------------------------------------
-- bitacora
-- Muestra del formato que debe generar la API.
-- -----------------------------------------------------------------------------

INSERT INTO bitacora (usuario_id, tabla_afectada, registro_id, accion, valor_anterior, valor_nuevo, realizado_en) VALUES
    (1, 'ruta',   1, 'crear',          NULL,
        json_object('clave', 'R1', 'nombre', 'Centro - Universidad'),       unixepoch() - 172800),
    (1, 'unidad', 1, 'crear',          NULL,
        json_object('numero_economico', 'U-01', 'ruta_id', 1),              unixepoch() - 172000),
    (1, 'unidad', 1, 'modificar',      json_object('chofer_asignado_id', NULL),
        json_object('chofer_asignado_id', 3),                               unixepoch() - 171000),
    (3, 'unidad', 1, 'cambiar_estado', json_object('estado', 'fuera_de_servicio'),
        json_object('estado', 'en_ruta'),                                   unixepoch() - 930),
    (4, 'unidad', 2, 'cambiar_estado', json_object('estado', 'en_ruta'),
        json_object('estado', 'retrasada'),                                 unixepoch() - 1900),
    (2, 'aviso',  2, 'publicar',       json_object('esta_publicado', 0),
        json_object('esta_publicado', 1),                                   unixepoch() - 1800);


COMMIT;

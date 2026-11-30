-- Nextstop - consultas por endpoint
--
-- Cada bloque empieza con "-- @consulta nombre". El backend puede copiarlas o
-- cargarlas desde este archivo separando por esa marca.
--
-- Parametros con nombre (:ruta_id, :usuario_id ...). En node:sqlite y
-- better-sqlite3 se pasan como objeto: { ruta_id: 1 }.
--
-- Rutas HTTP sugeridas; el backend define las definitivas.
-- :usuario_id siempre sale de la sesion, nunca del cuerpo de la peticion.
--
-- Bloques marcados [TRANSACCION] se ejecutan juntos, en el orden indicado,
-- dentro de BEGIN/COMMIT. Si cualquiera falla: ROLLBACK.
--
-- Secciones
--   1. Publico (sin sesion)
--   2. Sesion
--   3. Chofer
--   4. Operador y administrador
--   5. Administrador
--   6. Simulador


-- =============================================================================
-- 1. PUBLICO
-- Solo vistas publicas y tablas de catalogo. Nunca la tabla posicion.
-- =============================================================================

-- @consulta listar_rutas_activas
-- GET /rutas
-- es_simulada = 1 -> el front muestra la etiqueta de demostracion.
SELECT
    ruta.ruta_id,
    ruta.clave,
    ruta.nombre,
    ruta.descripcion,
    ruta.es_simulada,
    (SELECT COUNT(*) FROM vista_unidad_publica
      WHERE vista_unidad_publica.ruta_id = ruta.ruta_id
        AND vista_unidad_publica.estado IN ('en_ruta', 'retrasada')) AS unidades_en_servicio
FROM ruta
WHERE ruta.esta_activa = 1
ORDER BY ruta.clave;


-- @consulta obtener_ruta
-- GET /rutas/:ruta_id
-- Sin filas -> 404 (no existe o esta inactiva).
SELECT
    ruta.ruta_id,
    ruta.clave,
    ruta.nombre,
    ruta.descripcion,
    ruta.es_simulada
FROM ruta
WHERE ruta.ruta_id = :ruta_id
  AND ruta.esta_activa = 1;


-- @consulta obtener_trazo_de_ruta
-- GET /rutas/:ruta_id/trazo
-- Polilinea en orden; el front la dibuja tal cual (CA01).
SELECT
    ruta_trazo.secuencia,
    ruta_trazo.latitud,
    ruta_trazo.longitud
FROM ruta_trazo
JOIN ruta ON ruta.ruta_id = ruta_trazo.ruta_id
WHERE ruta_trazo.ruta_id = :ruta_id
  AND ruta.esta_activa = 1
ORDER BY ruta_trazo.secuencia;


-- @consulta listar_paradas_de_ruta
-- GET /rutas/:ruta_id/paradas
SELECT
    parada.parada_id,
    parada.orden,
    parada.nombre,
    parada.latitud,
    parada.longitud,
    parada.distancia_desde_inicio_metros
FROM parada
JOIN ruta ON ruta.ruta_id = parada.ruta_id
WHERE parada.ruta_id = :ruta_id
  AND ruta.esta_activa = 1
ORDER BY parada.orden;


-- @consulta listar_unidades_de_ruta
-- GET /rutas/:ruta_id/unidades
-- latitud NULL -> "ubicacion no disponible".
-- posicion_esta_desactualizada = 1 -> aviso de informacion desactualizada (CA08).
SELECT
    vista_unidad_publica.unidad_id,
    vista_unidad_publica.numero_economico,
    vista_unidad_publica.estado,
    vista_unidad_publica.estado_actualizado_en,
    vista_unidad_publica.es_simulada,
    vista_unidad_publica.latitud,
    vista_unidad_publica.longitud,
    vista_unidad_publica.posicion_capturada_en,
    vista_unidad_publica.posicion_antiguedad_segundos,
    vista_unidad_publica.posicion_esta_desactualizada
FROM vista_unidad_publica
WHERE vista_unidad_publica.ruta_id = :ruta_id
ORDER BY vista_unidad_publica.numero_economico;


-- @consulta obtener_unidad
-- GET /unidades/:unidad_id
-- Sin filas -> 404 (no existe, sin ruta o ruta inactiva).
SELECT
    vista_unidad_publica.unidad_id,
    vista_unidad_publica.numero_economico,
    vista_unidad_publica.estado,
    vista_unidad_publica.estado_actualizado_en,
    vista_unidad_publica.es_simulada,
    vista_unidad_publica.ruta_id,
    vista_unidad_publica.ruta_clave,
    vista_unidad_publica.ruta_nombre,
    vista_unidad_publica.latitud,
    vista_unidad_publica.longitud,
    vista_unidad_publica.posicion_capturada_en,
    vista_unidad_publica.posicion_antiguedad_segundos,
    vista_unidad_publica.posicion_esta_desactualizada
FROM vista_unidad_publica
WHERE vista_unidad_publica.unidad_id = :unidad_id;


-- @consulta estimar_llegada_a_parada
-- GET /unidades/:unidad_id/eta?parada_id=
-- CA07. Aproximacion: la unidad se ubica en la parada mas cercana a su posicion
-- publicada y se mide la distancia sobre la ruta hasta la parada destino.
-- El error maximo ronda media distancia entre paradas, y el calculo parte de
-- una posicion con retraso; el front debe presentarlo como aproximado.
--
-- disponibilidad:
--   disponible               minutos_estimados con valor
--   sin_posicion             la unidad no tiene posicion publicable
--   posicion_desactualizada  la ultima posicion supera antiguedad_maxima_segundos
--   unidad_sin_servicio      estado fuera_de_servicio o recorrido_finalizado
--   parada_ya_pasada         la unidad ya esta mas adelante que la parada
-- Sin filas -> 404 (unidad no publica o parada de otra ruta).
WITH unidad_consultada AS (
    SELECT
        vista_unidad_publica.unidad_id,
        vista_unidad_publica.ruta_id,
        vista_unidad_publica.estado,
        vista_unidad_publica.latitud,
        vista_unidad_publica.longitud,
        vista_unidad_publica.posicion_capturada_en,
        vista_unidad_publica.posicion_esta_desactualizada
    FROM vista_unidad_publica
    WHERE vista_unidad_publica.unidad_id = :unidad_id
),
parada_destino AS (
    SELECT
        parada.parada_id,
        parada.nombre,
        parada.distancia_desde_inicio_metros
    FROM parada
    JOIN unidad_consultada ON unidad_consultada.ruta_id = parada.ruta_id
    WHERE parada.parada_id = :parada_id
),
parada_mas_cercana AS (
    SELECT
        parada.distancia_desde_inicio_metros
    FROM parada
    JOIN unidad_consultada ON unidad_consultada.ruta_id = parada.ruta_id
    WHERE unidad_consultada.latitud IS NOT NULL
    ORDER BY (parada.latitud  - unidad_consultada.latitud)  * (parada.latitud  - unidad_consultada.latitud)
           + (parada.longitud - unidad_consultada.longitud) * (parada.longitud - unidad_consultada.longitud)
    LIMIT 1
),
velocidad AS (
    SELECT CAST(parametro.valor AS REAL) AS kilometros_por_hora
    FROM parametro
    WHERE parametro.clave = 'velocidad_promedio_kmh'
),
calculo AS (
    SELECT
        unidad_consultada.unidad_id,
        unidad_consultada.estado,
        unidad_consultada.latitud,
        unidad_consultada.posicion_capturada_en,
        unidad_consultada.posicion_esta_desactualizada,
        parada_destino.parada_id,
        parada_destino.nombre AS parada_nombre,
        parada_destino.distancia_desde_inicio_metros
            - parada_mas_cercana.distancia_desde_inicio_metros AS distancia_restante_metros,
        velocidad.kilometros_por_hora
    FROM unidad_consultada
    JOIN parada_destino
    LEFT JOIN parada_mas_cercana
    CROSS JOIN velocidad
)
SELECT
    calculo.unidad_id,
    calculo.parada_id,
    calculo.parada_nombre,
    calculo.posicion_capturada_en   AS calculado_desde_posicion_de,
    CASE
        WHEN calculo.latitud IS NULL                             THEN 'sin_posicion'
        WHEN calculo.posicion_esta_desactualizada = 1            THEN 'posicion_desactualizada'
        WHEN calculo.estado NOT IN ('en_ruta', 'retrasada')      THEN 'unidad_sin_servicio'
        WHEN calculo.distancia_restante_metros < 0               THEN 'parada_ya_pasada'
        ELSE 'disponible'
    END AS disponibilidad,
    CASE
        WHEN calculo.latitud IS NOT NULL
         AND calculo.posicion_esta_desactualizada = 0
         AND calculo.estado IN ('en_ruta', 'retrasada')
         AND calculo.distancia_restante_metros >= 0
        THEN calculo.distancia_restante_metros
    END AS distancia_restante_metros,
    CASE
        WHEN calculo.latitud IS NOT NULL
         AND calculo.posicion_esta_desactualizada = 0
         AND calculo.estado IN ('en_ruta', 'retrasada')
         AND calculo.distancia_restante_metros >= 0
        THEN CAST(round(calculo.distancia_restante_metros / (calculo.kilometros_por_hora * 1000.0 / 60)) AS INTEGER)
    END AS minutos_estimados
FROM calculo;


-- @consulta listar_avisos_de_ruta
-- GET /rutas/:ruta_id/avisos
-- Generales + los de la ruta + los de sus unidades (CA06).
SELECT
    vista_aviso_vigente.aviso_id,
    vista_aviso_vigente.tipo,
    vista_aviso_vigente.titulo,
    vista_aviso_vigente.mensaje,
    vista_aviso_vigente.ruta_id,
    vista_aviso_vigente.unidad_id,
    vista_aviso_vigente.vigente_desde,
    vista_aviso_vigente.vigente_hasta
FROM vista_aviso_vigente
WHERE (vista_aviso_vigente.ruta_id IS NULL AND vista_aviso_vigente.unidad_id IS NULL)
   OR vista_aviso_vigente.ruta_id = :ruta_id
   OR vista_aviso_vigente.unidad_id IN (
        SELECT unidad.unidad_id FROM unidad WHERE unidad.ruta_id = :ruta_id
      )
ORDER BY vista_aviso_vigente.vigente_desde DESC;


-- =============================================================================
-- 2. SESION
-- =============================================================================

-- @consulta obtener_usuario_para_login
-- POST /auth/login   { correo, contrasena }
-- El backend compara la contrasena con hash_contrasena (bcrypt).
-- Sin filas, esta_activo = 0 o hash distinto -> 401 con el mismo mensaje en
-- los tres casos, para no revelar que cuentas existen (CA09).
-- unidad_asignada_id solo aplica a choferes; va en el token o la sesion.
SELECT
    usuario.usuario_id,
    usuario.nombre_completo,
    usuario.rol,
    usuario.hash_contrasena,
    usuario.esta_activo,
    unidad.unidad_id AS unidad_asignada_id
FROM usuario
LEFT JOIN unidad ON unidad.chofer_asignado_id = usuario.usuario_id
WHERE usuario.correo = :correo;


-- =============================================================================
-- 3. CHOFER
-- La unidad se resuelve siempre a partir de :usuario_id de la sesion.
-- =============================================================================

-- @consulta chofer_obtener_mi_unidad
-- GET /chofer/unidad
-- Sin filas -> el chofer no tiene unidad; la app lo indica y bloquea el envio.
SELECT
    unidad.unidad_id,
    unidad.numero_economico,
    unidad.estado,
    unidad.estado_actualizado_en,
    ruta.ruta_id,
    ruta.clave  AS ruta_clave,
    ruta.nombre AS ruta_nombre
FROM unidad
LEFT JOIN ruta ON ruta.ruta_id = unidad.ruta_id
WHERE unidad.chofer_asignado_id = :usuario_id;


-- @consulta chofer_enviar_posicion
-- POST /chofer/posiciones   { latitud, longitud, capturada_en, velocidad_kmh? }
-- Errores esperados:
--   CHOFER_NO_ASIGNADO_A_LA_UNIDAD   403 (o el chofer no tiene unidad)
--   POSICION_FUERA_DE_ORDEN          409, el cliente descarta y sigue
--   CHECK constraint failed          422, coordenada o fecha invalida
-- No se registra en bitacora: la propia tabla ya guarda emisor y hora.
INSERT INTO posicion (unidad_id, latitud, longitud, capturada_en, velocidad_kmh, es_simulada, enviada_por_usuario_id)
VALUES (
    (SELECT unidad.unidad_id FROM unidad WHERE unidad.chofer_asignado_id = :usuario_id),
    :latitud,
    :longitud,
    :capturada_en,
    :velocidad_kmh,
    :es_simulada,
    :usuario_id
)
RETURNING posicion_id, unidad_id, capturada_en, recibida_en;


-- @consulta chofer_registrar_cambio_estado_en_bitacora
-- PATCH /chofer/unidad/estado   { estado }
-- [TRANSACCION] 1 de 2. Guarda el estado anterior antes de modificarlo.
-- 0 filas insertadas -> el chofer no tiene unidad: ROLLBACK y 409.
INSERT INTO bitacora (usuario_id, tabla_afectada, registro_id, accion, valor_anterior, valor_nuevo)
SELECT
    :usuario_id,
    'unidad',
    unidad.unidad_id,
    'cambiar_estado',
    json_object('estado', unidad.estado),
    json_object('estado', :estado_nuevo)
FROM unidad
WHERE unidad.chofer_asignado_id = :usuario_id;


-- @consulta chofer_cambiar_estado_de_mi_unidad
-- [TRANSACCION] 2 de 2. Estado invalido -> CHECK constraint failed: ROLLBACK y 422.
-- estado_actualizado_en lo pone el trigger; RETURNING no lo ve, leerlo despues
-- con chofer_obtener_mi_unidad si se necesita.
UPDATE unidad
SET estado = :estado_nuevo
WHERE unidad.chofer_asignado_id = :usuario_id
RETURNING unidad_id, estado;


-- =============================================================================
-- 4. OPERADOR Y ADMINISTRADOR
-- =============================================================================

-- @consulta panel_listar_unidades
-- GET /panel/unidades
-- Incluye unidades sin ruta o en rutas inactivas. La posicion sigue saliendo
-- de la vista publica: el panel tampoco expone la coordenada original.
SELECT
    unidad.unidad_id,
    unidad.numero_economico,
    unidad.estado,
    unidad.estado_actualizado_en,
    unidad.es_simulada,
    ruta.ruta_id,
    ruta.clave                                 AS ruta_clave,
    ruta.esta_activa                           AS ruta_esta_activa,
    usuario.usuario_id                         AS chofer_id,
    usuario.nombre_completo                    AS chofer_nombre,
    vista_posicion_publica.capturada_en        AS posicion_capturada_en,
    vista_posicion_publica.esta_desactualizada AS posicion_esta_desactualizada
FROM unidad
LEFT JOIN ruta                   ON ruta.ruta_id = unidad.ruta_id
LEFT JOIN usuario                ON usuario.usuario_id = unidad.chofer_asignado_id
LEFT JOIN vista_posicion_publica ON vista_posicion_publica.unidad_id = unidad.unidad_id
ORDER BY unidad.numero_economico;


-- @consulta panel_registrar_cambio_estado_en_bitacora
-- PATCH /panel/unidades/:unidad_id/estado   { estado }
-- [TRANSACCION] 1 de 2. 0 filas -> la unidad no existe: ROLLBACK y 404.
INSERT INTO bitacora (usuario_id, tabla_afectada, registro_id, accion, valor_anterior, valor_nuevo)
SELECT
    :usuario_id,
    'unidad',
    unidad.unidad_id,
    'cambiar_estado',
    json_object('estado', unidad.estado),
    json_object('estado', :estado_nuevo)
FROM unidad
WHERE unidad.unidad_id = :unidad_id;


-- @consulta panel_cambiar_estado_de_unidad
-- [TRANSACCION] 2 de 2.
UPDATE unidad
SET estado = :estado_nuevo
WHERE unidad.unidad_id = :unidad_id
RETURNING unidad_id, estado;


-- @consulta panel_listar_avisos
-- GET /panel/avisos
-- Todos, con su situacion calculada para mostrar en el panel.
SELECT
    aviso.aviso_id,
    aviso.tipo,
    aviso.titulo,
    aviso.mensaje,
    aviso.ruta_id,
    aviso.unidad_id,
    aviso.esta_publicado,
    aviso.vigente_desde,
    aviso.vigente_hasta,
    usuario.nombre_completo AS creado_por_nombre,
    CASE
        WHEN aviso.esta_publicado = 0                                         THEN 'borrador'
        WHEN aviso.vigente_hasta IS NOT NULL AND aviso.vigente_hasta <= unixepoch() THEN 'vencido'
        WHEN aviso.vigente_desde > unixepoch()                                THEN 'programado'
        ELSE 'visible'
    END AS situacion
FROM aviso
JOIN usuario ON usuario.usuario_id = aviso.creado_por
ORDER BY aviso.creado_en DESC, aviso.aviso_id DESC;


-- @consulta panel_crear_aviso
-- POST /panel/avisos   { tipo, titulo, mensaje, ruta_id?, unidad_id?, vigente_desde, vigente_hasta? }
-- Se crea como borrador. Despues: registrar_en_bitacora con accion 'crear'.
INSERT INTO aviso (tipo, titulo, mensaje, ruta_id, unidad_id, esta_publicado, vigente_desde, vigente_hasta, creado_por)
VALUES (:tipo, :titulo, :mensaje, :ruta_id, :unidad_id, 0, :vigente_desde, :vigente_hasta, :usuario_id)
RETURNING aviso_id, esta_publicado;


-- @consulta panel_cambiar_publicacion_de_aviso
-- PATCH /panel/avisos/:aviso_id/publicacion   { esta_publicado: 0 | 1 }
-- Despues: registrar_en_bitacora con accion 'publicar' o 'despublicar'.
-- Sin filas -> 404.
UPDATE aviso
SET esta_publicado = :esta_publicado
WHERE aviso.aviso_id = :aviso_id
RETURNING aviso_id, esta_publicado;


-- @consulta registrar_en_bitacora
-- Uso general para toda escritura del panel que no tenga su propio bloque.
-- valor_anterior y valor_nuevo: JSON en texto (JSON.stringify) o NULL.
INSERT INTO bitacora (usuario_id, tabla_afectada, registro_id, accion, valor_anterior, valor_nuevo)
VALUES (:usuario_id, :tabla_afectada, :registro_id, :accion, :valor_anterior, :valor_nuevo);


-- =============================================================================
-- 5. ADMINISTRADOR
-- Cada bloque va seguido de registrar_en_bitacora en la misma transaccion.
-- =============================================================================

-- @consulta admin_crear_usuario
-- POST /admin/usuarios   { nombre_completo, correo, contrasena, rol }
-- :hash_contrasena lo genera el backend. Correo repetido -> UNIQUE: 409.
INSERT INTO usuario (nombre_completo, correo, hash_contrasena, rol)
VALUES (:nombre_completo, :correo, :hash_contrasena, :rol)
RETURNING usuario_id, nombre_completo, correo, rol, esta_activo;


-- @consulta admin_cambiar_activacion_de_usuario
-- PATCH /admin/usuarios/:usuario_destino_id   { esta_activo: 0 | 1 }
-- Desactivar a un chofer le quita la unidad (trigger).
-- El backend debe impedir que un administrador se desactive a si mismo.
UPDATE usuario
SET esta_activo = :esta_activo
WHERE usuario.usuario_id = :usuario_destino_id
RETURNING usuario_id, esta_activo;


-- @consulta admin_crear_ruta
-- POST /admin/rutas   { clave, nombre, descripcion? }
INSERT INTO ruta (clave, nombre, descripcion, es_simulada)
VALUES (:clave, :nombre, :descripcion, :es_simulada)
RETURNING ruta_id, clave, nombre;


-- @consulta admin_agregar_punto_de_trazo
-- POST /admin/rutas/:ruta_id/trazo   [{ secuencia, latitud, longitud }, ...]
-- Ejecutar una vez por punto dentro de una sola transaccion.
INSERT INTO ruta_trazo (ruta_id, secuencia, latitud, longitud)
VALUES (:ruta_id, :secuencia, :latitud, :longitud);


-- @consulta admin_agregar_parada
-- POST /admin/rutas/:ruta_id/paradas   { orden, nombre, latitud, longitud, distancia_desde_inicio_metros }
-- Orden repetido en la misma ruta -> UNIQUE: 409.
INSERT INTO parada (ruta_id, orden, nombre, latitud, longitud, distancia_desde_inicio_metros)
VALUES (:ruta_id, :orden, :nombre, :latitud, :longitud, :distancia_desde_inicio_metros)
RETURNING parada_id;


-- @consulta admin_crear_unidad
-- POST /admin/unidades   { numero_economico, ruta_id?, chofer_asignado_id? }
-- Errores: UNIQUE (numero o chofer ya usado) 409; EL_USUARIO_NO_ES_CHOFER_ACTIVO 422.
INSERT INTO unidad (numero_economico, ruta_id, chofer_asignado_id, es_simulada)
VALUES (:numero_economico, :ruta_id, :chofer_asignado_id, :es_simulada)
RETURNING unidad_id, numero_economico, estado;


-- @consulta admin_asignar_chofer_a_unidad
-- PATCH /admin/unidades/:unidad_id/chofer   { chofer_asignado_id | null }
-- null libera la unidad. Mismos errores que admin_crear_unidad.
UPDATE unidad
SET chofer_asignado_id = :chofer_asignado_id
WHERE unidad.unidad_id = :unidad_id
RETURNING unidad_id, chofer_asignado_id;


-- @consulta admin_asignar_ruta_a_unidad
-- PATCH /admin/unidades/:unidad_id/ruta   { ruta_id | null }
UPDATE unidad
SET ruta_id = :ruta_id
WHERE unidad.unidad_id = :unidad_id
RETURNING unidad_id, ruta_id;


-- @consulta admin_listar_parametros
-- GET /admin/parametros
SELECT
    parametro.clave,
    parametro.valor,
    parametro.descripcion
FROM parametro
ORDER BY parametro.clave;


-- @consulta admin_actualizar_parametro
-- PATCH /admin/parametros/:clave   { valor }
-- El backend valida que el valor sea un entero positivo antes de guardar.
-- Sin filas -> la clave no existe: 404.
UPDATE parametro
SET valor = :valor
WHERE parametro.clave = :clave
RETURNING clave, valor;


-- @consulta admin_listar_bitacora
-- GET /admin/bitacora?tabla_afectada=&registro_id=
-- Filtros opcionales: NULL los ignora. Evidencia para CA09.
SELECT
    bitacora.bitacora_id,
    bitacora.realizado_en,
    usuario.nombre_completo AS realizado_por,
    usuario.rol,
    bitacora.tabla_afectada,
    bitacora.registro_id,
    bitacora.accion,
    bitacora.valor_anterior,
    bitacora.valor_nuevo
FROM bitacora
LEFT JOIN usuario ON usuario.usuario_id = bitacora.usuario_id
WHERE (:tabla_afectada IS NULL OR bitacora.tabla_afectada = :tabla_afectada)
  AND (:registro_id    IS NULL OR bitacora.registro_id    = :registro_id)
ORDER BY bitacora.realizado_en DESC, bitacora.bitacora_id DESC
LIMIT 200;


-- =============================================================================
-- 6. SIMULADOR
-- Proceso interno, sin sesion de usuario. No exponer como endpoint publico.
-- =============================================================================

-- @consulta simulador_insertar_posicion
-- Mismos errores que chofer_enviar_posicion salvo el de chofer no asignado.
INSERT INTO posicion (unidad_id, latitud, longitud, capturada_en, velocidad_kmh, es_simulada, enviada_por_usuario_id)
VALUES (:unidad_id, :latitud, :longitud, :capturada_en, :velocidad_kmh, 1, NULL)
RETURNING posicion_id, capturada_en;

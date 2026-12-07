'use strict';

const { obtenerDB } = require('../db/conexion');

// ─── UNIDADES ────────────────────────────────────────────────────────────────

// GET /panel/unidades
function listarUnidades(req, res) {
    const db = obtenerDB();
    const unidades = db.prepare(`
        SELECT
            u.unidad_id, u.numero_economico, u.estado, u.estado_actualizado_en, u.es_simulada,
            r.ruta_id, r.clave AS ruta_clave, r.esta_activa AS ruta_esta_activa,
            usr.usuario_id AS chofer_id, usr.nombre_completo AS chofer_nombre,
            vp.capturada_en AS posicion_capturada_en,
            vp.esta_desactualizada AS posicion_esta_desactualizada
        FROM unidad u
        LEFT JOIN ruta r ON r.ruta_id = u.ruta_id
        LEFT JOIN usuario usr ON usr.usuario_id = u.chofer_asignado_id
        LEFT JOIN vista_posicion_publica vp ON vp.unidad_id = u.unidad_id
        ORDER BY u.numero_economico
    `).all();

    return res.json(unidades);
}

// GET /panel/choferes — incluye la unidad actual para ofrecer solo choferes disponibles.
function listarChoferes(req, res) {
    const db = obtenerDB();
    const choferes = db.prepare(`
        SELECT u.usuario_id, u.nombre_completo, u.correo,
               un.unidad_id AS unidad_asignada_id,
               un.numero_economico AS unidad_asignada
        FROM usuario u
        LEFT JOIN unidad un ON un.chofer_asignado_id = u.usuario_id
        WHERE u.rol = 'chofer' AND u.esta_activo = 1
        ORDER BY u.nombre_completo
    `).all();
    return res.json(choferes);
}

// PATCH /panel/unidades/:unidad_id/chofer
function asignarChofer(req, res) {
    const unidadId = Number(req.params.unidad_id);
    const choferId = req.body.chofer_asignado_id;
    if (!Number.isInteger(unidadId) || unidadId <= 0) {
        return res.status(422).json({ error: 'Unidad inválida' });
    }
    if (choferId !== null && choferId !== undefined && (!Number.isInteger(choferId) || choferId <= 0)) {
        return res.status(422).json({ error: 'Chofer inválido' });
    }

    const db = obtenerDB();
    const unidad = db.prepare(`
        SELECT unidad_id, chofer_asignado_id FROM unidad WHERE unidad_id = ?
    `).get(unidadId);
    if (!unidad) return res.status(404).json({ error: 'Unidad no encontrada' });

    if (choferId != null) {
        const chofer = db.prepare(`
            SELECT usuario_id FROM usuario
            WHERE usuario_id = ? AND rol = 'chofer' AND esta_activo = 1
        `).get(choferId);
        if (!chofer) return res.status(422).json({ error: 'El usuario seleccionado no es un chofer activo' });
        const otraUnidad = db.prepare(`
            SELECT numero_economico FROM unidad
            WHERE chofer_asignado_id = ? AND unidad_id <> ?
        `).get(choferId, unidadId);
        if (otraUnidad) {
            return res.status(409).json({ error: `El chofer ya está asignado a ${otraUnidad.numero_economico}` });
        }
    }

    const nuevoChoferId = choferId ?? null;
    db.exec('BEGIN');
    try {
        db.prepare(`
            INSERT INTO bitacora (usuario_id, tabla_afectada, registro_id, accion, valor_anterior, valor_nuevo)
            VALUES (?, 'unidad', ?, 'modificar', ?, ?)
        `).run(
            req.usuario.usuario_id,
            unidadId,
            JSON.stringify({ chofer_asignado_id: unidad.chofer_asignado_id }),
            JSON.stringify({ chofer_asignado_id: nuevoChoferId }),
        );
        db.prepare('UPDATE unidad SET chofer_asignado_id = ? WHERE unidad_id = ?')
            .run(nuevoChoferId, unidadId);
        db.exec('COMMIT');
        return res.json({ unidad_id: unidadId, chofer_asignado_id: nuevoChoferId });
    } catch (err) {
        db.exec('ROLLBACK');
        if ((err.message || '').includes('UNIQUE')) {
            return res.status(409).json({ error: 'El chofer ya está asignado a otra unidad' });
        }
        if ((err.message || '').includes('EL_USUARIO_NO_ES_CHOFER_ACTIVO')) {
            return res.status(422).json({ error: 'El usuario seleccionado no es un chofer activo' });
        }
        throw err;
    }
}

// PATCH /panel/unidades/:unidad_id/estado
function cambiarEstadoUnidad(req, res) {
    const { estado } = req.body;
    const estadosValidos = ['en_ruta', 'retrasada', 'fuera_de_servicio', 'recorrido_finalizado'];

    if (!estado || !estadosValidos.includes(estado)) {
        return res.status(422).json({ error: `Estado inválido. Valores: ${estadosValidos.join(', ')}` });
    }

    const db = obtenerDB();
    const unidad = db.prepare('SELECT unidad_id, estado FROM unidad WHERE unidad_id = ?').get(req.params.unidad_id);
    if (!unidad) return res.status(404).json({ error: 'Unidad no encontrada' });

    db.exec('BEGIN');
    try {
        db.prepare(`
            INSERT INTO bitacora (usuario_id, tabla_afectada, registro_id, accion, valor_anterior, valor_nuevo)
            VALUES (?, 'unidad', ?, 'cambiar_estado', ?, ?)
        `).run(
            req.usuario.usuario_id,
            unidad.unidad_id,
            JSON.stringify({ estado: unidad.estado }),
            JSON.stringify({ estado }),
        );

        db.prepare('UPDATE unidad SET estado = ? WHERE unidad_id = ?').run(estado, unidad.unidad_id);

        db.exec('COMMIT');
        return res.json({ unidad_id: unidad.unidad_id, estado });
    } catch (err) {
        db.exec('ROLLBACK');
        throw err;
    }
}

// ─── AVISOS ──────────────────────────────────────────────────────────────────

// GET /panel/avisos
function listarAvisos(req, res) {
    const db = obtenerDB();
    const avisos = db.prepare(`
        SELECT
            a.aviso_id, a.tipo, a.titulo, a.mensaje,
            a.ruta_id, a.unidad_id, a.esta_publicado,
            a.vigente_desde, a.vigente_hasta,
            u.nombre_completo AS creado_por_nombre,
            CASE
                WHEN a.esta_publicado = 0 THEN 'borrador'
                WHEN a.vigente_hasta IS NOT NULL AND a.vigente_hasta <= unixepoch() THEN 'vencido'
                WHEN a.vigente_desde > unixepoch() THEN 'programado'
                ELSE 'visible'
            END AS situacion
        FROM aviso a
        JOIN usuario u ON u.usuario_id = a.creado_por
        ORDER BY a.creado_en DESC, a.aviso_id DESC
    `).all();

    return res.json(avisos);
}

// POST /panel/avisos
function crearAviso(req, res) {
    const { tipo, titulo, mensaje, ruta_id, unidad_id, vigente_desde, vigente_hasta } = req.body;
    const tiposValidos = ['retraso', 'horario', 'suspension', 'incidencia'];

    if (!tipo || !tiposValidos.includes(tipo)) {
        return res.status(422).json({ error: `Tipo inválido. Valores: ${tiposValidos.join(', ')}` });
    }
    if (!titulo || !mensaje || !vigente_desde) {
        return res.status(400).json({ error: 'titulo, mensaje y vigente_desde son requeridos' });
    }

    const db = obtenerDB();

    try {
        const resultado = db.prepare(`
            INSERT INTO aviso (tipo, titulo, mensaje, ruta_id, unidad_id, esta_publicado, vigente_desde, vigente_hasta, creado_por)
            VALUES (?, ?, ?, ?, ?, 0, ?, ?, ?)
        `).run(tipo, titulo, mensaje, ruta_id ?? null, unidad_id ?? null, vigente_desde, vigente_hasta ?? null, req.usuario.usuario_id);

        const aviso_id = Number(resultado.lastInsertRowid);

        db.prepare(`
            INSERT INTO bitacora (usuario_id, tabla_afectada, registro_id, accion, valor_anterior, valor_nuevo)
            VALUES (?, 'aviso', ?, 'crear', NULL, ?)
        `).run(req.usuario.usuario_id, aviso_id, JSON.stringify({ tipo, titulo }));

        return res.status(201).json({ aviso_id, esta_publicado: 0 });
    } catch (err) {
        if ((err.message || '').includes('CHECK constraint')) {
            return res.status(422).json({ error: 'Datos inválidos', detalle: err.message });
        }
        throw err;
    }
}

// PATCH /panel/avisos/:aviso_id/publicacion
function cambiarPublicacion(req, res) {
    const { esta_publicado } = req.body;
    if (esta_publicado !== 0 && esta_publicado !== 1) {
        return res.status(422).json({ error: 'esta_publicado debe ser 0 o 1' });
    }

    const db = obtenerDB();
    const aviso = db.prepare('SELECT aviso_id, esta_publicado FROM aviso WHERE aviso_id = ?').get(req.params.aviso_id);
    if (!aviso) return res.status(404).json({ error: 'Aviso no encontrado' });

    db.prepare('UPDATE aviso SET esta_publicado = ? WHERE aviso_id = ?').run(esta_publicado, aviso.aviso_id);

    const accion = esta_publicado ? 'publicar' : 'despublicar';
    db.prepare(`
        INSERT INTO bitacora (usuario_id, tabla_afectada, registro_id, accion, valor_anterior, valor_nuevo)
        VALUES (?, 'aviso', ?, ?, ?, ?)
    `).run(
        req.usuario.usuario_id,
        aviso.aviso_id,
        accion,
        JSON.stringify({ esta_publicado: aviso.esta_publicado }),
        JSON.stringify({ esta_publicado }),
    );

    return res.json({ aviso_id: aviso.aviso_id, esta_publicado });
}

// DELETE /panel/avisos/:aviso_id
function eliminarAviso(req, res) {
    const db = obtenerDB();
    const aviso = db.prepare('SELECT aviso_id, titulo FROM aviso WHERE aviso_id = ?').get(req.params.aviso_id);
    if (!aviso) return res.status(404).json({ error: 'Aviso no encontrado' });

    db.prepare(`
        INSERT INTO bitacora (usuario_id, tabla_afectada, registro_id, accion, valor_anterior, valor_nuevo)
        VALUES (?, 'aviso', ?, 'eliminar', ?, NULL)
    `).run(req.usuario.usuario_id, aviso.aviso_id, JSON.stringify({ titulo: aviso.titulo }));

    db.prepare('DELETE FROM aviso WHERE aviso_id = ?').run(aviso.aviso_id);

    return res.status(204).send();
}

module.exports = {
    listarUnidades,
    listarChoferes,
    asignarChofer,
    cambiarEstadoUnidad,
    listarAvisos,
    crearAviso,
    cambiarPublicacion,
    eliminarAviso,
};

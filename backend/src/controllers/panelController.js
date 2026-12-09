'use strict';

const { obtenerDB } = require('../db/conexion');

// ─── UNIDADES ────────────────────────────────────────────────────────────────

// GET /panel/unidades
function listarUnidades(req, res) {
    const db = obtenerDB();
    const unidades = db.prepare(`
        SELECT
            u.unidad_id, u.numero_economico, u.placa, u.numero_serie, u.estado, u.estado_actualizado_en, u.es_simulada, u.turno, u.hora_salida,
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
    listarAvisos,
    crearAviso,
    cambiarPublicacion,
    eliminarAviso,
};

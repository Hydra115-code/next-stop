'use strict';

const { obtenerDB } = require('../db/conexion');

// GET /chofer/unidad
function obtenerMiUnidad(req, res) {
    const db = obtenerDB();
    const unidad = db.prepare(`
        SELECT
            u.unidad_id, u.numero_economico, u.estado, u.estado_actualizado_en, u.turno, u.hora_salida,
            r.ruta_id, r.clave AS ruta_clave, r.nombre AS ruta_nombre
        FROM unidad u
        LEFT JOIN ruta r ON r.ruta_id = u.ruta_id
        WHERE u.chofer_asignado_id = ?
    `).get(req.usuario.usuario_id);

    if (!unidad) {
        return res.status(404).json({ error: 'No tienes una unidad asignada' });
    }
    return res.json(unidad);
}

// POST /chofer/posiciones
// Body: { latitud, longitud, capturada_en, velocidad_kmh? }
function enviarPosicion(req, res) {
    const { latitud, longitud, capturada_en, velocidad_kmh } = req.body;

    if (latitud == null || longitud == null || capturada_en == null) {
        return res.status(400).json({ error: 'latitud, longitud y capturada_en son requeridos' });
    }

    const db = obtenerDB();

    try {
        const resultado = db.prepare(`
            INSERT INTO posicion (unidad_id, latitud, longitud, capturada_en, velocidad_kmh, es_simulada, enviada_por_usuario_id)
            VALUES (
                (SELECT unidad_id FROM unidad WHERE chofer_asignado_id = ?),
                ?, ?, ?, ?, 0, ?
            )
        `).run(req.usuario.usuario_id, latitud, longitud, capturada_en, velocidad_kmh ?? null, req.usuario.usuario_id);

        return res.status(201).json({
            posicion_id: Number(resultado.lastInsertRowid),
            capturada_en,
        });
    } catch (err) {
        const msg = err.message || '';
        if (msg.includes('POSICION_FUERA_DE_ORDEN')) {
            return res.status(409).json({ error: 'POSICION_FUERA_DE_ORDEN' });
        }
        if (msg.includes('CHOFER_NO_ASIGNADO_A_LA_UNIDAD')) {
            return res.status(403).json({ error: 'CHOFER_NO_ASIGNADO_A_LA_UNIDAD' });
        }
        if (msg.includes('NOT NULL constraint') || msg.includes('CHECK constraint')) {
            return res.status(422).json({ error: 'Datos de posición inválidos', detalle: msg });
        }
        throw err;
    }
}

// PATCH /chofer/unidad/estado
// Body: { estado }
function cambiarEstado(req, res) {
    const { estado } = req.body;
    const estadosValidos = ['en_ruta', 'recorrido_finalizado'];

    if (!estado || !estadosValidos.includes(estado)) {
        return res.status(422).json({ error: 'El chofer solo puede iniciar o finalizar su recorrido' });
    }

    const db = obtenerDB();

    // Obtener la unidad para registrar en bitácora
    const unidad = db.prepare('SELECT unidad_id, estado FROM unidad WHERE chofer_asignado_id = ?').get(req.usuario.usuario_id);
    if (!unidad) {
        return res.status(409).json({ error: 'No tienes una unidad asignada' });
    }

    const puedeIniciar = estado === 'en_ruta' && unidad.estado === 'fuera_de_servicio';
    const puedeFinalizar = estado === 'recorrido_finalizado' && ['en_ruta', 'retrasada'].includes(unidad.estado);
    if (!puedeIniciar && !puedeFinalizar) {
        return res.status(409).json({ error: 'El recorrido ya está en ese estado o no permite ese cambio' });
    }

    db.exec('BEGIN');
    try {
        // Registrar en bitácora (1 de 2)
        db.prepare(`
            INSERT INTO bitacora (usuario_id, tabla_afectada, registro_id, accion, valor_anterior, valor_nuevo)
            VALUES (?, 'unidad', ?, 'cambiar_estado', ?, ?)
        `).run(
            req.usuario.usuario_id,
            unidad.unidad_id,
            JSON.stringify({ estado: unidad.estado }),
            JSON.stringify({ estado }),
        );

        // Actualizar estado (2 de 2)
        db.prepare('UPDATE unidad SET estado = ? WHERE unidad_id = ?').run(estado, unidad.unidad_id);

        db.exec('COMMIT');
        return res.json({ unidad_id: unidad.unidad_id, estado });
    } catch (err) {
        db.exec('ROLLBACK');
        throw err;
    }
}

module.exports = { obtenerMiUnidad, enviarPosicion, cambiarEstado };

'use strict';

const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const { obtenerDB } = require('../db/conexion');

/**
 * POST /auth/login
 * Body: { correo | identificador, contrasena }
 * Responde con el token JWT y datos básicos del usuario.
 */
async function login(req, res) {
    const identificador = String(req.body.identificador ?? req.body.correo ?? req.body.nombre_usuario ?? '').trim();
    const { contrasena } = req.body;

    if (!identificador || !contrasena) {
        return res.status(400).json({ error: 'Correo o nombre de usuario y contraseña son requeridos' });
    }

    const db = obtenerDB();

    const fila = db.prepare(`
        SELECT
            u.usuario_id,
            u.nombre_completo,
            u.nombre_usuario,
            u.rol,
            u.hash_contrasena,
            u.esta_activo,
            un.unidad_id AS unidad_asignada_id
        FROM usuario u
        LEFT JOIN unidad un ON un.chofer_asignado_id = u.usuario_id
        WHERE lower(u.correo) = lower(?) OR lower(u.nombre_usuario) = lower(?)
        ORDER BY CASE WHEN lower(u.correo) = lower(?) THEN 0 ELSE 1 END
        LIMIT 1
    `).get(identificador, identificador, identificador);

    // Mismo mensaje para usuario no existe, inactivo o contraseña incorrecta (CA09)
    const mensajeGenerico = 'Correo o contraseña incorrectos';

    if (!fila || !fila.esta_activo) {
        return res.status(401).json({ error: mensajeGenerico });
    }

    const contrasenaValida = await bcrypt.compare(contrasena, fila.hash_contrasena);
    if (!contrasenaValida) {
        return res.status(401).json({ error: mensajeGenerico });
    }

    // Cerrar sesión marca el fin del turno; el siguiente inicio prepara otra vez la unidad.
    if (fila.rol === 'chofer' && fila.unidad_asignada_id != null) {
        const unidad = db.prepare(`
            SELECT unidad_id, estado
            FROM unidad
            WHERE unidad_id = ? AND chofer_asignado_id = ?
        `).get(fila.unidad_asignada_id, fila.usuario_id);

        if (unidad?.estado === 'recorrido_finalizado') {
            db.exec('BEGIN');
            try {
                db.prepare(`
                    INSERT INTO bitacora (
                        usuario_id, tabla_afectada, registro_id, accion,
                        valor_anterior, valor_nuevo
                    ) VALUES (?, 'unidad', ?, 'cambiar_estado', ?, ?)
                `).run(
                    fila.usuario_id,
                    unidad.unidad_id,
                    JSON.stringify({ estado: unidad.estado }),
                    JSON.stringify({ estado: 'fuera_de_servicio' }),
                );
                db.prepare(`
                    UPDATE unidad
                    SET estado = 'fuera_de_servicio'
                    WHERE unidad_id = ? AND chofer_asignado_id = ?
                `).run(unidad.unidad_id, fila.usuario_id);
                db.exec('COMMIT');
            } catch (error) {
                db.exec('ROLLBACK');
                throw error;
            }
        }
    }

    const payload = {
        usuario_id: fila.usuario_id,
        nombre_completo: fila.nombre_completo,
        rol: fila.rol,
        unidad_asignada_id: fila.unidad_asignada_id ?? null,
    };

    const token = jwt.sign(payload, process.env.JWT_SECRET, {
        expiresIn: process.env.JWT_EXPIRES_IN || '8h',
    });

    return res.json({
        token,
        usuario: {
            usuario_id: fila.usuario_id,
            nombre_completo: fila.nombre_completo,
            rol: fila.rol,
            unidad_asignada_id: fila.unidad_asignada_id ?? null,
        },
    });
}

/**
 * POST /auth/registro
 * Solo crea usuarios con rol "pasajero" (ciudadano).
 * Body: { nombre_completo, nombre_usuario, correo, contrasena }
 */
async function registro(req, res) {
    const { nombre_completo, nombre_usuario, correo, contrasena } = req.body;

    if (!nombre_completo || !nombre_usuario || !correo || !contrasena) {
        return res.status(400).json({ error: 'Todos los campos son requeridos' });
    }

    const usuarioNormalizado = String(nombre_usuario).trim().toLowerCase();
    if (!/^[a-z0-9._]{3,30}$/.test(usuarioNormalizado)) {
        return res.status(422).json({ error: 'El nombre de usuario debe tener 3–30 letras, números, puntos o guiones bajos' });
    }

    if (contrasena.length < 6) {
        return res.status(400).json({ error: 'La contraseña debe tener al menos 6 caracteres' });
    }

    const db = obtenerDB();

    const existente = db.prepare('SELECT usuario_id FROM usuario WHERE correo = ?').get(correo);
    if (existente) {
        return res.status(409).json({ error: 'El correo ya está registrado' });
    }
    const usuarioExistente = db.prepare('SELECT usuario_id FROM usuario WHERE nombre_usuario = ?').get(usuarioNormalizado);
    if (usuarioExistente) {
        return res.status(409).json({ error: 'El nombre de usuario ya está ocupado' });
    }

    const hash = await bcrypt.hash(contrasena, 10);

    // Las cuentas públicas no deben obtener permisos de operador.
    try {
        const resultado = db.prepare(`
            INSERT INTO usuario (nombre_completo, nombre_usuario, correo, hash_contrasena, rol)
            VALUES (?, ?, ?, ?, 'pasajero')
        `).run(nombre_completo.trim(), usuarioNormalizado, correo.trim(), hash);

        return res.status(201).json({
            usuario_id: Number(resultado.lastInsertRowid),
            nombre_completo: nombre_completo.trim(),
            nombre_usuario: usuarioNormalizado,
            correo: correo.trim(),
            rol: 'pasajero',
        });
    } catch (err) {
        if (err.message && err.message.includes('UNIQUE')) {
            if (err.message.includes('nombre_usuario')) {
                return res.status(409).json({ error: 'El nombre de usuario ya está ocupado' });
            }
            return res.status(409).json({ error: 'El correo ya está registrado' });
        }
        throw err;
    }
}

/** PATCH /auth/contrasena: actualiza la contraseña de la sesión autenticada. */
async function cambiarContrasena(req, res) {
    const { contrasena_actual, contrasena_nueva } = req.body;
    if (!contrasena_actual || !contrasena_nueva || contrasena_nueva.length < 6) {
        return res.status(400).json({ error: 'Ingresa la contraseña actual y una nueva de al menos 6 caracteres' });
    }
    const db = obtenerDB();
    const usuario = db.prepare('SELECT hash_contrasena FROM usuario WHERE usuario_id = ? AND esta_activo = 1')
        .get(req.usuario.usuario_id);
    if (!usuario || !(await bcrypt.compare(contrasena_actual, usuario.hash_contrasena))) {
        return res.status(400).json({ error: 'La contraseña actual no es correcta' });
    }
    const hash = await bcrypt.hash(contrasena_nueva, 10);
    db.prepare('UPDATE usuario SET hash_contrasena = ? WHERE usuario_id = ?').run(hash, req.usuario.usuario_id);
    return res.json({ mensaje: 'Contraseña actualizada' });
}

module.exports = { login, registro, cambiarContrasena };

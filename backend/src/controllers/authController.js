'use strict';

const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const crypto = require('node:crypto');
const nodemailer = require('nodemailer');
const { obtenerDB } = require('../db/conexion');

const mensajeRecuperacion = 'Si el correo corresponde a una cuenta, recibirás instrucciones para restablecer la contraseña.';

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
            u.correo,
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
            correo: fila.correo,
            nombre_usuario: fila.nombre_usuario,
            rol: fila.rol,
            unidad_asignada_id: fila.unidad_asignada_id ?? null,
        },
    });
}

function obtenerPerfil(req, res) {
    const db = obtenerDB();
    const usuario = db.prepare(`
        SELECT usuario_id, nombre_completo, nombre_usuario, correo, rol
        FROM usuario WHERE usuario_id = ? AND esta_activo = 1
    `).get(req.usuario.usuario_id);
    if (!usuario) return res.status(404).json({ error: 'Cuenta no encontrada' });
    return res.json(usuario);
}

/**
 * POST /auth/registro
 * Solo crea usuarios con rol "pasajero" (ciudadano).
 * Body: { nombre_completo, nombre_usuario, correo, contrasena }
 */
async function registro(req, res) {
    const { nombre_completo, nombre_usuario, correo, contrasena, acepta_terminos } = req.body;

    if (!nombre_completo || !nombre_usuario || !correo || !contrasena || acepta_terminos !== true) {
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
            INSERT INTO usuario (nombre_completo, nombre_usuario, correo, hash_contrasena, rol, terminos_aceptados_en)
            VALUES (?, ?, ?, ?, 'pasajero', ?)
        `).run(nombre_completo.trim(), usuarioNormalizado, correo.trim(), hash, new Date().toISOString());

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

/** POST /auth/recuperar: solicita un código temporal por correo. */
async function solicitarRecuperacion(req, res) {
    const identificador = String(req.body.identificador ?? req.body.correo ?? '').trim().toLowerCase();
    if (!identificador) return res.status(400).json({ error: 'Escribe el correo o nombre de usuario de tu cuenta' });
    const db = obtenerDB();
    const usuario = db.prepare(`
        SELECT usuario_id, correo FROM usuario
        WHERE (lower(correo) = ? OR lower(nombre_usuario) = ?) AND esta_activo = 1
    `).get(identificador, identificador);
    if (!usuario) return res.json({ mensaje: mensajeRecuperacion });
    const solicitudes = db.prepare(`
        SELECT COUNT(*) AS total FROM restablecimiento_contrasena
        WHERE usuario_id = ? AND enviado_en IS NOT NULL AND enviado_en > unixepoch() - 3600
    `).get(usuario.usuario_id).total;
    if (solicitudes >= 3) return res.json({ mensaje: mensajeRecuperacion });

    const codigo = String(crypto.randomInt(100000, 1000000));
    const hash = await bcrypt.hash(codigo, 10);
    const registroCreado = db.prepare(`
        INSERT INTO restablecimiento_contrasena (usuario_id, codigo_hash, expira_en)
        VALUES (?, ?, unixepoch() + 600)
    `).run(usuario.usuario_id, hash);
    const restablecimientoId = Number(registroCreado.lastInsertRowid);
    const marcarEnviado = () => db.prepare(`
        UPDATE restablecimiento_contrasena SET enviado_en = unixepoch()
        WHERE restablecimiento_id = ?
    `).run(restablecimientoId);
    const borrarIntento = () => db.prepare(
        'DELETE FROM restablecimiento_contrasena WHERE restablecimiento_id = ?'
    ).run(restablecimientoId);

    const usuarioGmail = String(process.env.GMAIL_USER ?? '').trim();
    const contrasenaAppGmail = String(process.env.GMAIL_APP_PASSWORD ?? '').replace(/\s+/g, '');
    const apiKey = process.env.RESEND_API_KEY;
    const remitente = process.env.EMAIL_FROM;
    const enviarConResend = async () => {
        const envio = await fetch('https://api.resend.com/emails', {
            method: 'POST',
            headers: { Authorization: `Bearer ${apiKey}`, 'Content-Type': 'application/json' },
            body: JSON.stringify({
                from: remitente,
                to: [usuario.correo],
                subject: 'Código para restablecer tu contraseña de NextStop',
                text: `Tu código de recuperación es ${codigo}. Vence en 10 minutos. Si no solicitaste el cambio, ignora este correo.`,
            }),
            signal: AbortSignal.timeout(15000),
        });
        if (!envio.ok) {
            throw new Error(`Resend respondió ${envio.status}: ${await envio.text()}`);
        }
        return envio.json();
    };

    try {
        if (usuarioGmail && contrasenaAppGmail) {
            const transporte = nodemailer.createTransport({
                service: 'gmail',
                auth: { user: usuarioGmail, pass: contrasenaAppGmail },
                connectionTimeout: 15000,
                greetingTimeout: 15000,
                socketTimeout: 30000,
            });
            try {
                const envio = await transporte.sendMail({
                    from: `NextStop <${usuarioGmail}>`,
                    to: usuario.correo,
                    subject: 'Código para restablecer tu contraseña de NextStop',
                    text: `Tu código de recuperación es ${codigo}. Vence en 10 minutos. Si no solicitaste el cambio, ignora este correo.`,
                });
                marcarEnviado();
                console.log('[Recuperación NextStop] Gmail aceptó el mensaje:', envio.messageId);
            } catch (errorGmail) {
                console.error('[Recuperación NextStop] Gmail SMTP no disponible:', errorGmail.code || errorGmail.name, errorGmail.message);
                if (!apiKey || !remitente) throw errorGmail;
                const envio = await enviarConResend();
                marcarEnviado();
                console.log('[Recuperación NextStop] Resend aceptó el mensaje como respaldo:', envio.id);
            }
        } else if (apiKey && remitente) {
            const envio = await enviarConResend();
            marcarEnviado();
            console.log('[Recuperación NextStop] Resend aceptó el mensaje:', envio.id);
        } else if (process.env.NODE_ENV !== 'production') {
            console.log(`[Recuperación NextStop] Código de prueba: ${codigo} (vence en 10 minutos)`);
            marcarEnviado();
        } else {
            borrarIntento();
            return res.status(503).json({ error: 'Configura Gmail SMTP o Resend para enviar correos de recuperación.' });
        }
    } catch (error) {
        console.error('[Recuperación NextStop] Falló el envío de correo:', error.code || error.name, error.response || error.message);
        borrarIntento();
        return res.status(503).json({ error: 'No se pudo enviar el correo de recuperación. Revisa la conexión SMTP o la configuración de Resend.' });
    }
    return res.json({ mensaje: mensajeRecuperacion });
}

/** POST /auth/restablecer: valida el código temporal y actualiza el hash. */
async function restablecerContrasena(req, res) {
    const identificador = String(req.body.identificador ?? req.body.correo ?? '').trim().toLowerCase();
    const codigo = String(req.body.codigo ?? '').trim();
    const nueva = String(req.body.contrasena_nueva ?? '');
    if (!identificador || !/^\d{6}$/.test(codigo) || nueva.length < 6) {
        return res.status(400).json({ error: 'Revisa el correo, el código de 6 dígitos y la nueva contraseña (mínimo 6 caracteres)' });
    }
    const db = obtenerDB();
    const usuario = db.prepare(`
        SELECT usuario_id FROM usuario
        WHERE (lower(correo) = ? OR lower(nombre_usuario) = ?) AND esta_activo = 1
    `).get(identificador, identificador);
    if (!usuario) return res.status(400).json({ error: 'El código no es válido o venció. Solicita uno nuevo.' });
    const registro = db.prepare(`
        SELECT restablecimiento_id, codigo_hash, intentos
        FROM restablecimiento_contrasena
        WHERE usuario_id = ? AND usado_en IS NULL AND expira_en >= unixepoch()
        ORDER BY creado_en DESC LIMIT 1
    `).get(usuario.usuario_id);
    if (!registro || registro.intentos >= 5) {
        return res.status(400).json({ error: 'El código no es válido o venció. Solicita uno nuevo.' });
    }
    if (!(await bcrypt.compare(codigo, registro.codigo_hash))) {
        db.prepare('UPDATE restablecimiento_contrasena SET intentos = intentos + 1 WHERE restablecimiento_id = ?')
            .run(registro.restablecimiento_id);
        return res.status(400).json({ error: 'El código no es válido o venció. Solicita uno nuevo.' });
    }
    const hash = await bcrypt.hash(nueva, 10);
    db.exec('BEGIN;');
    try {
        db.prepare('UPDATE usuario SET hash_contrasena = ?, actualizado_en = unixepoch() WHERE usuario_id = ?')
            .run(hash, usuario.usuario_id);
        db.prepare('UPDATE restablecimiento_contrasena SET usado_en = unixepoch() WHERE usuario_id = ? AND usado_en IS NULL')
            .run(usuario.usuario_id);
        db.exec('COMMIT;');
    } catch (error) {
        db.exec('ROLLBACK;');
        throw error;
    }
    return res.json({ mensaje: 'Contraseña restablecida. Ya puedes iniciar sesión.' });
}

/** DELETE /auth/cuenta: borra la cuenta autenticada tras revalidar su contraseña. */
async function eliminarCuenta(req, res) {
    const contrasena = String(req.body.contrasena ?? '');
    if (!contrasena) return res.status(400).json({ error: 'Confirma tu contraseña para eliminar la cuenta' });
    const db = obtenerDB();
    const usuario = db.prepare(`SELECT usuario_id, rol, hash_contrasena FROM usuario WHERE usuario_id = ? AND esta_activo = 1`)
        .get(req.usuario.usuario_id);
    if (!usuario || !(await bcrypt.compare(contrasena, usuario.hash_contrasena))) {
        return res.status(401).json({ error: 'La contraseña no es correcta' });
    }
    if (usuario.rol === 'administrador') {
        const admins = db.prepare("SELECT COUNT(*) AS total FROM usuario WHERE rol = 'administrador' AND esta_activo = 1").get().total;
        if (admins <= 1) return res.status(409).json({ error: 'No puedes eliminar la única cuenta administradora' });
    }
    if (usuario.rol === 'chofer') {
        const unidadActiva = db.prepare(`
            SELECT numero_economico FROM unidad
            WHERE chofer_asignado_id = ? AND estado IN ('en_ruta', 'retrasada')
        `).get(usuario.usuario_id);
        if (unidadActiva) return res.status(409).json({ error: `Pon ${unidadActiva.numero_economico} fuera de servicio antes de eliminar la cuenta` });
    }

    db.exec('BEGIN;');
    try {
        db.prepare(`
            INSERT INTO bitacora (usuario_id, tabla_afectada, registro_id, accion, valor_anterior, valor_nuevo)
            VALUES (?, 'usuario', ?, 'eliminar', ?, NULL)
        `).run(usuario.usuario_id, usuario.usuario_id, JSON.stringify({ rol: usuario.rol }));
        db.prepare('DELETE FROM usuario WHERE usuario_id = ?').run(usuario.usuario_id);
        db.exec('COMMIT;');
    } catch (error) {
        db.exec('ROLLBACK;');
        throw error;
    }
    return res.status(204).end();
}

module.exports = { login, obtenerPerfil, registro, cambiarContrasena, solicitarRecuperacion, restablecerContrasena, eliminarCuenta };

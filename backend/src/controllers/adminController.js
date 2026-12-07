'use strict';

const bcrypt = require('bcryptjs');
const { obtenerDB } = require('../db/conexion');

// ─── USUARIOS ────────────────────────────────────────────────────────────────

// GET /admin/usuarios
function listarUsuarios(req, res) {
    const db = obtenerDB();
    const usuarios = db.prepare(`
        SELECT u.usuario_id, u.nombre_completo, u.correo, u.rol, u.esta_activo, u.creado_en,
               un.unidad_id AS unidad_asignada_id, un.numero_economico AS unidad_asignada
        FROM usuario u
        LEFT JOIN unidad un ON un.chofer_asignado_id = u.usuario_id
        ORDER BY u.rol, u.nombre_completo
    `).all();
    return res.json(usuarios);
}

// POST /admin/usuarios
async function crearUsuario(req, res) {
    const { nombre_completo, correo, contrasena, rol } = req.body;
    const rolesValidos = ['administrador', 'operador', 'chofer'];

    if (!nombre_completo || !correo || !contrasena || !rol) {
        return res.status(400).json({ error: 'nombre_completo, correo, contrasena y rol son requeridos' });
    }
    if (!rolesValidos.includes(rol)) {
        return res.status(422).json({ error: `Rol inválido. Valores: ${rolesValidos.join(', ')}` });
    }

    const db = obtenerDB();
    const hash = await bcrypt.hash(contrasena, 10);

    try {
        const resultado = db.prepare(`
            INSERT INTO usuario (nombre_completo, correo, hash_contrasena, rol)
            VALUES (?, ?, ?, ?)
        `).run(nombre_completo, correo, hash, rol);

        const usuario_id = Number(resultado.lastInsertRowid);

        db.prepare(`
            INSERT INTO bitacora (usuario_id, tabla_afectada, registro_id, accion, valor_anterior, valor_nuevo)
            VALUES (?, 'usuario', ?, 'crear', NULL, ?)
        `).run(req.usuario.usuario_id, usuario_id, JSON.stringify({ nombre_completo, correo, rol }));

        return res.status(201).json({ usuario_id, nombre_completo, correo, rol, esta_activo: 1 });
    } catch (err) {
        if ((err.message || '').includes('UNIQUE')) {
            return res.status(409).json({ error: 'El correo ya está registrado' });
        }
        throw err;
    }
}

// PATCH /admin/usuarios/:usuario_destino_id
function cambiarActivacion(req, res) {
    const { esta_activo } = req.body;
    if (esta_activo !== 0 && esta_activo !== 1) {
        return res.status(422).json({ error: 'esta_activo debe ser 0 o 1' });
    }

    const destino = Number(req.params.usuario_destino_id);
    if (destino === req.usuario.usuario_id) {
        return res.status(400).json({ error: 'No puedes desactivarte a ti mismo' });
    }

    const db = obtenerDB();
    const usuario = db.prepare('SELECT usuario_id, rol, esta_activo FROM usuario WHERE usuario_id = ?').get(destino);
    if (!usuario) return res.status(404).json({ error: 'Usuario no encontrado' });
    const dbUnidad = usuario.rol === 'chofer'
        ? db.prepare('SELECT unidad_id, estado FROM unidad WHERE chofer_asignado_id = ?').get(destino)
        : null;
    db.exec('BEGIN');
    try {
        if (esta_activo === 0 && dbUnidad && dbUnidad.estado !== 'fuera_de_servicio') {
            db.prepare("UPDATE unidad SET estado = 'fuera_de_servicio' WHERE unidad_id = ?").run(dbUnidad.unidad_id);
            db.prepare(`
                INSERT INTO bitacora (usuario_id, tabla_afectada, registro_id, accion, valor_anterior, valor_nuevo)
                VALUES (?, 'unidad', ?, 'cambiar_estado', ?, ?)
            `).run(req.usuario.usuario_id, dbUnidad.unidad_id,
                JSON.stringify({ estado: dbUnidad.estado }), JSON.stringify({ estado: 'fuera_de_servicio' }));
        }
        db.prepare('UPDATE usuario SET esta_activo = ? WHERE usuario_id = ?').run(esta_activo, destino);
        db.prepare(`
            INSERT INTO bitacora (usuario_id, tabla_afectada, registro_id, accion, valor_anterior, valor_nuevo)
            VALUES (?, 'usuario', ?, 'modificar', ?, ?)
        `).run(
            req.usuario.usuario_id,
            destino,
            JSON.stringify({ esta_activo: usuario.esta_activo }),
            JSON.stringify({ esta_activo }),
        );
        db.exec('COMMIT');
        return res.json({ usuario_id: destino, esta_activo });
    } catch (err) {
        db.exec('ROLLBACK');
        throw err;
    }
}

// ─── RUTAS ───────────────────────────────────────────────────────────────────

// POST /admin/rutas
function crearRuta(req, res) {
    const { clave, nombre, descripcion, paradas } = req.body;
    if (!clave || !nombre) {
        return res.status(400).json({ error: 'clave y nombre son requeridos' });
    }
    if (!Array.isArray(paradas) || paradas.length < 2 || paradas.some(p =>
        !p || !p.nombre?.trim() || p.latitud == null || p.longitud == null ||
        !Number.isFinite(Number(p.latitud)) || !Number.isFinite(Number(p.longitud)) ||
        Number(p.latitud) < -90 || Number(p.latitud) > 90 || Number(p.longitud) < -180 || Number(p.longitud) > 180
    )) {
        return res.status(422).json({ error: 'Agrega al menos dos paradas con nombre y coordenadas válidas' });
    }

    const db = obtenerDB();
    const distanciaMetros = (a, b) => {
        const rad = valor => valor * Math.PI / 180;
        const dLat = rad(b.latitud - a.latitud);
        const dLon = rad(b.longitud - a.longitud);
        const lat1 = rad(a.latitud);
        const lat2 = rad(b.latitud);
        const h = Math.sin(dLat / 2) ** 2 + Math.cos(lat1) * Math.cos(lat2) * Math.sin(dLon / 2) ** 2;
        return 6371000 * 2 * Math.atan2(Math.sqrt(h), Math.sqrt(1 - h));
    };
    db.exec('BEGIN');
    try {
        const resultado = db.prepare(`
            INSERT INTO ruta (clave, nombre, descripcion, es_simulada, esta_activa)
            VALUES (?, ?, ?, 1, 1)
        `).run(clave.trim().toUpperCase(), nombre.trim(), descripcion?.trim() || null);

        const ruta_id = Number(resultado.lastInsertRowid);
        const insertarParada = db.prepare(`
            INSERT INTO parada (ruta_id, orden, nombre, latitud, longitud, distancia_desde_inicio_metros)
            VALUES (?, ?, ?, ?, ?, ?)
        `);
        const insertarPunto = db.prepare(`
            INSERT INTO ruta_trazo (ruta_id, secuencia, latitud, longitud) VALUES (?, ?, ?, ?)
        `);
        let distancia = 0;
        let anterior = null;
        paradas.forEach((parada, index) => {
            const punto = { latitud: Number(parada.latitud), longitud: Number(parada.longitud) };
            if (anterior) distancia += distanciaMetros(anterior, punto);
            insertarParada.run(ruta_id, index + 1, parada.nombre.trim(), punto.latitud, punto.longitud, Math.round(distancia));
            insertarPunto.run(ruta_id, index + 1, punto.latitud, punto.longitud);
            anterior = punto;
        });

        db.prepare(`
            INSERT INTO bitacora (usuario_id, tabla_afectada, registro_id, accion, valor_anterior, valor_nuevo)
            VALUES (?, 'ruta', ?, 'crear', NULL, ?)
        `).run(req.usuario.usuario_id, ruta_id, JSON.stringify({ clave: clave.trim().toUpperCase(), nombre: nombre.trim(), paradas: paradas.length }));

        db.exec('COMMIT');
        return res.status(201).json({ ruta_id, clave: clave.trim().toUpperCase(), nombre: nombre.trim() });
    } catch (err) {
        db.exec('ROLLBACK');
        if ((err.message || '').includes('UNIQUE')) {
            return res.status(409).json({ error: 'La clave de ruta ya existe' });
        }
        throw err;
    }
}

// GET /admin/rutas — también incluye rutas inactivas para administrarlas.
function listarRutasAdmin(req, res) {
    const db = obtenerDB();
    const rutas = db.prepare(`
        SELECT r.ruta_id, r.clave, r.nombre, r.descripcion, r.esta_activa, r.es_simulada,
               (SELECT COUNT(*) FROM parada p WHERE p.ruta_id = r.ruta_id) AS total_paradas,
               (SELECT COUNT(*) FROM unidad u WHERE u.ruta_id = r.ruta_id) AS total_unidades
        FROM ruta r ORDER BY r.clave
    `).all();
    return res.json(rutas);
}

// PATCH /admin/rutas/:ruta_id/estado — baja lógica para conservar el historial.
function cambiarEstadoRuta(req, res) {
    const activa = req.body.esta_activa;
    const rutaId = Number(req.params.ruta_id);
    if (activa !== 0 && activa !== 1) return res.status(422).json({ error: 'esta_activa debe ser 0 o 1' });
    const db = obtenerDB();
    const ruta = db.prepare('SELECT ruta_id, clave, esta_activa FROM ruta WHERE ruta_id = ?').get(rutaId);
    if (!ruta) return res.status(404).json({ error: 'Ruta no encontrada' });
    if (activa === 0) {
        const unidadActiva = db.prepare(`
            SELECT numero_economico FROM unidad
            WHERE ruta_id = ? AND estado IN ('en_ruta', 'retrasada') LIMIT 1
        `).get(rutaId);
        if (unidadActiva) {
            return res.status(409).json({ error: `Pon ${unidadActiva.numero_economico} fuera de servicio antes de retirar la ruta` });
        }
    }
    db.exec('BEGIN');
    try {
        db.prepare('UPDATE ruta SET esta_activa = ? WHERE ruta_id = ?').run(activa, rutaId);
        db.prepare(`
            INSERT INTO bitacora (usuario_id, tabla_afectada, registro_id, accion, valor_anterior, valor_nuevo)
            VALUES (?, 'ruta', ?, 'modificar', ?, ?)
        `).run(req.usuario.usuario_id, rutaId,
            JSON.stringify({ esta_activa: ruta.esta_activa }), JSON.stringify({ esta_activa: activa }));
        db.exec('COMMIT');
        return res.json({ ruta_id: rutaId, esta_activa: activa });
    } catch (err) {
        db.exec('ROLLBACK');
        throw err;
    }
}

// POST /admin/rutas/:ruta_id/trazo  — body: array de { secuencia, latitud, longitud }
function agregarTrazo(req, res) {
    const puntos = req.body;
    if (!Array.isArray(puntos) || puntos.length === 0) {
        return res.status(400).json({ error: 'Se espera un arreglo de puntos' });
    }

    const db = obtenerDB();
    const stmt = db.prepare('INSERT INTO ruta_trazo (ruta_id, secuencia, latitud, longitud) VALUES (?, ?, ?, ?)');

    db.exec('BEGIN');
    try {
        for (const p of puntos) {
            stmt.run(req.params.ruta_id, p.secuencia, p.latitud, p.longitud);
        }
        db.exec('COMMIT');
        return res.status(201).json({ insertados: puntos.length });
    } catch (err) {
        db.exec('ROLLBACK');
        throw err;
    }
}

// POST /admin/rutas/:ruta_id/paradas
function agregarParada(req, res) {
    const { orden, nombre, latitud, longitud, distancia_desde_inicio_metros } = req.body;
    if (!orden || !nombre || latitud == null || longitud == null || distancia_desde_inicio_metros == null) {
        return res.status(400).json({ error: 'Todos los campos de la parada son requeridos' });
    }

    const db = obtenerDB();
    try {
        const resultado = db.prepare(`
            INSERT INTO parada (ruta_id, orden, nombre, latitud, longitud, distancia_desde_inicio_metros)
            VALUES (?, ?, ?, ?, ?, ?)
        `).run(req.params.ruta_id, orden, nombre, latitud, longitud, distancia_desde_inicio_metros);

        return res.status(201).json({ parada_id: Number(resultado.lastInsertRowid) });
    } catch (err) {
        if ((err.message || '').includes('UNIQUE')) {
            return res.status(409).json({ error: 'Ya existe una parada con ese orden en la ruta' });
        }
        throw err;
    }
}

// ─── UNIDADES ────────────────────────────────────────────────────────────────

// POST /admin/unidades
function crearUnidad(req, res) {
    const { numero_economico, ruta_id, chofer_asignado_id, es_simulada } = req.body;
    if (!numero_economico) return res.status(400).json({ error: 'numero_economico es requerido' });

    const db = obtenerDB();
    try {
        const resultado = db.prepare(`
            INSERT INTO unidad (numero_economico, ruta_id, chofer_asignado_id, es_simulada)
            VALUES (?, ?, ?, ?)
        `).run(numero_economico, ruta_id ?? null, chofer_asignado_id ?? null, es_simulada ?? 1);

        const unidad_id = Number(resultado.lastInsertRowid);

        db.prepare(`
            INSERT INTO bitacora (usuario_id, tabla_afectada, registro_id, accion, valor_anterior, valor_nuevo)
            VALUES (?, 'unidad', ?, 'crear', NULL, ?)
        `).run(req.usuario.usuario_id, unidad_id, JSON.stringify({ numero_economico, ruta_id }));

        return res.status(201).json({ unidad_id, numero_economico, estado: 'fuera_de_servicio' });
    } catch (err) {
        const msg = err.message || '';
        if (msg.includes('UNIQUE')) return res.status(409).json({ error: 'Número económico o chofer ya asignado' });
        if (msg.includes('EL_USUARIO_NO_ES_CHOFER_ACTIVO')) return res.status(422).json({ error: 'EL_USUARIO_NO_ES_CHOFER_ACTIVO' });
        throw err;
    }
}

// PATCH /admin/unidades/:unidad_id/chofer
function asignarChofer(req, res) {
    const { chofer_asignado_id } = req.body;
    const db = obtenerDB();

    try {
        db.prepare('UPDATE unidad SET chofer_asignado_id = ? WHERE unidad_id = ?')
            .run(chofer_asignado_id ?? null, req.params.unidad_id);

        db.prepare(`
            INSERT INTO bitacora (usuario_id, tabla_afectada, registro_id, accion, valor_anterior, valor_nuevo)
            VALUES (?, 'unidad', ?, 'modificar', NULL, ?)
        `).run(req.usuario.usuario_id, req.params.unidad_id, JSON.stringify({ chofer_asignado_id }));

        return res.json({ unidad_id: Number(req.params.unidad_id), chofer_asignado_id: chofer_asignado_id ?? null });
    } catch (err) {
        const msg = err.message || '';
        if (msg.includes('EL_USUARIO_NO_ES_CHOFER_ACTIVO')) return res.status(422).json({ error: 'EL_USUARIO_NO_ES_CHOFER_ACTIVO' });
        if (msg.includes('UNIQUE')) return res.status(409).json({ error: 'El chofer ya tiene otra unidad asignada' });
        throw err;
    }
}

// PATCH /admin/unidades/:unidad_id/ruta
function asignarRuta(req, res) {
    const { ruta_id } = req.body;
    const db = obtenerDB();

    db.prepare('UPDATE unidad SET ruta_id = ? WHERE unidad_id = ?').run(ruta_id ?? null, req.params.unidad_id);

    db.prepare(`
        INSERT INTO bitacora (usuario_id, tabla_afectada, registro_id, accion, valor_anterior, valor_nuevo)
        VALUES (?, 'unidad', ?, 'modificar', NULL, ?)
    `).run(req.usuario.usuario_id, req.params.unidad_id, JSON.stringify({ ruta_id }));

    return res.json({ unidad_id: Number(req.params.unidad_id), ruta_id: ruta_id ?? null });
}

// ─── PARÁMETROS ──────────────────────────────────────────────────────────────

// GET /admin/parametros
function listarParametros(req, res) {
    const db = obtenerDB();
    const params = db.prepare('SELECT clave, valor, descripcion FROM parametro ORDER BY clave').all();
    return res.json(params);
}

// PATCH /admin/parametros/:clave
function actualizarParametro(req, res) {
    const { valor } = req.body;
    if (valor == null) return res.status(400).json({ error: 'valor es requerido' });

    const valorNum = Number(valor);
    if (!Number.isInteger(valorNum) || valorNum <= 0) {
        return res.status(422).json({ error: 'El valor debe ser un entero positivo' });
    }

    const db = obtenerDB();
    const resultado = db.prepare('UPDATE parametro SET valor = ? WHERE clave = ?').run(String(valorNum), req.params.clave);

    if (resultado.changes === 0) return res.status(404).json({ error: 'Parámetro no encontrado' });

    db.prepare(`
        INSERT INTO bitacora (usuario_id, tabla_afectada, registro_id, accion, valor_anterior, valor_nuevo)
        VALUES (?, 'parametro', 0, 'modificar', NULL, ?)
    `).run(req.usuario.usuario_id, JSON.stringify({ clave: req.params.clave, valor: String(valorNum) }));

    return res.json({ clave: req.params.clave, valor: String(valorNum) });
}

// ─── BITÁCORA ────────────────────────────────────────────────────────────────

// GET /admin/bitacora?tabla_afectada=&registro_id=
function listarBitacora(req, res) {
    const { tabla_afectada, registro_id } = req.query;
    const db = obtenerDB();

    const filas = db.prepare(`
        SELECT
            b.bitacora_id, b.realizado_en,
            u.nombre_completo AS realizado_por, u.rol,
            b.tabla_afectada, b.registro_id,
            b.accion, b.valor_anterior, b.valor_nuevo
        FROM bitacora b
        LEFT JOIN usuario u ON u.usuario_id = b.usuario_id
        WHERE (? IS NULL OR b.tabla_afectada = ?)
          AND (? IS NULL OR b.registro_id = ?)
        ORDER BY b.realizado_en DESC, b.bitacora_id DESC
        LIMIT 200
    `).all(tabla_afectada ?? null, tabla_afectada ?? null, registro_id ?? null, registro_id ?? null);

    return res.json(filas);
}

// GET /admin/choferes  — solo usuarios con rol chofer y activos (para selects en el panel)
function listarChoferes(req, res) {
    const db = obtenerDB();
    const choferes = db.prepare(`
        SELECT u.usuario_id, u.nombre_completo, u.correo,
               un.unidad_id AS unidad_asignada_id, un.numero_economico AS unidad_asignada
        FROM usuario u
        LEFT JOIN unidad un ON un.chofer_asignado_id = u.usuario_id
        WHERE u.rol = 'chofer' AND u.esta_activo = 1
        ORDER BY u.nombre_completo
    `).all();
    return res.json(choferes);
}

module.exports = {
    listarUsuarios,
    crearUsuario,
    cambiarActivacion,
    crearRuta,
    listarRutasAdmin,
    cambiarEstadoRuta,
    agregarTrazo,
    agregarParada,
    crearUnidad,
    asignarChofer,
    asignarRuta,
    listarParametros,
    actualizarParametro,
    listarBitacora,
    listarChoferes,
};

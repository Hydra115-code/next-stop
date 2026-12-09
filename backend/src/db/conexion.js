'use strict';

const { DatabaseSync } = require('node:sqlite');
const path = require('node:path');
require('dotenv').config({ path: path.join(__dirname, '../../.env') });

const rutaDB = path.resolve(__dirname, '../../', process.env.DB_PATH || '../nextstop.db');

let instancia = null;

function obtenerDB() {
    if (instancia) return instancia;

    instancia = new DatabaseSync(rutaDB);
    try {

    // Pragmas recomendados por el esquema
    instancia.exec('PRAGMA busy_timeout = 5000;');
    instancia.exec('PRAGMA foreign_keys = ON;');
    instancia.exec('PRAGMA journal_mode = WAL;');

    // Actualiza bases locales previas sin borrar cuentas ni datos relacionados.
    const usuarioSchema = instancia.prepare(
        "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'usuario'"
    ).get();
    if (usuarioSchema && !usuarioSchema.sql.includes("'pasajero'")) {
        const triggers = instancia.prepare(
            "SELECT name, sql FROM sqlite_master WHERE type = 'trigger'"
        ).all();
        instancia.exec('PRAGMA foreign_keys = OFF;');
        try {
            instancia.exec('BEGIN;');
            for (const trigger of triggers) {
                const nombre = trigger.name.replaceAll('"', '""');
                instancia.exec(`DROP TRIGGER "${nombre}";`);
            }
            instancia.exec(`
                CREATE TABLE usuario_nueva (
                    usuario_id INTEGER PRIMARY KEY,
                    nombre_completo TEXT NOT NULL CHECK (length(trim(nombre_completo)) > 0),
                    correo TEXT NOT NULL UNIQUE COLLATE NOCASE CHECK (correo LIKE '%_@_%._%'),
                    hash_contrasena TEXT NOT NULL,
                    rol TEXT NOT NULL CHECK (rol IN ('administrador', 'operador', 'chofer', 'pasajero')),
                    esta_activo INTEGER NOT NULL DEFAULT 1 CHECK (esta_activo IN (0, 1)),
                    creado_en INTEGER NOT NULL DEFAULT (unixepoch()),
                    actualizado_en INTEGER NOT NULL DEFAULT (unixepoch())
                ) STRICT;
                INSERT INTO usuario_nueva
                    SELECT usuario_id, nombre_completo, correo, hash_contrasena, rol,
                           esta_activo, creado_en, actualizado_en
                    FROM usuario;
                DROP TABLE usuario;
                ALTER TABLE usuario_nueva RENAME TO usuario;
            `);
            for (const trigger of triggers) instancia.exec(trigger.sql);
            instancia.exec('COMMIT;');
        } catch (error) {
            instancia.exec('ROLLBACK;');
            instancia.close();
            instancia = null;
            throw error;
        } finally {
            instancia?.exec('PRAGMA foreign_keys = ON;');
        }
    }

    const tablaUsuarioExiste = instancia.prepare(
        "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'usuario'"
    ).get();
    if (tablaUsuarioExiste) {
        const columnasUsuario = instancia.prepare('PRAGMA table_info(usuario)').all();
        if (!columnasUsuario.some(columna => columna.name === 'nombre_usuario')) {
            instancia.exec('ALTER TABLE usuario ADD COLUMN nombre_usuario TEXT COLLATE NOCASE;');
        }
        if (!columnasUsuario.some(columna => columna.name === 'terminos_aceptados_en')) {
            instancia.exec('ALTER TABLE usuario ADD COLUMN terminos_aceptados_en TEXT;');
        }

        instancia.exec('BEGIN;');
        try {
            const usuarios = instancia.prepare(`
                SELECT usuario_id, correo, nombre_usuario FROM usuario ORDER BY usuario_id
            `).all();
            const usados = new Set(usuarios
                .filter(usuario => usuario.nombre_usuario)
                .map(usuario => usuario.nombre_usuario.toLowerCase()));
            const actualizarUsuario = instancia.prepare(
                'UPDATE usuario SET nombre_usuario = ? WHERE usuario_id = ?'
            );

            for (const usuario of usuarios) {
                if (usuario.nombre_usuario) continue;
                let base = usuario.correo.split('@')[0]
                    .toLowerCase()
                    .replace(/[^a-z0-9._]/g, '_')
                    .replace(/^[._]+|[._]+$/g, '');
                if (base.length < 3) base = `${base || 'usr'}_u`;
                base = base.slice(0, 30);
                let candidato = base;
                let sufijo = 1;
                while (usados.has(candidato.toLowerCase())) {
                    const final = `_${sufijo++}`;
                    candidato = `${base.slice(0, 30 - final.length)}${final}`;
                }
                actualizarUsuario.run(candidato, usuario.usuario_id);
                usados.add(candidato.toLowerCase());
            }

            instancia.exec(`
                CREATE UNIQUE INDEX IF NOT EXISTS indice_usuario_nombre_usuario
                ON usuario (nombre_usuario COLLATE NOCASE)
                WHERE nombre_usuario IS NOT NULL;
            `);
            instancia.exec('COMMIT;');
        } catch (error) {
            instancia.exec('ROLLBACK;');
            instancia.close();
            instancia = null;
            throw error;
        }
    }

    const columnasUnidad = instancia.prepare('PRAGMA table_info(unidad)').all();
    if (columnasUnidad.length) {
        if (!columnasUnidad.some(columna => columna.name === 'placa')) {
            instancia.exec('ALTER TABLE unidad ADD COLUMN placa TEXT COLLATE NOCASE;');
        }
        if (!columnasUnidad.some(columna => columna.name === 'numero_serie')) {
            instancia.exec('ALTER TABLE unidad ADD COLUMN numero_serie TEXT COLLATE NOCASE;');
        }
        const migrandoTurnos = !columnasUnidad.some(columna => columna.name === 'turno');
        if (migrandoTurnos) {
            instancia.exec("ALTER TABLE unidad ADD COLUMN turno TEXT CHECK (turno IS NULL OR turno IN ('matutino', 'vespertino'));");
            instancia.exec(`
                WITH unidades_ordenadas AS (
                    SELECT unidad_id, ROW_NUMBER() OVER (PARTITION BY ruta_id ORDER BY unidad_id) AS orden
                    FROM unidad
                    WHERE ruta_id IS NOT NULL AND chofer_asignado_id IS NOT NULL
                )
                UPDATE unidad
                SET turno = CASE
                    WHEN (SELECT orden FROM unidades_ordenadas WHERE unidades_ordenadas.unidad_id = unidad.unidad_id) = 1 THEN 'matutino'
                    WHEN (SELECT orden FROM unidades_ordenadas WHERE unidades_ordenadas.unidad_id = unidad.unidad_id) = 2 THEN 'vespertino'
                    ELSE NULL
                END
                WHERE unidad_id IN (SELECT unidad_id FROM unidades_ordenadas);
            `);
        }
        if (!columnasUnidad.some(columna => columna.name === 'hora_salida')) {
            instancia.exec("ALTER TABLE unidad ADD COLUMN hora_salida TEXT;");
            instancia.exec(`
                UPDATE unidad
                SET hora_salida = CASE turno
                    WHEN 'matutino' THEN '06:00'
                    WHEN 'vespertino' THEN '14:00'
                    ELSE NULL
                END
                WHERE hora_salida IS NULL;
            `);
        }
        instancia.exec(`
            CREATE UNIQUE INDEX IF NOT EXISTS indice_unidad_placa
            ON unidad (placa COLLATE NOCASE) WHERE placa IS NOT NULL AND trim(placa) <> '';
            CREATE UNIQUE INDEX IF NOT EXISTS indice_unidad_numero_serie
            ON unidad (numero_serie COLLATE NOCASE) WHERE numero_serie IS NOT NULL AND trim(numero_serie) <> '';
            DROP INDEX IF EXISTS indice_unidad_ruta_turno_chofer;
            CREATE UNIQUE INDEX IF NOT EXISTS indice_unidad_ruta_hora_salida
            ON unidad (ruta_id, hora_salida)
            WHERE ruta_id IS NOT NULL AND hora_salida IS NOT NULL AND chofer_asignado_id IS NOT NULL;
        `);
    }

    const tablaRutaExiste = instancia.prepare(
        "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'ruta'"
    ).get();
    if (tablaRutaExiste) {
        instancia.exec(`
            CREATE TRIGGER IF NOT EXISTS prevenir_nombre_ruta_duplicado_insert
            BEFORE INSERT ON ruta
            WHEN EXISTS (SELECT 1 FROM ruta WHERE lower(trim(nombre)) = lower(trim(NEW.nombre)))
            BEGIN
                SELECT RAISE(ABORT, 'RUTA_NOMBRE_DUPLICADO');
            END;
            CREATE TRIGGER IF NOT EXISTS prevenir_nombre_ruta_duplicado_update
            BEFORE UPDATE OF nombre ON ruta
            WHEN EXISTS (
                SELECT 1 FROM ruta
                WHERE lower(trim(nombre)) = lower(trim(NEW.nombre)) AND ruta_id <> OLD.ruta_id
            )
            BEGIN
                SELECT RAISE(ABORT, 'RUTA_NOMBRE_DUPLICADO');
            END;
        `);
    }

    instancia.exec(`
        CREATE TABLE IF NOT EXISTS restablecimiento_contrasena (
            restablecimiento_id INTEGER PRIMARY KEY,
            usuario_id INTEGER NOT NULL REFERENCES usuario (usuario_id) ON DELETE CASCADE,
            codigo_hash TEXT NOT NULL,
            expira_en INTEGER NOT NULL,
            intentos INTEGER NOT NULL DEFAULT 0 CHECK (intentos BETWEEN 0 AND 5),
            usado_en INTEGER,
            enviado_en INTEGER,
            creado_en INTEGER NOT NULL DEFAULT (unixepoch())
        ) STRICT;
        CREATE INDEX IF NOT EXISTS indice_restablecimiento_usuario
            ON restablecimiento_contrasena (usuario_id, creado_en DESC);
    `);
    const columnasRestablecimiento = instancia.prepare('PRAGMA table_info(restablecimiento_contrasena)').all();
    if (!columnasRestablecimiento.some(columna => columna.name === 'enviado_en')) {
        instancia.exec('ALTER TABLE restablecimiento_contrasena ADD COLUMN enviado_en INTEGER;');
    }

    return instancia;
    } catch (error) {
        // No dejes una conexión a medias en caché si una migración fue bloqueada.
        try { instancia?.close(); } catch {}
        instancia = null;
        throw error;
    }
}

module.exports = { obtenerDB };

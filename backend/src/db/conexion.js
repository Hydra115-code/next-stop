'use strict';

const { DatabaseSync } = require('node:sqlite');
const path = require('node:path');
require('dotenv').config({ path: path.join(__dirname, '../../.env') });

const rutaDB = path.resolve(__dirname, '../../', process.env.DB_PATH || '../nextstop.db');

let instancia = null;

function obtenerDB() {
    if (instancia) return instancia;

    instancia = new DatabaseSync(rutaDB);

    // Pragmas recomendados por el esquema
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

    return instancia;
}

module.exports = { obtenerDB };

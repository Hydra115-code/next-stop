'use strict';

const { obtenerDB } = require('../src/db/conexion');

const db = obtenerDB();
const unidades = db.prepare(`
    SELECT unidad.unidad_id, unidad.ruta_id
    FROM unidad
    JOIN ruta ON ruta.ruta_id = unidad.ruta_id
    WHERE unidad.es_simulada = 1
      AND ruta.esta_activa = 1
      AND unidad.estado IN ('en_ruta', 'retrasada')
`).all();

const obtenerUltimaPosicion = db.prepare(`
    SELECT latitud, longitud, capturada_en, velocidad_kmh
    FROM posicion
    WHERE unidad_id = ? AND es_simulada = 1
    ORDER BY capturada_en DESC
    LIMIT 1
`);
const obtenerInicioRuta = db.prepare(`
    SELECT latitud, longitud
    FROM ruta_trazo
    WHERE ruta_id = ?
    ORDER BY secuencia
    LIMIT 1
`);
const agregarPosicion = db.prepare(`
    INSERT INTO posicion (
        unidad_id, latitud, longitud, capturada_en,
        velocidad_kmh, es_simulada, enviada_por_usuario_id
    ) VALUES (?, ?, ?, ?, ?, 1, NULL)
`);

const ahora = Math.floor(Date.now() / 1000);
let actualizadas = 0;

db.exec('BEGIN IMMEDIATE;');
try {
    for (const { unidad_id: unidadId, ruta_id: rutaId } of unidades) {
        const ultima = obtenerUltimaPosicion.get(unidadId);
        if (!ultima || ahora - ultima.capturada_en <= 600) continue;

        const inicio = obtenerInicioRuta.get(rutaId);
        if (!inicio) continue;

        // Cada sesión de desarrollo reinicia las demos antiguas al inicio de ruta.
        // La siguiente posición se moverá gradualmente por el trazo cada 15 s.
        const capturadaEn = Math.max(ahora - 120, ultima.capturada_en + 1);
        agregarPosicion.run(
            unidadId,
            inicio.latitud,
            inicio.longitud,
            capturadaEn,
            18,
        );
        actualizadas += 1;
    }
    db.exec('COMMIT;');
} catch (error) {
    db.exec('ROLLBACK;');
    throw error;
} finally {
    db.close();
}

console.log(`Posiciones de demostración actualizadas: ${actualizadas}`);

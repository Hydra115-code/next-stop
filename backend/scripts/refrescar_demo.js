'use strict';

const { obtenerDB } = require('../src/db/conexion');

const db = obtenerDB();
const unidades = db.prepare(`
    SELECT unidad.unidad_id
    FROM unidad
    JOIN ruta ON ruta.ruta_id = unidad.ruta_id
    WHERE unidad.es_simulada = 1
      AND ruta.esta_activa = 1
      AND unidad.estado IN ('en_ruta', 'retrasada')
      AND EXISTS (
          SELECT 1 FROM posicion
          WHERE posicion.unidad_id = unidad.unidad_id
            AND posicion.es_simulada = 1
      )
`).all();

const obtenerUltimaPosicion = db.prepare(`
    SELECT latitud, longitud, capturada_en, velocidad_kmh
    FROM posicion
    WHERE unidad_id = ? AND es_simulada = 1
    ORDER BY capturada_en DESC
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
    for (const { unidad_id: unidadId } of unidades) {
        const ultima = obtenerUltimaPosicion.get(unidadId);
        if (!ultima || ahora - ultima.capturada_en <= 600) continue;

        // Conserva la coordenada simulada y respeta el retraso público de 2 min.
        const capturadaEn = Math.max(ahora - 120, ultima.capturada_en + 1);
        agregarPosicion.run(
            unidadId,
            ultima.latitud,
            ultima.longitud,
            capturadaEn,
            ultima.velocidad_kmh,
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

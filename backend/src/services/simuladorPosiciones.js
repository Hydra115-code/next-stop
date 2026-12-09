'use strict';

const { obtenerDB } = require('../db/conexion');

function actualizarPosicionesSimuladas() {
    const db = obtenerDB();
    const ahora = Math.floor(Date.now() / 1000);
    const unidades = db.prepare(`
        SELECT unidad.unidad_id, unidad.ruta_id
        FROM unidad
        JOIN ruta ON ruta.ruta_id = unidad.ruta_id AND ruta.esta_activa = 1
        WHERE unidad.es_simulada = 1
          AND unidad.estado IN ('en_ruta', 'retrasada')
          AND NOT EXISTS (
              SELECT 1 FROM posicion real
              WHERE real.unidad_id = unidad.unidad_id
                AND real.es_simulada = 0
                AND real.capturada_en >= ?
          )
    `).all(ahora - 600);

    const posiciones = db.prepare(`
        SELECT latitud, longitud, capturada_en
        FROM posicion
        WHERE unidad_id = ?
        ORDER BY capturada_en DESC
        LIMIT 1
    `);
    const trazoRuta = db.prepare(`
        SELECT latitud, longitud
        FROM ruta_trazo
        WHERE ruta_id = ?
        ORDER BY secuencia
    `);
    const insertar = db.prepare(`
        INSERT INTO posicion (
            unidad_id, latitud, longitud, capturada_en,
            velocidad_kmh, es_simulada, enviada_por_usuario_id
        ) VALUES (?, ?, ?, ?, 18, 1, NULL)
    `);

    let actualizadas = 0;
    db.exec('BEGIN IMMEDIATE;');
    try {
        for (const unidad of unidades) {
            const puntos = trazoRuta.all(unidad.ruta_id);
            if (puntos.length === 0) continue;

            const ultima = posiciones.get(unidad.unidad_id);
            let siguiente = 0;
            if (ultima) {
                let indiceCercano = 0;
                let distanciaMenor = Number.POSITIVE_INFINITY;
                puntos.forEach((punto, indice) => {
                    const dLat = punto.latitud - ultima.latitud;
                    const dLon = punto.longitud - ultima.longitud;
                    const distancia = dLat * dLat + dLon * dLon;
                    if (distancia < distanciaMenor) {
                        distanciaMenor = distancia;
                        indiceCercano = indice;
                    }
                });
                siguiente = (indiceCercano + 1) % puntos.length;
            }

            const punto = puntos[siguiente];
            insertar.run(unidad.unidad_id, punto.latitud, punto.longitud, ahora);
            actualizadas += 1;
        }
        db.exec('COMMIT;');
    } catch (error) {
        db.exec('ROLLBACK;');
        throw error;
    }
    return actualizadas;
}

function iniciarSimuladorPosiciones(intervaloMs = 15000) {
    const temporizador = setInterval(() => {
        try {
            actualizarPosicionesSimuladas();
        } catch (error) {
            if (/database is locked|database table is locked/i.test(error.message || '')) {
                console.warn('[Simulador de posiciones] Base ocupada; se omitió este ciclo.');
                return;
            }
            console.error('[Simulador de posiciones]', error.message);
        }
    }, intervaloMs);
    temporizador.unref();
    return temporizador;
}

module.exports = { actualizarPosicionesSimuladas, iniciarSimuladorPosiciones };

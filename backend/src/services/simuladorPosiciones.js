'use strict';

const { obtenerDB } = require('../db/conexion');

const VELOCIDAD_SIMULADA_KMH = 18;
const MAX_SEGUNDOS_POR_CICLO = 15;

function radianes(grados) {
    return grados * Math.PI / 180;
}

function distanciaMetros(a, b) {
    const dLat = radianes(b.latitud - a.latitud);
    const dLon = radianes(b.longitud - a.longitud);
    const lat1 = radianes(a.latitud);
    const lat2 = radianes(b.latitud);
    const h = Math.sin(dLat / 2) ** 2 + Math.cos(lat1) * Math.cos(lat2) * Math.sin(dLon / 2) ** 2;
    return 6371000 * 2 * Math.atan2(Math.sqrt(h), Math.sqrt(1 - h));
}

function acumularDistancias(puntos) {
    const acumuladas = [0];
    for (let i = 1; i < puntos.length; i++) {
        acumuladas[i] = acumuladas[i - 1] + distanciaMetros(puntos[i - 1], puntos[i]);
    }
    return acumuladas;
}

function proyectarEnRuta(puntos, acumuladas, posicion) {
    if (puntos.length < 2) return { progreso: 0, distanciaLateral: 0 };

    let mejor = { progreso: 0, distanciaLateral: Number.POSITIVE_INFINITY };
    for (let i = 0; i < puntos.length - 1; i++) {
        const a = puntos[i];
        const b = puntos[i + 1];
        const latitudMedia = radianes((a.latitud + b.latitud + posicion.latitud) / 3);
        const escalaLongitud = 111320 * Math.cos(latitudMedia);
        const ax = a.longitud * escalaLongitud;
        const ay = a.latitud * 110540;
        const bx = b.longitud * escalaLongitud;
        const by = b.latitud * 110540;
        const px = posicion.longitud * escalaLongitud;
        const py = posicion.latitud * 110540;
        const dx = bx - ax;
        const dy = by - ay;
        const largoCuadrado = dx * dx + dy * dy;
        const t = largoCuadrado === 0
            ? 0
            : Math.max(0, Math.min(1, ((px - ax) * dx + (py - ay) * dy) / largoCuadrado));
        const distancia = Math.hypot(px - (ax + t * dx), py - (ay + t * dy));
        if (distancia < mejor.distanciaLateral) {
            mejor = {
                progreso: acumuladas[i] + t * (acumuladas[i + 1] - acumuladas[i]),
                distanciaLateral: distancia,
            };
        }
    }
    return mejor;
}

function puntoEnProgreso(puntos, acumuladas, progreso) {
    if (puntos.length === 1) return puntos[0];
    const total = acumuladas[acumuladas.length - 1];
    const limitado = Math.max(0, Math.min(total, progreso));
    for (let i = 0; i < puntos.length - 1; i++) {
        const largo = acumuladas[i + 1] - acumuladas[i];
        if (limitado <= acumuladas[i + 1] || i === puntos.length - 2) {
            const t = largo === 0 ? 0 : (limitado - acumuladas[i]) / largo;
            return {
                latitud: puntos[i].latitud + (puntos[i + 1].latitud - puntos[i].latitud) * t,
                longitud: puntos[i].longitud + (puntos[i + 1].longitud - puntos[i].longitud) * t,
            };
        }
    }
    return puntos[puntos.length - 1];
}

function actualizarPosicionesSimuladas() {
    const db = obtenerDB();
    const ahora = Math.floor(Date.now() / 1000);
    const unidades = db.prepare(`
        SELECT unidad.unidad_id, unidad.ruta_id, unidad.estado_actualizado_en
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
        SELECT latitud, longitud, capturada_en, velocidad_kmh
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
        ) VALUES (?, ?, ?, ?, ?, 1, NULL)
    `);

    let actualizadas = 0;
    db.exec('BEGIN IMMEDIATE;');
    try {
        for (const unidad of unidades) {
            const puntos = trazoRuta.all(unidad.ruta_id);
            if (puntos.length === 0) continue;

            const ultima = posiciones.get(unidad.unidad_id);
            const acumuladas = acumularDistancias(puntos);
            let posicionNueva;
            let velocidad = VELOCIDAD_SIMULADA_KMH;

            // Una nueva salida comienza en la primera parada, aunque haya quedado
            // una coordenada final del turno anterior en la base.
            if (!ultima || Number(unidad.estado_actualizado_en) > Number(ultima.capturada_en)) {
                posicionNueva = puntos[0];
            } else {
                velocidad = Number(ultima.velocidad_kmh) > 0
                    ? Number(ultima.velocidad_kmh)
                    : VELOCIDAD_SIMULADA_KMH;
                const proyeccion = proyectarEnRuta(puntos, acumuladas, ultima);
                const distanciaTotal = acumuladas[acumuladas.length - 1];
                const estaFueraDeRuta = proyeccion.distanciaLateral > 300;
                if (estaFueraDeRuta) {
                    posicionNueva = puntos[0];
                } else {
                    const segundos = Math.max(1, Math.min(
                        MAX_SEGUNDOS_POR_CICLO,
                        ahora - Number(ultima.capturada_en),
                    ));
                    const avance = velocidad * 1000 / 3600 * segundos;
                    const siguienteProgreso = proyeccion.progreso + avance;
                    // Las unidades simuladas representan un servicio continuo:
                    // al llegar a la terminal comienzan una nueva vuelta desde
                    // la primera parada para que no queden congeladas al final.
                    const progreso = siguienteProgreso >= distanciaTotal
                        ? 0
                        : siguienteProgreso;
                    posicionNueva = puntoEnProgreso(puntos, acumuladas, progreso);
                }
            }

            insertar.run(
                unidad.unidad_id,
                posicionNueva.latitud,
                posicionNueva.longitud,
                ahora,
                velocidad,
            );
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

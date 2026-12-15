'use strict';

const { obtenerDB } = require('../db/conexion');

// GET /rutas
function listarRutas(req, res) {
    const db = obtenerDB();
    const rutas = db.prepare(`
        SELECT
            r.ruta_id,
            r.clave,
            r.nombre,
            r.descripcion,
            r.es_simulada,
            (SELECT COUNT(*) FROM vista_unidad_publica v
              WHERE v.ruta_id = r.ruta_id
                AND v.estado IN ('en_ruta', 'retrasada')) AS unidades_en_servicio
        FROM ruta r
        WHERE r.esta_activa = 1
        ORDER BY r.clave
    `).all();

    return res.json(rutas);
}

// GET /rutas/:ruta_id
function obtenerRuta(req, res) {
    const db = obtenerDB();
    const ruta = db.prepare(`
        SELECT ruta_id, clave, nombre, descripcion, es_simulada
        FROM ruta
        WHERE ruta_id = ? AND esta_activa = 1
    `).get(req.params.ruta_id);

    if (!ruta) return res.status(404).json({ error: 'Ruta no encontrada' });
    return res.json(ruta);
}

// GET /rutas/:ruta_id/trazo
function obtenerTrazo(req, res) {
    const db = obtenerDB();

    const ruta = db.prepare('SELECT ruta_id FROM ruta WHERE ruta_id = ? AND esta_activa = 1').get(req.params.ruta_id);
    if (!ruta) return res.status(404).json({ error: 'Ruta no encontrada' });

    const puntos = db.prepare(`
        SELECT secuencia, latitud, longitud
        FROM ruta_trazo
        WHERE ruta_id = ?
        ORDER BY secuencia
    `).all(req.params.ruta_id);

    return res.json(puntos);
}

// GET /rutas/:ruta_id/paradas
function listarParadas(req, res) {
    const db = obtenerDB();

    const ruta = db.prepare('SELECT ruta_id FROM ruta WHERE ruta_id = ? AND esta_activa = 1').get(req.params.ruta_id);
    if (!ruta) return res.status(404).json({ error: 'Ruta no encontrada' });

    const paradas = db.prepare(`
        SELECT parada_id, orden, nombre, latitud, longitud, distancia_desde_inicio_metros
        FROM parada
        WHERE ruta_id = ?
        ORDER BY orden
    `).all(req.params.ruta_id);

    return res.json(paradas);
}

// GET /rutas/:ruta_id/unidades
function listarUnidadesDeRuta(req, res) {
    const db = obtenerDB();

    const ruta = db.prepare('SELECT ruta_id FROM ruta WHERE ruta_id = ? AND esta_activa = 1').get(req.params.ruta_id);
    if (!ruta) return res.status(404).json({ error: 'Ruta no encontrada' });

    const unidades = db.prepare(`
        SELECT
            unidad_id, numero_economico, estado, estado_actualizado_en, es_simulada,
            latitud, longitud,
            posicion_capturada_en, posicion_antiguedad_segundos, posicion_esta_desactualizada
        FROM vista_unidad_publica
        WHERE ruta_id = ?
        ORDER BY numero_economico
    `).all(req.params.ruta_id);

    return res.json(unidades);
}

// GET /unidades/:unidad_id
function obtenerUnidad(req, res) {
    const db = obtenerDB();
    const unidad = db.prepare(`
        SELECT
            unidad_id, numero_economico, estado, estado_actualizado_en, es_simulada,
            ruta_id, ruta_clave, ruta_nombre,
            latitud, longitud,
            posicion_capturada_en, posicion_antiguedad_segundos, posicion_esta_desactualizada
        FROM vista_unidad_publica
        WHERE unidad_id = ?
    `).get(req.params.unidad_id);

    if (!unidad) return res.status(404).json({ error: 'Unidad no encontrada o sin ruta activa' });
    return res.json(unidad);
}

// GET /unidades/:unidad_id/eta?parada_id=X
function estimarLlegada(req, res) {
    const { unidad_id } = req.params;
    const { parada_id } = req.query;

    if (!parada_id) {
        return res.status(400).json({ error: 'Se requiere parada_id como query param' });
    }

    const db = obtenerDB();

    const unidad = db.prepare(`
        SELECT unidad_id, ruta_id, estado, latitud, longitud, posicion_esta_desactualizada
        FROM vista_unidad_publica
        WHERE unidad_id = ?
    `).get(unidad_id);

    if (!unidad) return res.status(404).json({ error: 'Unidad no encontrada' });

    const paradas = db.prepare(`
        SELECT parada_id, orden, nombre, latitud, longitud, distancia_desde_inicio_metros
        FROM parada
        WHERE ruta_id = ?
        ORDER BY orden
    `).all(unidad.ruta_id);
    const destinoIndex = paradas.findIndex(p => Number(p.parada_id) === Number(parada_id));
    const paradaDestino = destinoIndex < 0 ? null : paradas[destinoIndex];

    if (!paradaDestino) return res.status(404).json({ error: 'Parada no encontrada en la ruta de esta unidad' });

    // Determinar disponibilidad
    if (unidad.latitud == null || unidad.longitud == null) {
        return res.json({ unidad_id: Number(unidad_id), parada_id: Number(parada_id), disponibilidad: 'sin_posicion', minutos_estimados: null });
    }
    if (unidad.posicion_esta_desactualizada) {
        return res.json({ unidad_id: Number(unidad_id), parada_id: Number(parada_id), disponibilidad: 'posicion_desactualizada', minutos_estimados: null });
    }
    if (!['en_ruta', 'retrasada'].includes(unidad.estado)) {
        return res.json({ unidad_id: Number(unidad_id), parada_id: Number(parada_id), disponibilidad: 'unidad_sin_servicio', minutos_estimados: null });
    }

    const rad = value => value * Math.PI / 180;
    const distanciaMetros = (a, b) => {
        const dLat = rad(b.latitud - a.latitud);
        const dLon = rad(b.longitud - a.longitud);
        const lat1 = rad(a.latitud);
        const lat2 = rad(b.latitud);
        const h = Math.sin(dLat / 2) ** 2 + Math.cos(lat1) * Math.cos(lat2) * Math.sin(dLon / 2) ** 2;
        return 6371000 * 2 * Math.atan2(Math.sqrt(h), Math.sqrt(1 - h));
    };
    const posicion = { latitud: Number(unidad.latitud), longitud: Number(unidad.longitud) };
    const trazo = db.prepare(`
        SELECT latitud, longitud
        FROM ruta_trazo
        WHERE ruta_id = ?
        ORDER BY secuencia
    `).all(unidad.ruta_id).map(punto => ({
        latitud: Number(punto.latitud),
        longitud: Number(punto.longitud),
    }));
    // Usa la misma geometría que mueve el simulador; así una curva del trazo
    // no puede hacer que la ETA se adelante a una parada.
    const puntosRuta = trazo.length >= 2 ? trazo : paradas;
    const acumuladas = [0];
    for (let i = 1; i < puntosRuta.length; i++) {
        acumuladas[i] = acumuladas[i - 1] + distanciaMetros(puntosRuta[i - 1], puntosRuta[i]);
    }
    const proyectar = punto => {
        if (puntosRuta.length < 2) return { progreso: 0, error: distanciaMetros(punto, puntosRuta[0]) };
        let mejor = { progreso: 0, error: Number.POSITIVE_INFINITY };
        for (let i = 0; i < puntosRuta.length - 1; i++) {
            const a = puntosRuta[i];
            const b = puntosRuta[i + 1];
            const latitudMedia = rad((a.latitud + b.latitud + punto.latitud) / 3);
            const metrosLongitud = 111320 * Math.cos(latitudMedia);
            const ax = a.longitud * metrosLongitud;
            const ay = a.latitud * 110540;
            const bx = b.longitud * metrosLongitud;
            const by = b.latitud * 110540;
            const px = punto.longitud * metrosLongitud;
            const py = punto.latitud * 110540;
            const dx = bx - ax;
            const dy = by - ay;
            const largoCuadrado = dx * dx + dy * dy;
            const t = largoCuadrado === 0
                ? 0
                : Math.max(0, Math.min(1, ((px - ax) * dx + (py - ay) * dy) / largoCuadrado));
            const error = Math.hypot(px - (ax + t * dx), py - (ay + t * dy));
            if (error < mejor.error) {
                mejor = {
                    progreso: acumuladas[i] + t * (acumuladas[i + 1] - acumuladas[i]),
                    error,
                };
            }
        }
        return mejor;
    };
    const progresoMetros = proyectar(posicion).progreso;
    const progresoParadas = paradas.map(parada => proyectar({
        latitud: Number(parada.latitud),
        longitud: Number(parada.longitud),
    }).progreso);

    let paradaMasCercanaIndex = 0;
    let distanciaParadaMasCercana = Number.POSITIVE_INFINITY;
    for (let i = 0; i < paradas.length; i++) {
        const distancia = distanciaMetros(posicion, paradas[i]);
        if (distancia < distanciaParadaMasCercana) {
            distanciaParadaMasCercana = distancia;
            paradaMasCercanaIndex = i;
        }
    }

    const distanciaRestante = progresoParadas[destinoIndex] - progresoMetros;
    // Solo una parada puede ser "ahora": la parada físicamente más cercana.
    if (paradaMasCercanaIndex === destinoIndex &&
        distanciaParadaMasCercana <= 50 && Math.abs(distanciaRestante) <= 50) {
        return res.json({
            unidad_id: Number(unidad_id),
            parada_id: Number(parada_id),
            parada_nombre: paradaDestino.nombre,
            disponibilidad: 'disponible',
            distancia_restante_metros: 0,
            minutos_estimados: 0,
        });
    }

    if (distanciaRestante <= 0) {
        return res.json({ unidad_id: Number(unidad_id), parada_id: Number(parada_id), disponibilidad: 'parada_ya_pasada', minutos_estimados: null });
    }

    const velocidadParam = db.prepare("SELECT CAST(valor AS REAL) AS v FROM parametro WHERE clave = 'velocidad_promedio_kmh'").get();
    const kmh = velocidadParam ? velocidadParam.v : 20;
    const minutos = Math.max(1, Math.ceil(distanciaRestante / (kmh * 1000.0 / 60)));

    return res.json({
        unidad_id: Number(unidad_id),
        parada_id: Number(parada_id),
        parada_nombre: paradaDestino.nombre,
        disponibilidad: 'disponible',
        distancia_restante_metros: distanciaRestante,
        minutos_estimados: minutos,
    });
}

// GET /rutas/:ruta_id/avisos
function listarAvisosDeRuta(req, res) {
    const db = obtenerDB();

    const ruta = db.prepare('SELECT ruta_id FROM ruta WHERE ruta_id = ? AND esta_activa = 1').get(req.params.ruta_id);
    if (!ruta) return res.status(404).json({ error: 'Ruta no encontrada' });

    const avisos = db.prepare(`
        SELECT aviso_id, tipo, titulo, mensaje, ruta_id, unidad_id, vigente_desde, vigente_hasta
        FROM vista_aviso_vigente
        WHERE (ruta_id IS NULL AND unidad_id IS NULL)
           OR ruta_id = ?
           OR unidad_id IN (SELECT unidad_id FROM unidad WHERE ruta_id = ?)
        ORDER BY vigente_desde DESC
    `).all(req.params.ruta_id, req.params.ruta_id);

    return res.json(avisos);
}

// GET /avisos  — generales vigentes
function listarAvisosGenerales(req, res) {
    const db = obtenerDB();
    const avisos = db.prepare(`
        SELECT aviso_id, tipo, titulo, mensaje, ruta_id, unidad_id, vigente_desde, vigente_hasta
        FROM vista_aviso_vigente
        ORDER BY vigente_desde DESC
    `).all();
    return res.json(avisos);
}

module.exports = {
    listarRutas,
    obtenerRuta,
    obtenerTrazo,
    listarParadas,
    listarUnidadesDeRuta,
    obtenerUnidad,
    estimarLlegada,
    listarAvisosDeRuta,
    listarAvisosGenerales,
};

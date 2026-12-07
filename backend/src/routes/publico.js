'use strict';

const { Router } = require('express');
const c = require('../controllers/publicoController');

const router = Router();

router.get('/rutas',                           c.listarRutas);
router.get('/rutas/:ruta_id',                  c.obtenerRuta);
router.get('/rutas/:ruta_id/trazo',            c.obtenerTrazo);
router.get('/rutas/:ruta_id/paradas',          c.listarParadas);
router.get('/rutas/:ruta_id/unidades',         c.listarUnidadesDeRuta);
router.get('/rutas/:ruta_id/avisos',           c.listarAvisosDeRuta);
router.get('/unidades/:unidad_id',             c.obtenerUnidad);
router.get('/unidades/:unidad_id/eta',         c.estimarLlegada);
router.get('/avisos',                          c.listarAvisosGenerales);

module.exports = router;

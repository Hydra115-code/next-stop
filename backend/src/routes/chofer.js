'use strict';

const { Router } = require('express');
const { autenticar, soloRoles } = require('../middleware/autenticar');
const c = require('../controllers/choferController');

const router = Router();

router.use(autenticar, soloRoles('chofer'));

router.get('/unidad',         c.obtenerMiUnidad);
router.post('/posiciones',    c.enviarPosicion);
router.patch('/unidad/estado', c.cambiarEstado);

module.exports = router;

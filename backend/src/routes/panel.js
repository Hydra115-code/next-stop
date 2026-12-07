'use strict';

const { Router } = require('express');
const { autenticar, soloRoles } = require('../middleware/autenticar');
const c = require('../controllers/panelController');

const router = Router();

router.use(autenticar, soloRoles('administrador', 'operador'));

// Unidades
router.get('/unidades',                             c.listarUnidades);
router.get('/choferes',                             c.listarChoferes);
router.patch('/unidades/:unidad_id/chofer',         c.asignarChofer);
router.patch('/unidades/:unidad_id/estado',         c.cambiarEstadoUnidad);

// Avisos
router.get('/avisos',                               c.listarAvisos);
router.post('/avisos',                              c.crearAviso);
router.patch('/avisos/:aviso_id/publicacion',       c.cambiarPublicacion);
router.delete('/avisos/:aviso_id',                  c.eliminarAviso);

module.exports = router;

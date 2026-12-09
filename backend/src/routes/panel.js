'use strict';

const { Router } = require('express');
const { autenticar, soloRoles } = require('../middleware/autenticar');
const c = require('../controllers/panelController');

const router = Router();

router.use(autenticar, soloRoles('administrador', 'operador'));

// Unidades
router.get('/unidades',                             c.listarUnidades);

// Avisos
router.get('/avisos',                               c.listarAvisos);
router.post('/avisos',                              c.crearAviso);
router.patch('/avisos/:aviso_id/publicacion',       c.cambiarPublicacion);
router.delete('/avisos/:aviso_id',                  c.eliminarAviso);

module.exports = router;

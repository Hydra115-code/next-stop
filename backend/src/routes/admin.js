'use strict';

const { Router } = require('express');
const { autenticar, soloRoles } = require('../middleware/autenticar');
const c = require('../controllers/adminController');

const router = Router();

router.use(autenticar, soloRoles('administrador'));

// Usuarios
router.get('/usuarios',                                      c.listarUsuarios);
router.post('/usuarios',                                     c.crearUsuario);
router.patch('/usuarios/:usuario_destino_id',                c.cambiarActivacion);
router.get('/choferes',                                      c.listarChoferes);

// Rutas
router.get('/rutas',                                         c.listarRutasAdmin);
router.post('/rutas',                                        c.crearRuta);
router.patch('/rutas/:ruta_id/estado',                       c.cambiarEstadoRuta);
router.post('/rutas/:ruta_id/trazo',                         c.agregarTrazo);
router.post('/rutas/:ruta_id/paradas',                       c.agregarParada);

// Unidades
router.post('/unidades',                                     c.crearUnidad);
router.patch('/unidades/:unidad_id/chofer',                  c.asignarChofer);
router.patch('/unidades/:unidad_id/ruta',                    c.asignarRuta);

// Parámetros
router.get('/parametros',                                    c.listarParametros);
router.patch('/parametros/:clave',                           c.actualizarParametro);

// Bitácora
router.get('/bitacora',                                      c.listarBitacora);

module.exports = router;

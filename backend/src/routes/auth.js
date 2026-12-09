'use strict';

const { Router } = require('express');
const { login, obtenerPerfil, registro, cambiarContrasena, solicitarRecuperacion, restablecerContrasena, eliminarCuenta } = require('../controllers/authController');
const { autenticar } = require('../middleware/autenticar');

const router = Router();

router.post('/login',    login);
router.get('/perfil',    autenticar, obtenerPerfil);
router.post('/registro', registro);
router.post('/recuperar', solicitarRecuperacion);
router.post('/restablecer', restablecerContrasena);
router.patch('/contrasena', autenticar, cambiarContrasena);
router.delete('/cuenta', autenticar, eliminarCuenta);

module.exports = router;

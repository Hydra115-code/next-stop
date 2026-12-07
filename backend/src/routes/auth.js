'use strict';

const { Router } = require('express');
const { login, registro, cambiarContrasena } = require('../controllers/authController');
const { autenticar } = require('../middleware/autenticar');

const router = Router();

router.post('/login',    login);
router.post('/registro', registro);
router.patch('/contrasena', autenticar, cambiarContrasena);

module.exports = router;

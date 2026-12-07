'use strict';

const jwt = require('jsonwebtoken');

/**
 * Middleware que verifica el JWT en la cabecera Authorization.
 * Adjunta req.usuario = { usuario_id, rol, unidad_asignada_id }
 */
function autenticar(req, res, next) {
    const cabecera = req.headers['authorization'];
    if (!cabecera || !cabecera.startsWith('Bearer ')) {
        return res.status(401).json({ error: 'Token requerido' });
    }

    const token = cabecera.slice(7);
    try {
        const payload = jwt.verify(token, process.env.JWT_SECRET);
        req.usuario = payload;
        next();
    } catch {
        return res.status(401).json({ error: 'Token inválido o expirado' });
    }
}

/**
 * Fábrica de middleware que restringe el acceso a roles específicos.
 * Uso: router.get('/ruta', autenticar, soloRoles('administrador','operador'), handler)
 */
function soloRoles(...roles) {
    return (req, res, next) => {
        if (!req.usuario || !roles.includes(req.usuario.rol)) {
            return res.status(403).json({ error: 'Acceso no autorizado para este rol' });
        }
        next();
    };
}

module.exports = { autenticar, soloRoles };

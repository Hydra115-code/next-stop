'use strict';

require('dotenv').config({ path: require('node:path').join(__dirname, '../.env') });

const express = require('express');
const cors    = require('cors');

const authRouter   = require('./routes/auth');
const publicoRouter = require('./routes/publico');
const choferRouter  = require('./routes/chofer');
const panelRouter   = require('./routes/panel');
const adminRouter   = require('./routes/admin');
const { obtenerDB } = require('./db/conexion');
const { iniciarSimuladorPosiciones } = require('./services/simuladorPosiciones');

const app  = express();
const PORT = process.env.PORT || 3000;

// Ejecuta migraciones antes de aceptar peticiones o iniciar el simulador.
obtenerDB();

if (process.env.NODE_ENV !== 'production') {
    iniciarSimuladorPosiciones();
    console.log('[Demo] Posiciones simuladas cada 15 s; el mapa público conserva 2 min de retraso.');
}

// ─── Middleware global ───────────────────────────────────────────────────────
app.use(cors());
app.use(express.json());

// ─── Rutas ───────────────────────────────────────────────────────────────────
app.use('/auth',   authRouter);
app.use('/',       publicoRouter);     // GET /rutas, /unidades, /avisos  (sin auth)
app.use('/chofer', choferRouter);      // requiere rol: chofer
app.use('/panel',  panelRouter);       // requiere rol: administrador | operador
app.use('/admin',  adminRouter);       // requiere rol: administrador

// ─── Healthcheck ─────────────────────────────────────────────────────────────
app.get('/health', (_, res) => res.json({ estado: 'ok', hora: new Date().toISOString() }));

// ─── Ruta no encontrada ───────────────────────────────────────────────────────
app.use((_, res) => res.status(404).json({ error: 'Ruta no encontrada' }));

// ─── Manejador de errores global ─────────────────────────────────────────────
// eslint-disable-next-line no-unused-vars
app.use((err, req, res, _next) => {
    console.error('[Error]', err.message);
    if (process.env.NODE_ENV === 'development') {
        return res.status(500).json({ error: 'Error interno del servidor', detalle: err.message });
    }
    return res.status(500).json({ error: 'Error interno del servidor' });
});

// ─── Arranque ─────────────────────────────────────────────────────────────────
app.listen(PORT, () => {
    console.log(`\nNextStop API corriendo en http://localhost:${PORT}`);
    console.log(`  Entorno : ${process.env.NODE_ENV}`);
    console.log(`  Base de datos: ${process.env.DB_PATH}\n`);
});

module.exports = app;


import { DatabaseSync } from 'node:sqlite';
import { existsSync, readFileSync, rmSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const carpetaProyecto = join(dirname(fileURLToPath(import.meta.url)), '..');
const rutaEsquema = join(carpetaProyecto, 'esquema', 'nextstop_esquema.sql');
const rutaSeed = join(carpetaProyecto, 'datos', 'seed.sql');
const rutaBaseDeDatos = join(carpetaProyecto, 'nextstop.db');
const cargarDatosDePrueba = process.argv.includes('--con-datos');

for (const archivo of [rutaBaseDeDatos, `${rutaBaseDeDatos}-wal`, `${rutaBaseDeDatos}-shm`]) {
    if (existsSync(archivo)) rmSync(archivo);
}

const baseDeDatos = new DatabaseSync(rutaBaseDeDatos);
baseDeDatos.exec(readFileSync(rutaEsquema, 'utf8'));
if (cargarDatosDePrueba) baseDeDatos.exec(readFileSync(rutaSeed, 'utf8'));

const objetosCreados = baseDeDatos
    .prepare(`SELECT type AS tipo, name AS nombre
              FROM sqlite_master
              WHERE name NOT LIKE 'sqlite_%'
              ORDER BY type, name`)
    .all();

const tablas = objetosCreados.filter((objeto) => objeto.tipo === 'table');
const filasPorTabla = tablas.map((tabla) => ({
    nombre: tabla.nombre,
    filas: baseDeDatos.prepare(`SELECT COUNT(*) AS total FROM "${tabla.nombre}"`).get().total,
}));

baseDeDatos.close();

console.log(`Base de datos creada en: ${rutaBaseDeDatos}`);
console.log(cargarDatosDePrueba ? 'Con datos de prueba (datos/seed.sql)' : 'Sin datos de prueba');
for (const objeto of objetosCreados.filter((objeto) => objeto.tipo !== 'table')) {
    console.log(`  ${objeto.tipo.padEnd(8)} ${objeto.nombre}`);
}
for (const tabla of filasPorTabla) {
    console.log(`  table    ${tabla.nombre.padEnd(12)} ${tabla.filas} filas`);
}

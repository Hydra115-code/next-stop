import { DatabaseSync } from 'node:sqlite';
import { existsSync, readFileSync, rmSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const carpetaRespaldo = dirname(fileURLToPath(import.meta.url));
const carpetaBase = join(carpetaRespaldo, '..');

const desdeRespaldoSql = process.argv.includes('--desde-respaldo');
const sinDatos = process.argv.includes('--sin-datos');
const argSalida = process.argv.find((a) => a.startsWith('--salida='));
const rutaSalida = argSalida
    ? resolve(argSalida.slice('--salida='.length))
    : join(carpetaRespaldo, 'nextstop_respaldo.db');

for (const archivo of [rutaSalida, `${rutaSalida}-wal`, `${rutaSalida}-shm`]) {
    if (existsSync(archivo)) rmSync(archivo);
}

const db = new DatabaseSync(rutaSalida);
db.exec('PRAGMA foreign_keys = ON;');

if (desdeRespaldoSql) {
    const sqlDump = readFileSync(join(carpetaRespaldo, 'nextstop_respaldo.sql'), 'utf8');
    db.exec(sqlDump);
} else {
    const esquema = readFileSync(join(carpetaBase, 'ddl', '01_schema.sql'), 'utf8');
    db.exec(esquema);

    if (!sinDatos) {
        const seed = readFileSync(join(carpetaBase, 'dml', '02_seed.sql'), 'utf8');
        db.exec(seed);
    }
}

const integridad = db.prepare('PRAGMA integrity_check;').get();
const llavesRotas = db.prepare('PRAGMA foreign_key_check;').all();
const tablas = db
    .prepare("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name")
    .all();

console.log(`Base generada en: ${rutaSalida}`);
console.log(`Integridad: ${Object.values(integridad)[0]} | FKs rotas: ${llavesRotas.length}`);
for (const { name } of tablas) {
    const { total } = db.prepare(`SELECT COUNT(*) AS total FROM "${name}"`).get();
    console.log(`  ${name.padEnd(28)} ${total} filas`);
}

db.close();

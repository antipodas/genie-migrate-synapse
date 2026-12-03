-- =====================================================================
-- Setup de datos: staging del Synapse (comercializadora electrica FICTICIA, datos sinteticos)
-- Replica en Unity Catalog las tablas stg.* del dedicated SQL pool, ya con los nombres del estandar
-- (snake_case, tres partes). Es lo que llegaria con la carga de datos (paso 5 · Mover).
--   cliente (5.000) · punto_suministro (5.500 CUPS) · contrato (versiones + recargas)
--   curva_horaria (sep-2026, ~3,95 M lecturas horarias, con huecos y alguna lectura negativa)
--   incidencia (7.000) · solicitud_cambio (400 solicitudes de cambio de comercializadora)
-- Determinista (hashes) y re-ejecutable.
-- =====================================================================

CREATE CATALOG IF NOT EXISTS migracion_synapse COMMENT 'Demo Genie Migrate: Azure Synapse (dedicated y Spark pools) a Databricks. Empresa ficticia, datos sinteticos';
CREATE SCHEMA IF NOT EXISTS migracion_synapse.stg COMMENT 'Staging: replica de stg.* del Synapse dedicated pool';
CREATE SCHEMA IF NOT EXISTS migracion_synapse.dw  COMMENT 'Destino del codigo convertido (esquema dw del Synapse)';
CREATE SCHEMA IF NOT EXISTS migracion_synapse.sdp COMMENT 'Destino del proyecto PIPELINES (Genie Migrate a Spark Declarative Pipelines, Beta)';

CREATE OR REPLACE TABLE migracion_synapse.stg.cliente
COMMENT 'Clientes (Synapse stg.Cliente)' AS
WITH b AS (
  SELECT id,
         abs(xxhash64(id, 'seg'))  % 100  AS hs,
         abs(xxhash64(id, 'prov')) % 10   AS hp,
         abs(xxhash64(id, 'alta')) % 6200 AS ha
  FROM range(1, 5001) AS t(id)
)
SELECT CAST(id AS INT) AS id_cliente,
       concat(CAST(10000000 + id * 7 AS STRING), substr('TRWAGMYFPDXBNJZSQVHLCKE', CAST(id % 23 AS INT) + 1, 1)) AS nif,
       concat('Cliente ', CAST(id AS STRING)) AS nombre,
       CASE WHEN hs < 70 THEN 'RESIDENCIAL' WHEN hs < 92 THEN 'PYME' ELSE 'EMPRESA' END AS segmento,
       element_at(array('Madrid', 'Barcelona', 'Valencia', 'Sevilla', 'Bizkaia', 'Malaga', 'Murcia', 'Alicante', 'Toledo', 'Salamanca'),
                  CAST(hp AS INT) + 1) AS provincia,
       date_sub(DATE'2026-09-30', CAST(ha AS INT)) AS fecha_alta
FROM b;

CREATE OR REPLACE TABLE migracion_synapse.stg.punto_suministro
COMMENT 'Puntos de suministro / CUPS (Synapse stg.PuntoSuministro)' AS
WITH p AS (
  SELECT c.*, n
  FROM migracion_synapse.stg.cliente c
  LATERAL VIEW explode(CASE WHEN c.id_cliente % 10 = 0 THEN array(1, 2) ELSE array(1) END) e AS n
)
SELECT concat('ES0021', lpad(CAST(id_cliente * 10 + n AS STRING), 12, '0'), 'QF') AS cups,
       id_cliente,
       '2.0TD' AS tarifa,
       CAST(CASE WHEN segmento = 'RESIDENCIAL'
                 THEN element_at(array(3.3, 4.6, 5.75, 6.9), CAST(abs(xxhash64(id_cliente, n, 'pot')) % 4 AS INT) + 1)
                 ELSE element_at(array(9.9, 12.0, 15.0), CAST(abs(xxhash64(id_cliente, n, 'pot')) % 3 AS INT) + 1) END
            AS DECIMAL(8,3)) AS potencia_kw,
       provincia,
       least(date_add(fecha_alta, (n - 1) * 200), DATE'2026-08-31') AS fecha_alta
FROM p;

-- Contratos: 1 a 3 versiones por CUPS. Las antiguas tienen fecha_fin; la vigente, NULL.
-- Trampa realista: en ~3% de CUPS la version vigente se cargo dos veces (recarga); la buena es la de fecha_carga mas reciente.
CREATE OR REPLACE TABLE migracion_synapse.stg.contrato
COMMENT 'Contratos con versiones y recargas (Synapse stg.Contrato)' AS
WITH ps AS (
  SELECT cups, id_cliente,
         1 + CAST(abs(xxhash64(cups, 'nv')) % 3 AS INT) AS nv,
         date_add(DATE'2025-01-01', CAST(abs(xxhash64(cups, 'ini')) % 600 AS INT)) AS ini_ult
  FROM migracion_synapse.stg.punto_suministro
),
v AS (SELECT ps.*, k FROM ps LATERAL VIEW explode(sequence(1, nv)) e AS k),
base AS (
  SELECT cups, id_cliente, k, nv,
         date_sub(ini_ult, (nv - k) * 365) AS fecha_inicio,
         CASE WHEN k < nv THEN date_sub(date_sub(ini_ult, (nv - k - 1) * 365), 1) END AS fecha_fin,
         element_at(array('Tarifa Fija', 'Tarifa Por Horas', 'Tarifa Verde Plus'),
                    CAST(abs(xxhash64(cups, k, 'prod')) % 3 AS INT) + 1) AS producto,
         CAST(date_sub(ini_ult, (nv - k) * 365) AS TIMESTAMP_NTZ) + INTERVAL 6 HOURS AS fecha_carga
  FROM v
),
recarga AS (
  SELECT cups, id_cliente, k, nv, fecha_inicio, fecha_fin,
         CASE WHEN producto = 'Tarifa Fija' THEN 'Tarifa Por Horas' ELSE 'Tarifa Fija' END AS producto,
         fecha_carga - INTERVAL 2 DAYS AS fecha_carga
  FROM base
  WHERE k = nv AND abs(xxhash64(cups, 'recarga')) % 100 < 3
),
todo AS (SELECT * FROM base UNION ALL SELECT * FROM recarga)
SELECT CAST(row_number() OVER (ORDER BY cups, k, fecha_carga) AS INT) AS id_contrato,
       cups, id_cliente, producto,
       CAST(CASE producto WHEN 'Tarifa Fija' THEN 0.1499 WHEN 'Tarifa Por Horas' THEN 0.2195 ELSE 0.1999 END AS DECIMAL(10,6)) AS precio_p1,
       CAST(CASE producto WHEN 'Tarifa Fija' THEN 0.1499 WHEN 'Tarifa Por Horas' THEN 0.1423 ELSE 0.1499 END AS DECIMAL(10,6)) AS precio_p2,
       CAST(CASE producto WHEN 'Tarifa Fija' THEN 0.1499 WHEN 'Tarifa Por Horas' THEN 0.0891 ELSE 0.1099 END AS DECIMAL(10,6)) AS precio_p3,
       fecha_inicio, fecha_fin, fecha_carga
FROM todo;

-- Curva horaria de septiembre de 2026: una lectura por CUPS y hora (~3,95 M filas).
-- Huecos: ~3% de contadores con comunicaciones intermitentes (7% de horas sin lectura) y 0,03% en el resto.
-- Lecturas negativas (erroneas): ~2% de contadores averiados. Las detecta el notebook de calidad.
CREATE OR REPLACE TABLE migracion_synapse.stg.curva_horaria
COMMENT 'Curva de carga horaria (Synapse stg.CurvaHoraria)' AS
WITH h AS (
  SELECT explode(sequence(TIMESTAMP_NTZ'2026-09-01 00:00:00', TIMESTAMP_NTZ'2026-09-30 23:00:00', INTERVAL 1 HOUR)) AS fecha_hora
),
ps AS (
  SELECT cups, CAST(potencia_kw AS DOUBLE) * (0.05 + (abs(xxhash64(cups, 'base')) % 100) / 1000.0) AS base
  FROM migracion_synapse.stg.punto_suministro
),
x AS (
  SELECT ps.cups, h.fecha_hora, ps.base, hour(h.fecha_hora) AS hh, dayofweek(h.fecha_hora) AS dw,
         abs(xxhash64(ps.cups, h.fecha_hora)) % 10000 AS r,
         abs(xxhash64(ps.cups, 'contador')) % 100 AS tipo_contador   -- 0-2: comunicaciones intermitentes · 3-4: contador averiado
  FROM ps CROSS JOIN h
)
SELECT cups, fecha_hora,
       CAST(CASE WHEN tipo_contador IN (3, 4) AND r < 150 THEN -0.111 * (r % 9 + 1)
                 ELSE base * (CASE WHEN hh < 7 THEN 0.45 WHEN hh BETWEEN 19 AND 22 THEN 1.6
                                   WHEN hh BETWEEN 8 AND 14 THEN 1.1 ELSE 0.9 END)
                           * (CASE WHEN dw IN (1, 7) THEN 1.15 ELSE 1.0 END)
                           * (0.7 + (r % 600) / 1000.0) END AS DECIMAL(10,3)) AS consumo_kwh
FROM x
WHERE CASE WHEN tipo_contador IN (0, 1, 2) THEN r < 9300 ELSE r < 9997 END;

CREATE OR REPLACE TABLE migracion_synapse.stg.incidencia
COMMENT 'Incidencias y reclamaciones (Synapse stg.Incidencia)' AS
SELECT CAST(id AS INT) AS id_incidencia,
       CAST(CASE WHEN abs(xxhash64(id, 'heavy')) % 100 < 30 THEN 1 + (abs(xxhash64(id, 'hc')) % 300) * 16
                 ELSE 1 + abs(xxhash64(id, 'c')) % 5000 END AS INT) AS id_cliente,
       element_at(array('FACTURACION', 'LECTURA', 'CORTE', 'ATENCION', 'CONTRATACION'),
                  CAST(abs(xxhash64(id, 'tipo')) % 5 AS INT) + 1) AS tipo,
       date_sub(DATE'2026-09-30', CAST(abs(xxhash64(id, 'f')) % 180 AS INT)) AS fecha_apertura
FROM range(1, 7001) AS t(id);

CREATE OR REPLACE TABLE migracion_synapse.stg.solicitud_cambio
COMMENT 'Solicitudes de cambio de comercializadora (Synapse stg.SolicitudCambio)' AS
WITH ps AS (SELECT cups, row_number() OVER (ORDER BY xxhash64(cups, 'sc')) AS rn FROM migracion_synapse.stg.punto_suministro)
SELECT CAST(rn AS INT) AS id_solicitud, cups,
       CASE WHEN abs(xxhash64(cups, 'est')) % 100 < 40 THEN 'SOLICITADA'
            WHEN abs(xxhash64(cups, 'est')) % 100 < 75 THEN 'RECHAZADA' ELSE 'COMPLETADA' END AS estado,
       date_sub(DATE'2026-09-30', CAST(abs(xxhash64(cups, 'f')) % 60 AS INT)) AS fecha_solicitud
FROM ps WHERE rn <= 400;

SELECT 'cliente' AS tabla, COUNT(*) AS filas FROM migracion_synapse.stg.cliente
UNION ALL SELECT 'punto_suministro', COUNT(*) FROM migracion_synapse.stg.punto_suministro
UNION ALL SELECT 'contrato', COUNT(*) FROM migracion_synapse.stg.contrato
UNION ALL SELECT 'curva_horaria', COUNT(*) FROM migracion_synapse.stg.curva_horaria
UNION ALL SELECT 'incidencia', COUNT(*) FROM migracion_synapse.stg.incidencia
UNION ALL SELECT 'solicitud_cambio', COUNT(*) FROM migracion_synapse.stg.solicitud_cambio;

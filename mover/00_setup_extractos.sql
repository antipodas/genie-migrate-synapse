-- =====================================================================
-- Setup del PASO 5 · MOVER (empresa ficticia, datos sinteticos)
-- Simula la entrega de datos del origen: lo que deja un CETAS (CREATE EXTERNAL TABLE AS SELECT) del dedicated SQL pool
-- en el lago, en Parquet, una carpeta por tabla, con su manifiesto de control (filas, suma de control y hash por tabla).
-- Se generan a partir de migracion_synapse.stg (ejecutar antes setup/01). Re-ejecutable.
-- En produccion: lo que ya esta en el lago en Delta/Parquet se gobierna con Unity Catalog SIN moverlo;
-- lo que viene de bases de datos, con Lakeflow Connect; y la carga inicial masiva, como aqui (COPY INTO / Auto Loader).
-- =====================================================================
CREATE SCHEMA IF NOT EXISTS migracion_synapse.aterrizaje COMMENT 'Zona de aterrizaje de los extractos del origen (paso 5 · Mover)';
CREATE VOLUME IF NOT EXISTS migracion_synapse.aterrizaje.extractos_synapse COMMENT 'Extractos CETAS del dedicated pool (Parquet), una carpeta por tabla';

INSERT OVERWRITE DIRECTORY '/Volumes/migracion_synapse/aterrizaje/extractos_synapse/cliente'
USING PARQUET
SELECT * FROM migracion_synapse.stg.cliente;

INSERT OVERWRITE DIRECTORY '/Volumes/migracion_synapse/aterrizaje/extractos_synapse/punto_suministro'
USING PARQUET
SELECT * FROM migracion_synapse.stg.punto_suministro;

INSERT OVERWRITE DIRECTORY '/Volumes/migracion_synapse/aterrizaje/extractos_synapse/contrato'
USING PARQUET
SELECT * FROM migracion_synapse.stg.contrato;

INSERT OVERWRITE DIRECTORY '/Volumes/migracion_synapse/aterrizaje/extractos_synapse/curva_horaria'
USING PARQUET
SELECT * FROM migracion_synapse.stg.curva_horaria;

INSERT OVERWRITE DIRECTORY '/Volumes/migracion_synapse/aterrizaje/extractos_synapse/incidencia'
USING PARQUET
SELECT * FROM migracion_synapse.stg.incidencia;

-- Manifiesto de control "del origen": lo calcula el proceso de extraccion antes de enviar los ficheros
CREATE OR REPLACE TABLE migracion_synapse.aterrizaje.manifiesto_extraccion
COMMENT 'Totales de control por tabla calculados en el origen al extraer' AS
SELECT 'cliente' AS tabla, COUNT(*) AS filas, CAST(SUM(id_cliente) AS DECIMAL(38,4)) AS suma_control,
       SUM(CAST(xxhash64(id_cliente, nif, nombre, segmento, provincia, fecha_alta) AS DECIMAL(38,0))) AS hash_control
FROM migracion_synapse.stg.cliente
UNION ALL
SELECT 'punto_suministro' AS tabla, COUNT(*) AS filas, CAST(SUM(potencia_kw) AS DECIMAL(38,4)) AS suma_control,
       SUM(CAST(xxhash64(cups, id_cliente, tarifa, potencia_kw, provincia, fecha_alta) AS DECIMAL(38,0))) AS hash_control
FROM migracion_synapse.stg.punto_suministro
UNION ALL
SELECT 'contrato' AS tabla, COUNT(*) AS filas, CAST(SUM(precio_p1) AS DECIMAL(38,4)) AS suma_control,
       SUM(CAST(xxhash64(id_contrato, cups, id_cliente, producto, precio_p1, precio_p2, precio_p3, fecha_inicio, fecha_fin, fecha_carga) AS DECIMAL(38,0))) AS hash_control
FROM migracion_synapse.stg.contrato
UNION ALL
SELECT 'curva_horaria' AS tabla, COUNT(*) AS filas, CAST(SUM(consumo_kwh) AS DECIMAL(38,4)) AS suma_control,
       SUM(CAST(xxhash64(cups, fecha_hora, consumo_kwh) AS DECIMAL(38,0))) AS hash_control
FROM migracion_synapse.stg.curva_horaria
UNION ALL
SELECT 'incidencia' AS tabla, COUNT(*) AS filas, CAST(SUM(id_cliente) AS DECIMAL(38,4)) AS suma_control,
       SUM(CAST(xxhash64(id_incidencia, id_cliente, tipo, fecha_apertura) AS DECIMAL(38,0))) AS hash_control
FROM migracion_synapse.stg.incidencia;

SELECT * FROM migracion_synapse.aterrizaje.manifiesto_extraccion ORDER BY tabla;

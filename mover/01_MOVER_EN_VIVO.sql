-- =====================================================================
-- PASO 5 · MOVER Y PROBAR: datos a Delta y paridad con evidencia   (≈8 min en vivo)
-- Ejecuta cada PASO con el cursor dentro y Cmd+Shift+Enter.
--   5.1  Que ha llegado del origen (extractos Parquet del dedicated pool + manifiesto)
--   5.2  Carga a Delta con COPY INTO (idempotente: si se relanza, no duplica)
--   5.3  Controles de carga: filas, suma de control y hash por tabla contra el manifiesto del origen
--   5.4  Paridad del codigo convertido: validacion/02_reconciliacion.sql (10 controles)
--   5.5  Decision de la oleada: GO / AJUSTAR / STOP
-- =====================================================================

-- PASO 5.1 · Lo que ha dejado el origen en la zona de aterrizaje
LIST '/Volumes/migracion_synapse/aterrizaje/extractos_synapse/';

SELECT * FROM migracion_synapse.aterrizaje.manifiesto_extraccion ORDER BY tabla;

-- PASO 5.2 · Carga a Delta (Unity Catalog). Las tablas destino tienen el DDL convertido (tipos exactos).
--           Selecciona desde aqui hasta el ultimo COPY INTO y pulsa Cmd+Enter (ejecuta lo seleccionado).
CREATE SCHEMA IF NOT EXISTS migracion_synapse.carga COMMENT 'stg del Synapse cargado desde los extractos';
CREATE TABLE IF NOT EXISTS migracion_synapse.carga.cliente LIKE migracion_synapse.stg.cliente;
CREATE TABLE IF NOT EXISTS migracion_synapse.carga.punto_suministro LIKE migracion_synapse.stg.punto_suministro;
CREATE TABLE IF NOT EXISTS migracion_synapse.carga.contrato LIKE migracion_synapse.stg.contrato;
CREATE TABLE IF NOT EXISTS migracion_synapse.carga.curva_horaria LIKE migracion_synapse.stg.curva_horaria;
CREATE TABLE IF NOT EXISTS migracion_synapse.carga.incidencia LIKE migracion_synapse.stg.incidencia;

COPY INTO migracion_synapse.carga.cliente
FROM '/Volumes/migracion_synapse/aterrizaje/extractos_synapse/cliente'
FILEFORMAT = PARQUET;

COPY INTO migracion_synapse.carga.punto_suministro
FROM '/Volumes/migracion_synapse/aterrizaje/extractos_synapse/punto_suministro'
FILEFORMAT = PARQUET;

COPY INTO migracion_synapse.carga.contrato
FROM '/Volumes/migracion_synapse/aterrizaje/extractos_synapse/contrato'
FILEFORMAT = PARQUET;

COPY INTO migracion_synapse.carga.curva_horaria
FROM '/Volumes/migracion_synapse/aterrizaje/extractos_synapse/curva_horaria'
FILEFORMAT = PARQUET;

COPY INTO migracion_synapse.carga.incidencia
FROM '/Volumes/migracion_synapse/aterrizaje/extractos_synapse/incidencia'
FILEFORMAT = PARQUET;

-- PASO 5.3 · Controles de carga: lo que ha llegado a Delta contra lo que dice el origen
CREATE OR REPLACE TABLE migracion_synapse.aterrizaje.controles_carga AS
WITH destino AS (
  SELECT 'cliente' AS tabla, COUNT(*) AS filas, CAST(SUM(id_cliente) AS DECIMAL(38,4)) AS suma_control,
         SUM(CAST(xxhash64(id_cliente, nif, nombre, segmento, provincia, fecha_alta) AS DECIMAL(38,0))) AS hash_control
  FROM migracion_synapse.carga.cliente
  UNION ALL
  SELECT 'punto_suministro' AS tabla, COUNT(*) AS filas, CAST(SUM(potencia_kw) AS DECIMAL(38,4)) AS suma_control,
         SUM(CAST(xxhash64(cups, id_cliente, tarifa, potencia_kw, provincia, fecha_alta) AS DECIMAL(38,0))) AS hash_control
  FROM migracion_synapse.carga.punto_suministro
  UNION ALL
  SELECT 'contrato' AS tabla, COUNT(*) AS filas, CAST(SUM(precio_p1) AS DECIMAL(38,4)) AS suma_control,
         SUM(CAST(xxhash64(id_contrato, cups, id_cliente, producto, precio_p1, precio_p2, precio_p3, fecha_inicio, fecha_fin, fecha_carga) AS DECIMAL(38,0))) AS hash_control
  FROM migracion_synapse.carga.contrato
  UNION ALL
  SELECT 'curva_horaria' AS tabla, COUNT(*) AS filas, CAST(SUM(consumo_kwh) AS DECIMAL(38,4)) AS suma_control,
         SUM(CAST(xxhash64(cups, fecha_hora, consumo_kwh) AS DECIMAL(38,0))) AS hash_control
  FROM migracion_synapse.carga.curva_horaria
  UNION ALL
  SELECT 'incidencia' AS tabla, COUNT(*) AS filas, CAST(SUM(id_cliente) AS DECIMAL(38,4)) AS suma_control,
         SUM(CAST(xxhash64(id_incidencia, id_cliente, tipo, fecha_apertura) AS DECIMAL(38,0))) AS hash_control
  FROM migracion_synapse.carga.incidencia
)
SELECT m.tabla,
       m.filas        AS filas_origen, d.filas        AS filas_delta,
       m.suma_control AS suma_origen,  d.suma_control AS suma_delta,
       CASE WHEN m.filas = d.filas AND m.suma_control <=> d.suma_control AND m.hash_control = d.hash_control
            THEN 'OK' ELSE 'KO' END AS resultado
FROM migracion_synapse.aterrizaje.manifiesto_extraccion m
LEFT JOIN destino d ON d.tabla = m.tabla;

SELECT * FROM migracion_synapse.aterrizaje.controles_carga ORDER BY tabla;

-- PASO 5.4 · Paridad del codigo convertido: abre y ejecuta validacion/02_reconciliacion.sql (10 controles, todos OK)

-- PASO 5.5 · Decision de la oleada, con evidencia
--   GO      = todos los controles de carga OK y 10/10 de paridad
--   AJUSTAR = algun KO con causa conocida (regla de skill, tolerancia, dato de origen)
--   STOP    = KO sin explicar: no se apaga el origen
SELECT COUNT(*)                    AS controles_carga,
       COUNT_IF(resultado = 'OK')  AS ok,
       COUNT_IF(resultado <> 'OK') AS ko,
       CASE WHEN COUNT_IF(resultado <> 'OK') = 0 THEN 'GO (si la paridad del paso 5.4 es 10/10)'
            ELSE 'AJUSTAR / STOP: revisar las tablas en KO' END AS decision
FROM migracion_synapse.aterrizaje.controles_carga;

-- RESET (despues de la demo; lo hace setup/preparar_demo.sh): vacia el destino para repetir la carga desde cero
-- DROP SCHEMA IF EXISTS migracion_synapse.carga CASCADE;

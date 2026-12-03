-- =====================================================================
-- PASO 1 · MEDIR: ¿que hay en el Synapse y que va primero?   (≈5 min en vivo)
-- Ejecuta cada PASO con el cursor dentro y Cmd+Shift+Enter.
-- Dos fuentes de verdad: el CODIGO (cuanto hay y lo dificil que es) y el USO (que se consulta, quien y cuanto).
-- En un proyecto real: el profiler de Synapse (volumenes y uso) + el Analyze de Genie Migrate (paso 2).
-- =====================================================================

-- PASO 1.1 · Inventario del codigo: T-SQL del dedicated pool, notebooks del Spark pool y pipelines
CREATE OR REPLACE TABLE migracion_synapse.origen_meta.inventario_codigo AS
WITH f AS (
  SELECT element_at(split(_metadata.file_path, '/'), -2) AS carpeta,
         element_at(split(_metadata.file_path, '/'), -1) AS fichero,
         upper(value) AS codigo
  FROM read_files('/Volumes/migracion_synapse/origen_meta/codigo_origen/*/*', format => 'text', wholeText => true)
),
c AS (
  SELECT carpeta, fichero,
         CASE WHEN carpeta = 'synapse_dedicated_pool' THEN 'DEDICATED POOL (T-SQL)'
              WHEN carpeta = 'synapse_spark_pool'     THEN 'SPARK POOL (PySpark)'
              WHEN carpeta = 'synapse_pipelines'      THEN 'PIPELINES (orquestacion)' END                  AS componente,
         CASE WHEN fichero LIKE '%.IPYNB' OR fichero LIKE '%.ipynb' THEN regexp_count(codigo, r'\\N"')
              ELSE size(split(codigo, '\n')) END                                                         AS lineas,
         regexp_count(codigo, r'\bWHILE\b|\bCURSOR\b|\bFETCH\b')                                         AS bucles,
         size(array_distinct(regexp_extract_all(codigo, r'(#[A-Z_]+)', 1)))                              AS tablas_temporales,
         regexp_count(codigo, r'DISTRIBUTION\s*=')                                                       AS clausulas_distribucion,
         regexp_count(codigo, r'UPDATE\s+[A-Z_\.]+\s+SET[^;]*?\bFROM\b')                                 AS update_from,
         regexp_count(codigo, r'SP_EXECUTESQL|\bEXEC\s*\(')                                              AS sql_dinamico,
         regexp_count(codigo, r'\bCREATE\s+PROCEDURE\b')                                                 AS procedimientos,
         regexp_count(codigo, r'MSSPARKUTILS\.')                                                         AS llamadas_mssparkutils,
         regexp_count(codigo, r'SYNAPSESQL\(')                                                           AS conector_synapsesql,
         regexp_count(codigo, r'ABFSS://|FS\.AZURE\.ACCOUNT\.KEY')                                       AS rutas_y_claves_lago,
         regexp_count(codigo, r'"TYPE":\s*"(COPY|SYNAPSENOTEBOOK|SQLPOOLSTOREDPROCEDURE|IFCONDITION|WEBACTIVITY|FOREACH)"') AS actividades,
         regexp_count(codigo, r'"CONNECTVIA"')                                                           AS copias_por_shir,
         CASE WHEN carpeta IN ('synapse_spark_pool', 'synapse_pipelines')
              THEN array(upper(regexp_replace(fichero, r'\.[A-Za-z]+$', '')))
              ELSE array_distinct(regexp_extract_all(codigo, r'CREATE\s+(?:TABLE|VIEW|PROCEDURE)\s+([A-Z_]+\.[A-Z_]+)', 1)) END AS objetos
  FROM f
)
SELECT *,
       -- puntuacion orientativa: los pesos se pactan con el cliente (es la base de la estimacion)
       round(lineas / 40 + 4 * bucles + 3 * sql_dinamico + 1 * tablas_temporales + 1 * update_from
             + 0.5 * (llamadas_mssparkutils + conector_synapsesql + rutas_y_claves_lago) + 1 * actividades, 1) AS puntuacion,
       CASE WHEN componente LIKE 'PIPELINES%'                    THEN '4 · REDISENAR (Lakeflow Jobs)'
            WHEN bucles > 0 OR sql_dinamico > 0                  THEN '3 · ALTA (reescribir en conjuntos)'
            WHEN componente LIKE 'SPARK%'                        THEN '1 · BAJA (Spark a Spark: adaptar)'
            WHEN procedimientos > 0 OR tablas_temporales > 0 OR update_from > 0 THEN '2 · MEDIA'
            ELSE '1 · BAJA' END                                                                         AS complejidad
FROM c;

SELECT componente, fichero, lineas, bucles, tablas_temporales, update_from, llamadas_mssparkutils,
       conector_synapsesql, rutas_y_claves_lago, actividades, puntuacion, complejidad
FROM migracion_synapse.origen_meta.inventario_codigo
ORDER BY componente, complejidad, fichero;

-- PASO 1.2 · Resumen por componente: no todo cuesta lo mismo
SELECT componente,
       COUNT(*)                                                     AS ficheros,
       SUM(lineas)                                                  AS lineas,
       COUNT_IF(complejidad LIKE '3%' OR complejidad LIKE '4%')     AS ficheros_alta_o_redisenar,
       round(SUM(puntuacion), 1)                                    AS puntuacion_total
FROM migracion_synapse.origen_meta.inventario_codigo
GROUP BY componente ORDER BY puntuacion_total DESC;

-- PASO 1.3 · Uso real (90 dias): que se consulta, quien y cuanto tiempo de computo se lleva
SELECT plataforma, objeto, consumidor,
       COUNT(*)                              AS ejecuciones_90d,
       COUNT(DISTINCT usuario)               AS usuarios,
       round(SUM(duracion_seg) / 3600, 1)    AS horas_90d
FROM migracion_synapse.origen_meta.log_consultas_origen
GROUP BY ALL
ORDER BY horas_90d DESC;

-- PASO 1.4 · Codigo x uso = propuesta de oleadas
--   Spark pool (Spark a Spark)                 -> OLEADA 1: adaptar con Genie Code + skill
--   Dedicated pool sin bucles                  -> OLEADA 1: convertir con Genie Migrate + skill y probar paridad
--   Dedicated pool con bucles fila a fila      -> piloto de reescritura en conjuntos (es donde esta el tiempo)
--   Pipelines                                  -> se redisenan como Lakeflow Jobs, no se convierten
WITH obj AS (
  SELECT CASE WHEN componente LIKE 'DEDICATED%' AND bucles > 0 THEN 'Dedicated pool · logica fila a fila'
              WHEN componente LIKE 'DEDICATED%'                THEN 'Dedicated pool · tablas, vistas y procedimientos'
              WHEN componente LIKE 'SPARK%'                    THEN 'Spark pool · notebooks PySpark'
              ELSE 'Pipelines · orquestacion' END AS bloque,
         i.*, o AS objeto
  FROM migracion_synapse.origen_meta.inventario_codigo i LATERAL VIEW OUTER explode(objetos) e AS o
),
uso AS (
  SELECT objeto, COUNT(*) AS ejecuciones_90d, COUNT(DISTINCT usuario) AS usuarios, SUM(duracion_seg) / 3600 AS horas
  FROM migracion_synapse.origen_meta.log_consultas_origen GROUP BY objeto
)
SELECT bloque,
       COUNT(DISTINCT fichero)                    AS ficheros,
       COUNT(DISTINCT obj.objeto)                 AS objetos,
       coalesce(SUM(u.ejecuciones_90d), 0)        AS ejecuciones_90d,
       round(coalesce(SUM(u.horas), 0), 1)        AS horas_90d,
       CASE WHEN bloque LIKE 'Spark%'             THEN 'OLEADA 1 · adaptar con Genie Code + skill (Spark a Spark)'
            WHEN bloque LIKE '%tablas%'           THEN 'OLEADA 1 · convertir con Genie Migrate + skill y probar paridad'
            WHEN bloque LIKE '%fila a fila'       THEN 'PILOTO · reescribir en conjuntos y medir'
            ELSE 'REDISENAR como Lakeflow Job' END AS propuesta
FROM obj LEFT JOIN uso u ON u.objeto = obj.objeto
GROUP BY bloque
ORDER BY propuesta;

-- PASO 1.5 · Lo que no se migra: objetos sin una sola consulta en 90 dias (candidatos a retirar)
SELECT i.componente, o AS objeto, i.fichero
FROM migracion_synapse.origen_meta.inventario_codigo i LATERAL VIEW explode(objetos) e AS o
WHERE o NOT IN (SELECT DISTINCT objeto FROM migracion_synapse.origen_meta.log_consultas_origen)
ORDER BY 1, 2;

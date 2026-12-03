-- =====================================================================
-- Setup del PASO 1 · MEDIR (empresa ficticia, datos sinteticos)
--   * migracion_synapse.origen_meta                 metadatos del origen
--   * volumen origen_meta.codigo_origen             copia de la carpeta source/ (ver medir/subir_codigo.sh)
--   * tabla  origen_meta.log_consultas_origen       90 dias de actividad del Synapse: consultas al dedicated pool,
--                                                   ejecuciones de notebooks del Spark pool y de pipelines
-- En un cliente real esto sale del profiler de Synapse, de Log Analytics / diagnostico del workspace, o de
-- sys.dm_pdw_exec_requests (que solo guarda las ultimas 10.000 peticiones). Aqui es sintetico. Re-ejecutable.
-- =====================================================================
CREATE SCHEMA IF NOT EXISTS migracion_synapse.origen_meta COMMENT 'Metadatos del origen: codigo de Synapse y actividad (paso 1 · Medir)';
CREATE VOLUME IF NOT EXISTS migracion_synapse.origen_meta.codigo_origen COMMENT 'Copia del codigo de Synapse (carpeta source/ del kit)';

CREATE OR REPLACE TABLE migracion_synapse.origen_meta.perfil_uso_sintetico AS
SELECT * FROM VALUES
  -- plataforma,           objeto,                          ejecuciones_dia, usuarios, duracion_seg_media, consumidor,                          frecuencia
  ('DEDICATED SQL POOL', 'DW.VW_KPICOMERCIAL',               420, 160,    1.2, 'Power BI (modelo Comercial)',          'DIARIA'),
  ('DEDICATED SQL POOL', 'DW.VW_CONTRATOVIGENTE',            300, 120,    0.9, 'Power BI + procedimientos',            'DIARIA'),
  ('DEDICATED SQL POOL', 'DW.FACTURAMENSUAL',                140,  45,    2.4, 'Analistas (extracciones a Excel)',     'DIARIA'),
  ('DEDICATED SQL POOL', 'DW.CONSUMODIARIO',                  90,  30,    3.1, 'Analistas',                            'DIARIA'),
  ('DEDICATED SQL POOL', 'DW.DESCUENTOFIDELIZACION',          25,  12,    0.8, 'Fidelizacion',                         'DIARIA'),
  ('DEDICATED SQL POOL', 'DW.VW_TOPCONSUMIDORES',              0,   0,    0.0, '-',                                    'DIARIA'),
  ('DEDICATED SQL POOL', 'DW.LOGCARGA',                        8,   2,    0.1, 'Operacion',                            'DIARIA'),
  ('DEDICATED SQL POOL', 'STG.CLIENTE',                       50,  20,    0.6, 'Power BI + procedimientos',            'DIARIA'),
  ('DEDICATED SQL POOL', 'STG.PUNTOSUMINISTRO',               40,  15,    0.5, 'Procedimientos + notebooks',           'DIARIA'),
  ('DEDICATED SQL POOL', 'STG.CONTRATO',                      20,   6,    0.7, 'Vista de contrato vigente',            'DIARIA'),
  ('DEDICATED SQL POOL', 'STG.CURVAHORARIA',                  60,   8,   14.0, 'Notebooks (Spark pool) + procedimientos','DIARIA'),
  ('DEDICATED SQL POOL', 'STG.INCIDENCIA',                     5,   2,    0.4, 'Procedimientos',                       'DIARIA'),
  ('DEDICATED SQL POOL', 'STG.SOLICITUDCAMBIO',                5,   2,    0.3, 'Procedimientos',                       'DIARIA'),
  ('DEDICATED SQL POOL', 'DW.USP_CARGACONSUMODIARIO',          1,   1,  240.0, 'Pipeline pl_carga_diaria_comercial',   'DIARIA'),
  ('DEDICATED SQL POOL', 'DW.USP_FACTURACIONMENSUAL',          1,   1,  180.0, 'Pipeline (cierre de mes)',             'MENSUAL'),
  ('DEDICATED SQL POOL', 'DW.USP_RECALCULADESCUENTOS',         1,   1,10800.0, 'Pipeline (cierre de mes)',             'MENSUAL'),
  ('SPARK POOL',         'NB_INGESTA_CURVAS',                  1,   1, 1500.0, 'Pipeline pl_carga_diaria_comercial',   'DIARIA'),
  ('SPARK POOL',         'NB_CALIDAD_CURVAS',                  1,   1,  600.0, 'Pipeline pl_carga_diaria_comercial',   'DIARIA'),
  ('PIPELINES',          'PL_CARGA_DIARIA_COMERCIAL',          1,   1, 2700.0, 'Trigger tr_diario_0530',               'DIARIA')
AS t(plataforma, objeto, ejecuciones_dia, usuarios, duracion_seg_media, consumidor, frecuencia);

-- 90 dias (2-jul a 29-sep-2026): una fila por consulta o ejecucion
CREATE OR REPLACE TABLE migracion_synapse.origen_meta.log_consultas_origen
COMMENT 'Actividad del Synapse (sintetica): consultas al dedicated pool y ejecuciones de notebooks y pipelines, 90 dias'
AS
WITH dias AS (SELECT explode(sequence(DATE'2026-07-02', DATE'2026-09-29')) AS fecha),
base AS (
  SELECT p.*, d.fecha,
         CASE WHEN dayofweek(d.fecha) IN (1, 7) AND p.ejecuciones_dia > 10 THEN CAST(p.ejecuciones_dia * 0.2 AS INT)
              ELSE p.ejecuciones_dia END AS n
  FROM migracion_synapse.origen_meta.perfil_uso_sintetico p CROSS JOIN dias d
  WHERE p.ejecuciones_dia > 0 AND (p.frecuencia = 'DIARIA' OR day(d.fecha) = 1)
)
SELECT plataforma, fecha, objeto,
       concat('usr_', CAST(abs(xxhash64(objeto, fecha, i)) % greatest(usuarios, 1) AS STRING)) AS usuario,
       consumidor,
       CASE WHEN plataforma <> 'DEDICATED SQL POOL' THEN 'RUN'
            WHEN objeto LIKE '%.USP_%' THEN 'EXEC' ELSE 'SELECT' END AS tipo,
       CAST(duracion_seg_media * (0.5 + (abs(xxhash64(objeto, fecha, i, 'd')) % 100) / 100.0) AS DECIMAL(12,2)) AS duracion_seg
FROM base
LATERAL VIEW explode(sequence(1, n)) s AS i;

SELECT plataforma, COUNT(*) AS registros, COUNT(DISTINCT objeto) AS objetos
FROM migracion_synapse.origen_meta.log_consultas_origen GROUP BY plataforma ORDER BY plataforma;

-- =====================================================================
-- PASO 4 · REESCRIBIR: TRADUCIR NO ES MIGRAR   (abrir en el SQL Editor · warehouse: Serverless Starter Warehouse)
--
-- La MISMA regla de negocio (descuentos de fidelizacion) migrada de dos formas:
--   A) usp_recalcula_descuentos_literal -> el WHILE de Synapse copiado tal cual (bucle cliente a cliente)
--      codigo: migracion-synapse/reescribir/01_traduccion_literal.sql
--   B) usp_recalcula_descuentos         -> reescrita en conjuntos (un unico MERGE)
--      Lo ideal: la que genera Genie Migrate CON la skill migracion-synapse (regla 4.b), desplegada con este nombre.
--      Plan B: la de referencia, migracion-synapse/convertido_referencia/sql/05_usp_recalcula_descuentos.sql
--   Original Synapse: migracion-synapse/source/synapse_dedicated_pool/05_usp_recalcula_descuentos.sql
--
-- Como ejecutarlo: cursor DENTRO de cada sentencia y Cmd+Shift+Enter (solo esa sentencia).
-- =====================================================================

-- PASO 1 · Vaciar la tabla de resultados de la version A (1 s)
TRUNCATE TABLE migracion_synapse.dw.descuento_fidelizacion_literal;

-- PASO 2 · Version A, bucle cliente a cliente, SOLO 10 clientes  (~30-40 s)
--          Di mientras corre: "cada vuelta lanza cuatro consultas, un DELETE y un INSERT"
CALL migracion_synapse.dw.usp_recalcula_descuentos_literal('202609', 10);

-- PASO 3 · Version B, en conjuntos, los 4.6xx clientes  (~5-10 s)
CALL migracion_synapse.dw.usp_recalcula_descuentos('202609');

-- PASO 4 · ¿Mismo resultado? (los clientes con descuento que recorrio A tienen el mismo descuento y motivo en B)
SELECT COUNT(*)                                                        AS clientes_con_descuento_en_A,
       COUNT_IF(b.descuento_eur = a.descuento_eur AND b.motivo = a.motivo) AS identicos_en_B
FROM migracion_synapse.dw.descuento_fidelizacion_literal a
LEFT JOIN migracion_synapse.dw.descuento_fidelizacion b USING (periodo, id_cliente);

-- PASO 5 · (opcional) Lo que ha calculado B para todos los clientes
SELECT motivo, COUNT(*) AS clientes, SUM(descuento_eur) AS euros
FROM migracion_synapse.dw.descuento_fidelizacion WHERE periodo = '202609'
GROUP BY motivo ORDER BY clientes DESC;

-- PASO 6 · (opcional, si preguntan "¿y si compila, por que revisar?") La trampa de DATEDIFF(MONTH):
--          en T-SQL cuenta cambios de mes; months_between cuenta meses completos. Si se traduce "a ojo",
--          compila, corre... y cambia la regla que se aplica a estos clientes. Por eso esta en la skill (regla 5).
SELECT COUNT_IF(meses_tsql <> meses_mb)                                                       AS clientes_con_otra_antiguedad,
       COUNT_IF((meses_tsql >= 120) <> (meses_mb >= 120) OR (meses_tsql >= 60) <> (meses_mb >= 60)) AS clientes_que_cambian_de_regla
FROM (SELECT (2026 * 12 + 9) - (year(fecha_alta) * 12 + month(fecha_alta))      AS meses_tsql,
             CAST(floor(months_between(DATE'2026-09-01', fecha_alta)) AS INT)  AS meses_mb
      FROM migracion_synapse.stg.cliente WHERE segmento IN ('RESIDENCIAL', 'PYME'));

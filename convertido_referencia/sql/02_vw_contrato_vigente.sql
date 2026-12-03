-- Migrado desde Azure Synapse (DW comercial) - conversion de REFERENCIA · origen: dw.vw_ContratoVigente
-- Si un contrato se ha recargado (misma fecha_inicio), vale la carga mas reciente.
CREATE OR REPLACE VIEW migracion_synapse.dw.vw_contrato_vigente AS
SELECT cups, id_contrato, id_cliente, producto, precio_p1, precio_p2, precio_p3, fecha_inicio
FROM (
  SELECT c.*,
         row_number() OVER (PARTITION BY c.cups ORDER BY c.fecha_inicio DESC, c.fecha_carga DESC) AS rn
  FROM migracion_synapse.stg.contrato c
  WHERE c.fecha_fin IS NULL
) x
WHERE x.rn = 1;

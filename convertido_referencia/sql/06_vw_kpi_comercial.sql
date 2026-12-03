-- Migrado desde Azure Synapse (DW comercial) - conversion de REFERENCIA · origen: dw.vw_KpiComercial, dw.vw_TopConsumidores
-- ISNULL -> coalesce · IIF -> CASE · TOP 100 ... ORDER BY -> ORDER BY ... LIMIT 100
CREATE OR REPLACE VIEW migracion_synapse.dw.vw_kpi_comercial AS
SELECT f.periodo,
       coalesce(cl.provincia, 'SIN PROVINCIA')                                              AS provincia,
       cl.segmento,
       COUNT(DISTINCT f.id_cliente)                                                         AS clientes,
       COUNT(*)                                                                             AS puntos_suministro,
       SUM(f.kwh_p1 + f.kwh_p2 + f.kwh_p3)                                                  AS kwh_total,
       SUM(f.importe_total)                                                                 AS facturacion,
       CAST(100.0 * SUM(f.kwh_p1) / nullif(SUM(f.kwh_p1 + f.kwh_p2 + f.kwh_p3), 0) AS DECIMAL(5,2)) AS pct_punta,
       SUM(CASE WHEN f.importe_total > 300 THEN 1 ELSE 0 END)                               AS facturas_altas
FROM migracion_synapse.dw.factura_mensual f
JOIN migracion_synapse.stg.cliente cl ON cl.id_cliente = f.id_cliente
GROUP BY f.periodo, coalesce(cl.provincia, 'SIN PROVINCIA'), cl.segmento;

CREATE OR REPLACE VIEW migracion_synapse.dw.vw_top_consumidores AS
SELECT f.periodo, f.cups, cl.nombre, cl.segmento,
       f.kwh_p1 + f.kwh_p2 + f.kwh_p3 AS kwh_total,
       f.importe_total
FROM migracion_synapse.dw.factura_mensual f
JOIN migracion_synapse.stg.cliente cl ON cl.id_cliente = f.id_cliente
ORDER BY kwh_total DESC
LIMIT 100;

-- Migrado desde Azure Synapse (DW comercial) - conversion de REFERENCIA · origen: dw.usp_RecalculaDescuentos
-- (B) REESCRITURA EN CONJUNTOS (skill, regla 4.b): el WHILE cliente a cliente pasa a un WITH por cada SELECT ... INTO,
--     las reglas IF / ELSE IF a un CASE en el mismo orden y el DELETE + INSERT por fila a un unico MERGE.
-- DATEDIFF(MONTH, alta, ini_mes) cuenta cambios de mes -> (year*12 + month) - (year*12 + month)  (skill, regla 5)
CREATE OR REPLACE PROCEDURE migracion_synapse.dw.usp_recalcula_descuentos(IN p_periodo STRING)
LANGUAGE SQL
SQL SECURITY INVOKER
AS BEGIN
  DECLARE v_ini_mes DATE DEFAULT to_date(p_periodo || '01', 'yyyyMMdd');
  DECLARE v_fin_mes DATE DEFAULT last_day(to_date(p_periodo || '01', 'yyyyMMdd'));

  MERGE INTO migracion_synapse.dw.descuento_fidelizacion t
  USING (
    WITH cli AS (
      SELECT id_cliente,
             (year(v_ini_mes) * 12 + month(v_ini_mes)) - (year(fecha_alta) * 12 + month(fecha_alta)) AS meses   -- a dia 1 del mes
      FROM migracion_synapse.stg.cliente
      WHERE segmento IN ('RESIDENCIAL', 'PYME')
    ),
    fac AS (
      SELECT id_cliente, SUM(importe_total) AS fact
      FROM migracion_synapse.dw.factura_mensual WHERE periodo = p_periodo GROUP BY id_cliente
    ),
    inc AS (
      SELECT id_cliente, COUNT(*) AS n
      FROM migracion_synapse.stg.incidencia WHERE fecha_apertura >= date_add(v_fin_mes, -90) GROUP BY id_cliente
    ),
    cam AS (
      SELECT DISTINCT p.id_cliente
      FROM migracion_synapse.stg.solicitud_cambio s
      JOIN migracion_synapse.stg.punto_suministro p ON p.cups = s.cups
      WHERE s.estado = 'SOLICITADA'
    ),
    reglas AS (
      SELECT c.id_cliente,
             CASE WHEN cam.id_cliente IS NOT NULL                       THEN 20
                  WHEN c.meses >= 60 AND coalesce(inc.n, 0) >= 3        THEN least(round(coalesce(fac.fact, 0) * 0.10, 2), 15)
                  WHEN c.meses >= 120                                   THEN 5
                  ELSE 0 END AS descuento_eur,
             CASE WHEN cam.id_cliente IS NOT NULL                       THEN 'RETENCION_CAMBIO_COMERCIALIZADORA'
                  WHEN c.meses >= 60 AND coalesce(inc.n, 0) >= 3        THEN 'COMPENSACION_INCIDENCIAS'
                  WHEN c.meses >= 120                                   THEN 'FIDELIDAD_10_ANOS' END AS motivo
      FROM cli c
      LEFT JOIN fac ON fac.id_cliente = c.id_cliente
      LEFT JOIN inc ON inc.id_cliente = c.id_cliente
      LEFT JOIN cam ON cam.id_cliente = c.id_cliente
    )
    SELECT p_periodo AS periodo, id_cliente, CAST(descuento_eur AS DECIMAL(8,2)) AS descuento_eur, motivo
    FROM reglas WHERE descuento_eur > 0
  ) s
  ON t.periodo = s.periodo AND t.id_cliente = s.id_cliente
  WHEN MATCHED THEN UPDATE SET descuento_eur = s.descuento_eur, motivo = s.motivo, fecha_calculo = localtimestamp()
  WHEN NOT MATCHED THEN INSERT (periodo, id_cliente, descuento_eur, motivo, fecha_calculo)
    VALUES (s.periodo, s.id_cliente, s.descuento_eur, s.motivo, localtimestamp());

  INSERT INTO migracion_synapse.dw.log_carga (proceso, periodo, estado, filas, ts_log)
  SELECT 'USP_RECALCULADESCUENTOS', p_periodo, 'OK', COUNT(*), localtimestamp()
  FROM migracion_synapse.dw.descuento_fidelizacion WHERE periodo = p_periodo;
END;

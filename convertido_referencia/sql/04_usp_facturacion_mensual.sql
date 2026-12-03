-- Migrado desde Azure Synapse (DW comercial) - conversion de REFERENCIA · origen: dw.usp_FacturacionMensual
-- #Consumo y #Factura -> CTE · UPDATE ... FROM + INSERT ... WHERE NOT EXISTS -> un unico MERGE
-- DATEDIFF(DAY, ini, fin) -> datediff(fin, ini) · CONVERT(DATE, x, 112) -> to_date(x, 'yyyyMMdd')
CREATE OR REPLACE PROCEDURE migracion_synapse.dw.usp_facturacion_mensual(IN p_periodo STRING)
LANGUAGE SQL
SQL SECURITY INVOKER
AS BEGIN
  DECLARE v_ini   DATE DEFAULT to_date(p_periodo || '01', 'yyyyMMdd');
  DECLARE v_fin   DATE DEFAULT add_months(to_date(p_periodo || '01', 'yyyyMMdd'), 1);
  DECLARE v_dias  INT  DEFAULT datediff(add_months(to_date(p_periodo || '01', 'yyyyMMdd'), 1), to_date(p_periodo || '01', 'yyyyMMdd'));
  DECLARE v_filas INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    INSERT INTO migracion_synapse.dw.log_carga (proceso, periodo, estado, filas, ts_log)
    VALUES ('USP_FACTURACIONMENSUAL', p_periodo, 'ERROR', 0, localtimestamp());
    RESIGNAL;
  END;

  MERGE INTO migracion_synapse.dw.factura_mensual t
  USING (
    WITH consumo AS (
      SELECT cups,
             SUM(CASE WHEN periodo = 'P1' THEN consumo_kwh ELSE 0 END) AS kwh_p1,
             SUM(CASE WHEN periodo = 'P2' THEN consumo_kwh ELSE 0 END) AS kwh_p2,
             SUM(CASE WHEN periodo = 'P3' THEN consumo_kwh ELSE 0 END) AS kwh_p3
      FROM migracion_synapse.dw.consumo_diario
      WHERE fecha >= v_ini AND fecha < v_fin
      GROUP BY cups
    ),
    factura AS (
      SELECT p_periodo AS periodo, c.cups, ps.id_cliente, c.kwh_p1, c.kwh_p2, c.kwh_p3,
             CAST(round(c.kwh_p1 * cv.precio_p1 + c.kwh_p2 * cv.precio_p2 + c.kwh_p3 * cv.precio_p3, 2) AS DECIMAL(12,2)) AS importe_energia,
             CAST(round(ps.potencia_kw * v_dias * 0.0855, 2) AS DECIMAL(12,2)) AS importe_potencia
      FROM consumo c
      JOIN migracion_synapse.stg.punto_suministro ps ON ps.cups = c.cups
      JOIN migracion_synapse.dw.vw_contrato_vigente cv ON cv.cups = c.cups
    )
    SELECT f.*,
           CAST(round((f.importe_energia + f.importe_potencia) * 1.0511 * 1.21, 2) AS DECIMAL(12,2)) AS importe_total
    FROM factura f
  ) s
  ON t.periodo = s.periodo AND t.cups = s.cups
  WHEN MATCHED THEN UPDATE SET
    kwh_p1 = s.kwh_p1, kwh_p2 = s.kwh_p2, kwh_p3 = s.kwh_p3,
    importe_energia = s.importe_energia, importe_potencia = s.importe_potencia,
    importe_total = s.importe_total, fecha_calculo = localtimestamp()
  WHEN NOT MATCHED THEN INSERT
    (periodo, cups, id_cliente, kwh_p1, kwh_p2, kwh_p3, importe_energia, importe_potencia, importe_total, fecha_calculo)
    VALUES (s.periodo, s.cups, s.id_cliente, s.kwh_p1, s.kwh_p2, s.kwh_p3, s.importe_energia, s.importe_potencia,
            s.importe_total, localtimestamp());

  SET v_filas = (SELECT COUNT(*) FROM migracion_synapse.dw.factura_mensual WHERE periodo = p_periodo);

  INSERT INTO migracion_synapse.dw.log_carga (proceso, periodo, estado, filas, ts_log)
  VALUES ('USP_FACTURACIONMENSUAL', p_periodo, 'OK', v_filas, localtimestamp());
END;

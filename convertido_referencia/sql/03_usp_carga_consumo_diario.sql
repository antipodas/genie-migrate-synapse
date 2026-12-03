-- Migrado desde Azure Synapse (DW comercial) - conversion de REFERENCIA · origen: dw.usp_CargaConsumoDiario
-- CTAS a #ConsumoDia -> subconsulta · TRY/CATCH + THROW -> EXIT HANDLER + RESIGNAL · @@ROWCOUNT -> COUNT(*)
-- DATEPART(WEEKDAY) (DATEFIRST 7) -> dayofweek (1 = domingo, 7 = sabado) · OPTION (LABEL) -> eliminado
CREATE OR REPLACE PROCEDURE migracion_synapse.dw.usp_carga_consumo_diario(IN p_mes STRING)
LANGUAGE SQL
SQL SECURITY INVOKER
AS BEGIN
  DECLARE v_ini   DATE DEFAULT to_date(p_mes || '01', 'yyyyMMdd');
  DECLARE v_fin   DATE DEFAULT add_months(to_date(p_mes || '01', 'yyyyMMdd'), 1);
  DECLARE v_filas INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    INSERT INTO migracion_synapse.dw.log_carga (proceso, periodo, estado, filas, ts_log)
    VALUES ('USP_CARGACONSUMODIARIO', p_mes, 'ERROR', 0, localtimestamp());
    RESIGNAL;
  END;

  DELETE FROM migracion_synapse.dw.consumo_diario WHERE fecha >= v_ini AND fecha < v_fin;

  -- label original: usp_CargaConsumoDiario - CTAS / INSERT
  INSERT INTO migracion_synapse.dw.consumo_diario (cups, fecha, periodo, consumo_kwh, lecturas, fecha_proceso)
  SELECT cups, fecha, periodo, SUM(consumo_kwh), COUNT(*), localtimestamp()
  FROM (
    SELECT cups,
           CAST(fecha_hora AS DATE) AS fecha,
           CASE WHEN dayofweek(fecha_hora) IN (1, 7)                          THEN 'P3'
                WHEN hour(fecha_hora) BETWEEN 10 AND 13
                  OR hour(fecha_hora) BETWEEN 18 AND 21                       THEN 'P1'
                WHEN hour(fecha_hora) < 8                                     THEN 'P3'
                ELSE 'P2' END AS periodo,
           consumo_kwh
    FROM migracion_synapse.stg.curva_horaria
    WHERE fecha_hora >= CAST(v_ini AS TIMESTAMP_NTZ) AND fecha_hora < CAST(v_fin AS TIMESTAMP_NTZ)
      AND consumo_kwh >= 0                                   -- las lecturas negativas son erroneas
  ) c
  GROUP BY cups, fecha, periodo;

  SET v_filas = (SELECT COUNT(*) FROM migracion_synapse.dw.consumo_diario WHERE fecha >= v_ini AND fecha < v_fin);

  INSERT INTO migracion_synapse.dw.log_carga (proceso, periodo, estado, filas, ts_log)
  VALUES ('USP_CARGACONSUMODIARIO', p_mes, 'OK', v_filas, localtimestamp());
END;

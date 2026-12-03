-- (A) TRADUCCION LITERAL: lo que sale si el WHILE de Synapse se "traduce" tal cual (un bucle cliente a cliente).
-- Compila y da el resultado correcto... pero cada vuelta lanza 4 consultas + DELETE + INSERT contra Delta.
-- p_max_clientes solo existe para poder medirlo en la demo sin esperar horas.
-- Origen: source/synapse_dedicated_pool/05_usp_recalcula_descuentos.sql
CREATE OR REPLACE PROCEDURE migracion_synapse.dw.usp_recalcula_descuentos_literal(IN p_periodo STRING, IN p_max_clientes INT)
LANGUAGE SQL
SQL SECURITY INVOKER
AS BEGIN
  DECLARE v_ini_mes DATE DEFAULT to_date(p_periodo || '01', 'yyyyMMdd');
  DECLARE v_fin_mes DATE DEFAULT last_day(to_date(p_periodo || '01', 'yyyyMMdd'));
  DECLARE v_meses INT; DECLARE v_fact DECIMAL(12,2); DECLARE v_inc INT; DECLARE v_cambio INT;
  DECLARE v_desc DECIMAL(8,2); DECLARE v_motivo STRING;
  FOR r AS (SELECT id_cliente, fecha_alta FROM migracion_synapse.stg.cliente
            WHERE segmento IN ('RESIDENCIAL', 'PYME')
            ORDER BY id_cliente LIMIT p_max_clientes) DO
    SET v_meses = (year(v_ini_mes) * 12 + month(v_ini_mes)) - (year(r.fecha_alta) * 12 + month(r.fecha_alta));
    SET v_fact = (SELECT coalesce(SUM(importe_total), 0) FROM migracion_synapse.dw.factura_mensual
                  WHERE id_cliente = r.id_cliente AND periodo = p_periodo);
    SET v_inc = (SELECT COUNT(*) FROM migracion_synapse.stg.incidencia
                 WHERE id_cliente = r.id_cliente AND fecha_apertura >= date_add(v_fin_mes, -90));
    SET v_cambio = (SELECT COUNT(*) FROM migracion_synapse.stg.solicitud_cambio s
                    JOIN migracion_synapse.stg.punto_suministro p ON p.cups = s.cups
                    WHERE p.id_cliente = r.id_cliente AND s.estado = 'SOLICITADA');
    SET v_desc = 0;
    SET v_motivo = NULL;
    IF v_cambio > 0 THEN SET v_desc = 20; SET v_motivo = 'RETENCION_CAMBIO_COMERCIALIZADORA';
    ELSEIF v_meses >= 60 AND v_inc >= 3 THEN SET v_desc = least(round(v_fact * 0.10, 2), 15); SET v_motivo = 'COMPENSACION_INCIDENCIAS';
    ELSEIF v_meses >= 120 THEN SET v_desc = 5; SET v_motivo = 'FIDELIDAD_10_ANOS';
    END IF;
    IF v_desc > 0 THEN
      DELETE FROM migracion_synapse.dw.descuento_fidelizacion_literal WHERE periodo = p_periodo AND id_cliente = r.id_cliente;
      INSERT INTO migracion_synapse.dw.descuento_fidelizacion_literal (periodo, id_cliente, descuento_eur, motivo, fecha_calculo)
      VALUES (p_periodo, r.id_cliente, v_desc, v_motivo, localtimestamp());
    END IF;
  END FOR;
END;

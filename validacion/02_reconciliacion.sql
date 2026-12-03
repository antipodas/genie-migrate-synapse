-- =====================================================================
-- PASO 5.4 · ¿Da lo mismo? Paridad del codigo convertido (10 controles)
-- Cada control compara un objeto convertido con un calculo INDEPENDIENTE hecho directamente sobre el staging
-- (la curva horaria y los contratos), sin pasar por el codigo convertido. Ejecutar despues de la cadena mensual.
-- Todas las filas deben salir en OK. Tolerancias: acordadas con negocio ANTES de convertir (aqui, todas exactas).
-- =====================================================================
WITH
curva AS (
  SELECT cups, fecha_hora, consumo_kwh,
         CASE WHEN dayofweek(fecha_hora) NOT IN (1, 7)
               AND (hour(fecha_hora) BETWEEN 10 AND 13 OR hour(fecha_hora) BETWEEN 18 AND 21) THEN 1 ELSE 0 END AS es_punta,
         CASE WHEN dayofweek(fecha_hora) IN (1, 7) OR hour(fecha_hora) < 8 THEN 1 ELSE 0 END AS es_valle
  FROM migracion_synapse.stg.curva_horaria
  WHERE fecha_hora >= TIMESTAMP_NTZ'2026-09-01 00:00:00' AND fecha_hora < TIMESTAMP_NTZ'2026-10-01 00:00:00'
    AND consumo_kwh >= 0
),
vig AS (   -- contrato vigente calculado aparte: la carga mas reciente de cada CUPS
  SELECT cups, max_by(struct(precio_p1, precio_p2, precio_p3), fecha_carga) AS p, max_by(id_contrato, fecha_carga) AS id_contrato
  FROM migracion_synapse.stg.contrato WHERE fecha_fin IS NULL GROUP BY cups
),
fac_ref AS (
  SELECT k.cups, ps.id_cliente,
         CAST(round((CAST(round(k.p1 * v.p.precio_p1 + k.p2 * v.p.precio_p2 + k.p3 * v.p.precio_p3, 2) AS DECIMAL(12,2))
                   + CAST(round(ps.potencia_kw * 30 * 0.0855, 2) AS DECIMAL(12,2))) * 1.0511 * 1.21, 2) AS DECIMAL(12,2)) AS total
  FROM (SELECT cups, SUM(CASE WHEN es_punta = 1 THEN consumo_kwh ELSE 0 END) AS p1,
               SUM(CASE WHEN es_punta = 0 AND es_valle = 0 THEN consumo_kwh ELSE 0 END) AS p2,
               SUM(CASE WHEN es_valle = 1 THEN consumo_kwh ELSE 0 END) AS p3
        FROM curva GROUP BY cups) k
  JOIN migracion_synapse.stg.punto_suministro ps ON ps.cups = k.cups
  JOIN vig v ON v.cups = k.cups
),
desc_ref AS (
  SELECT c.id_cliente,
         CASE WHEN cam.id_cliente IS NOT NULL THEN 20
              WHEN c.meses >= 60 AND coalesce(inc.n, 0) >= 3 THEN least(round(coalesce(f.fact, 0) * 0.10, 2), 15)
              WHEN c.meses >= 120 THEN 5 ELSE 0 END AS eur
  FROM (SELECT id_cliente, (2026 * 12 + 9) - (year(fecha_alta) * 12 + month(fecha_alta)) AS meses
        FROM migracion_synapse.stg.cliente WHERE segmento IN ('RESIDENCIAL', 'PYME')) c
  LEFT JOIN (SELECT id_cliente, SUM(total) AS fact FROM fac_ref GROUP BY id_cliente) f ON f.id_cliente = c.id_cliente
  LEFT JOIN (SELECT id_cliente, COUNT(*) AS n FROM migracion_synapse.stg.incidencia
             WHERE fecha_apertura >= DATE'2026-07-02' GROUP BY id_cliente) inc ON inc.id_cliente = c.id_cliente
  LEFT JOIN (SELECT DISTINCT p.id_cliente FROM migracion_synapse.stg.solicitud_cambio s
             JOIN migracion_synapse.stg.punto_suministro p ON p.cups = s.cups WHERE s.estado = 'SOLICITADA') cam
         ON cam.id_cliente = c.id_cliente
),
controles AS (
  SELECT 1 AS n, 'vw_contrato_vigente: 1 fila por CUPS' AS control,
         (SELECT COUNT(*) FROM migracion_synapse.dw.vw_contrato_vigente) AS convertido,
         (SELECT COUNT(DISTINCT cups) FROM migracion_synapse.stg.contrato WHERE fecha_fin IS NULL) AS referencia, 0.0 AS tolerancia
  UNION ALL SELECT 2, 'vw_contrato_vigente: recargas resueltas (vale la ultima carga)',
         (SELECT COUNT(*) FROM migracion_synapse.dw.vw_contrato_vigente cv JOIN vig ON vig.cups = cv.cups AND vig.id_contrato = cv.id_contrato),
         (SELECT COUNT(*) FROM vig), 0.0
  UNION ALL SELECT 3, 'consumo_diario 202609: kWh totales',
         (SELECT SUM(consumo_kwh) FROM migracion_synapse.dw.consumo_diario WHERE fecha BETWEEN DATE'2026-09-01' AND DATE'2026-09-30'),
         (SELECT SUM(consumo_kwh) FROM curva), 0.0
  UNION ALL SELECT 4, 'consumo_diario 202609: kWh en punta (P1)',
         (SELECT SUM(consumo_kwh) FROM migracion_synapse.dw.consumo_diario WHERE periodo = 'P1' AND fecha BETWEEN DATE'2026-09-01' AND DATE'2026-09-30'),
         (SELECT SUM(consumo_kwh) FROM curva WHERE es_punta = 1), 0.0
  UNION ALL SELECT 5, 'consumo_diario 202609: lecturas validas (sin negativas)',
         (SELECT SUM(lecturas) FROM migracion_synapse.dw.consumo_diario WHERE fecha BETWEEN DATE'2026-09-01' AND DATE'2026-09-30'),
         (SELECT COUNT(*) FROM curva), 0.0
  UNION ALL SELECT 6, 'factura_mensual 202609: CUPS facturados',
         (SELECT COUNT(*) FROM migracion_synapse.dw.factura_mensual WHERE periodo = '202609'),
         (SELECT COUNT(*) FROM fac_ref), 0.0
  UNION ALL SELECT 7, 'factura_mensual 202609: facturacion total (EUR)',
         (SELECT SUM(importe_total) FROM migracion_synapse.dw.factura_mensual WHERE periodo = '202609'),
         (SELECT SUM(total) FROM fac_ref), 0.0
  UNION ALL SELECT 8, 'descuento_fidelizacion 202609: clientes con descuento',
         (SELECT COUNT(*) FROM migracion_synapse.dw.descuento_fidelizacion WHERE periodo = '202609'),
         (SELECT COUNT_IF(eur > 0) FROM desc_ref), 0.0
  UNION ALL SELECT 9, 'descuento_fidelizacion 202609: descuentos (EUR)',
         (SELECT SUM(descuento_eur) FROM migracion_synapse.dw.descuento_fidelizacion WHERE periodo = '202609'),
         (SELECT SUM(eur) FROM desc_ref), 0.0
  UNION ALL SELECT 10, 'vw_kpi_comercial: facturacion = suma de facturas',
         (SELECT SUM(facturacion) FROM migracion_synapse.dw.vw_kpi_comercial WHERE periodo = '202609'),
         (SELECT SUM(total) FROM fac_ref), 0.0
)
SELECT control,
       CAST(convertido AS DECIMAL(18,2)) AS convertido,
       CAST(referencia AS DECIMAL(18,2)) AS referencia,
       tolerancia,
       CASE WHEN abs(convertido - referencia) = 0 THEN 'OK'
            WHEN abs(convertido - referencia) <= tolerancia THEN 'OK (tolerancia)'
            ELSE 'KO' END AS resultado
FROM controles
ORDER BY n;

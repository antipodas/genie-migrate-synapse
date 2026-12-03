-- =====================================================================
-- Vistas de KPIs para Power BI (modelo "Comercial - Seguimiento mensual")
-- =====================================================================
CREATE VIEW dw.vw_KpiComercial
AS
SELECT  f.Periodo,
        ISNULL(cl.Provincia, 'SIN PROVINCIA')                                           AS Provincia,
        cl.Segmento,
        COUNT(DISTINCT f.IdCliente)                                                     AS Clientes,
        COUNT(*)                                                                        AS PuntosSuministro,
        SUM(f.KwhP1 + f.KwhP2 + f.KwhP3)                                                AS KwhTotal,
        SUM(f.ImporteTotal)                                                             AS Facturacion,
        CAST(100.0 * SUM(f.KwhP1) / NULLIF(SUM(f.KwhP1 + f.KwhP2 + f.KwhP3), 0) AS DECIMAL(5,2)) AS PctPunta,
        SUM(IIF(f.ImporteTotal > 300, 1, 0))                                            AS FacturasAltas
FROM    dw.FacturaMensual f
JOIN    stg.Cliente cl ON cl.IdCliente = f.IdCliente
GROUP BY f.Periodo, ISNULL(cl.Provincia, 'SIN PROVINCIA'), cl.Segmento;
GO

-- Ranking de grandes consumidores (informe antiguo de la direccion comercial)
CREATE VIEW dw.vw_TopConsumidores
AS
SELECT TOP 100
        f.Periodo, f.Cups, cl.Nombre, cl.Segmento,
        f.KwhP1 + f.KwhP2 + f.KwhP3 AS KwhTotal,
        f.ImporteTotal
FROM    dw.FacturaMensual f
JOIN    stg.Cliente cl ON cl.IdCliente = f.IdCliente
ORDER BY KwhTotal DESC;

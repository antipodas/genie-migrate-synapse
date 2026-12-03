-- =====================================================================
-- dw.vw_ContratoVigente: contrato en vigor de cada CUPS
-- Si un contrato se ha recargado (misma FechaInicio), vale la carga mas reciente.
-- La usan Power BI (informe comercial) y los procedimientos de facturacion.
-- =====================================================================
CREATE VIEW dw.vw_ContratoVigente
AS
SELECT  Cups,
        IdContrato,
        IdCliente,
        Producto,
        PrecioP1,
        PrecioP2,
        PrecioP3,
        FechaInicio
FROM (
        SELECT  c.*,
                ROW_NUMBER() OVER (PARTITION BY c.Cups
                                   ORDER BY c.FechaInicio DESC, c.FechaCarga DESC) AS rn
        FROM    stg.Contrato c
        WHERE   c.FechaFin IS NULL
     ) x
WHERE   x.rn = 1;

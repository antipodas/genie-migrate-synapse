-- =====================================================================
-- dw.usp_FacturacionMensual: factura del mes por CUPS
--   energia  = kWh de cada periodo x precio del contrato vigente
--   potencia = kW contratados x dias del mes x 0,0855 EUR/kW y dia
--   total    = (energia + potencia) x 1,0511 (impuesto electrico) x 1,21 (IVA)
-- Recalculable: actualiza las facturas que ya existen e inserta las nuevas (UPDATE ... FROM + INSERT NOT EXISTS).
-- =====================================================================
CREATE PROCEDURE dw.usp_FacturacionMensual @Periodo CHAR(6)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Ini   DATE = CONVERT(DATE, @Periodo + '01', 112);
    DECLARE @Fin   DATE = DATEADD(MONTH, 1, @Ini);
    DECLARE @Dias  INT  = DATEDIFF(DAY, @Ini, @Fin);
    DECLARE @Filas INT;

    BEGIN TRY
        IF OBJECT_ID('tempdb..#Consumo') IS NOT NULL DROP TABLE #Consumo;
        CREATE TABLE #Consumo
        WITH ( DISTRIBUTION = HASH(Cups), HEAP )
        AS
        SELECT  Cups,
                SUM(CASE WHEN Periodo = 'P1' THEN ConsumoKwh ELSE 0 END) AS KwhP1,
                SUM(CASE WHEN Periodo = 'P2' THEN ConsumoKwh ELSE 0 END) AS KwhP2,
                SUM(CASE WHEN Periodo = 'P3' THEN ConsumoKwh ELSE 0 END) AS KwhP3
        FROM    dw.ConsumoDiario
        WHERE   Fecha >= @Ini AND Fecha < @Fin
        GROUP BY Cups;

        IF OBJECT_ID('tempdb..#Factura') IS NOT NULL DROP TABLE #Factura;
        CREATE TABLE #Factura
        WITH ( DISTRIBUTION = HASH(Cups), HEAP )
        AS
        SELECT  @Periodo                                                                   AS Periodo,
                c.Cups,
                ps.IdCliente,
                c.KwhP1, c.KwhP2, c.KwhP3,
                CAST(ROUND(c.KwhP1 * cv.PrecioP1 + c.KwhP2 * cv.PrecioP2 + c.KwhP3 * cv.PrecioP3, 2) AS DECIMAL(12,2)) AS ImporteEnergia,
                CAST(ROUND(ps.PotenciaKw * @Dias * 0.0855, 2) AS DECIMAL(12,2))            AS ImportePotencia
        FROM    #Consumo c
        JOIN    stg.PuntoSuministro   ps ON ps.Cups = c.Cups
        JOIN    dw.vw_ContratoVigente cv ON cv.Cups = c.Cups;

        UPDATE  dw.FacturaMensual
        SET     KwhP1           = f.KwhP1,
                KwhP2           = f.KwhP2,
                KwhP3           = f.KwhP3,
                ImporteEnergia  = f.ImporteEnergia,
                ImportePotencia = f.ImportePotencia,
                ImporteTotal    = CAST(ROUND((f.ImporteEnergia + f.ImportePotencia) * 1.0511 * 1.21, 2) AS DECIMAL(12,2)),
                FechaCalculo    = GETDATE()
        FROM    #Factura f
        WHERE   dw.FacturaMensual.Periodo = f.Periodo
          AND   dw.FacturaMensual.Cups    = f.Cups;

        INSERT INTO dw.FacturaMensual
               (Periodo, Cups, IdCliente, KwhP1, KwhP2, KwhP3, ImporteEnergia, ImportePotencia, ImporteTotal, FechaCalculo)
        SELECT f.Periodo, f.Cups, f.IdCliente, f.KwhP1, f.KwhP2, f.KwhP3, f.ImporteEnergia, f.ImportePotencia,
               CAST(ROUND((f.ImporteEnergia + f.ImportePotencia) * 1.0511 * 1.21, 2) AS DECIMAL(12,2)),
               GETDATE()
        FROM   #Factura f
        WHERE  NOT EXISTS (SELECT 1 FROM dw.FacturaMensual t WHERE t.Periodo = f.Periodo AND t.Cups = f.Cups);

        SELECT @Filas = COUNT(*) FROM #Factura;

        INSERT INTO dw.LogCarga (Proceso, Periodo, Estado, Filas, TsLog)
        VALUES ('USP_FACTURACIONMENSUAL', @Periodo, 'OK', @Filas, GETDATE());
    END TRY
    BEGIN CATCH
        INSERT INTO dw.LogCarga (Proceso, Periodo, Estado, Filas, TsLog)
        VALUES ('USP_FACTURACIONMENSUAL', @Periodo, LEFT('ERROR: ' + ERROR_MESSAGE(), 200), 0, GETDATE());
        THROW;
    END CATCH
END;

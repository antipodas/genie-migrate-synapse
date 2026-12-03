-- =====================================================================
-- dw.usp_CargaConsumoDiario: agrega la curva horaria a consumo diario por periodo tarifario (2.0TD)
--   P1 punta: laborables 10-14 h y 18-22 h · P2 llano: laborables 8-10, 14-18 y 22-24 h
--   P3 valle: laborables 0-8 h y sabados y domingos completos   (festivos nacionales: fuera de alcance)
-- Patron Synapse: CTAS a tabla temporal distribuida + DELETE/INSERT del mes. Lo lanza el pipeline diario.
-- =====================================================================
CREATE PROCEDURE dw.usp_CargaConsumoDiario @Mes CHAR(6)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Ini   DATETIME2(0) = CONVERT(DATETIME2(0), @Mes + '01', 112);
    DECLARE @Fin   DATETIME2(0) = DATEADD(MONTH, 1, @Ini);
    DECLARE @Filas INT;

    BEGIN TRY
        IF OBJECT_ID('tempdb..#ConsumoDia') IS NOT NULL DROP TABLE #ConsumoDia;

        CREATE TABLE #ConsumoDia
        WITH ( DISTRIBUTION = HASH(Cups), HEAP )
        AS
        SELECT  Cups,
                CAST(FechaHora AS DATE) AS Fecha,
                CASE WHEN DATEPART(WEEKDAY, FechaHora) IN (1, 7)                   THEN 'P3'   -- DATEFIRST 7: 1 = domingo, 7 = sabado
                     WHEN DATEPART(HOUR, FechaHora) BETWEEN 10 AND 13
                       OR DATEPART(HOUR, FechaHora) BETWEEN 18 AND 21               THEN 'P1'
                     WHEN DATEPART(HOUR, FechaHora) < 8                             THEN 'P3'
                     ELSE 'P2' END          AS Periodo,
                SUM(ConsumoKwh)             AS ConsumoKwh,
                COUNT(*)                    AS Lecturas
        FROM    stg.CurvaHoraria
        WHERE   FechaHora >= @Ini AND FechaHora < @Fin
          AND   ConsumoKwh >= 0                                 -- las lecturas negativas son erroneas
        GROUP BY Cups,
                 CAST(FechaHora AS DATE),
                 CASE WHEN DATEPART(WEEKDAY, FechaHora) IN (1, 7)                   THEN 'P3'
                      WHEN DATEPART(HOUR, FechaHora) BETWEEN 10 AND 13
                        OR DATEPART(HOUR, FechaHora) BETWEEN 18 AND 21              THEN 'P1'
                      WHEN DATEPART(HOUR, FechaHora) < 8                            THEN 'P3'
                      ELSE 'P2' END
        OPTION ( LABEL = 'usp_CargaConsumoDiario - CTAS' );

        DELETE FROM dw.ConsumoDiario WHERE Fecha >= @Ini AND Fecha < @Fin;

        INSERT INTO dw.ConsumoDiario (Cups, Fecha, Periodo, ConsumoKwh, Lecturas, FechaProceso)
        SELECT Cups, Fecha, Periodo, ConsumoKwh, Lecturas, GETDATE()
        FROM   #ConsumoDia
        OPTION ( LABEL = 'usp_CargaConsumoDiario - INSERT' );

        SET @Filas = @@ROWCOUNT;

        INSERT INTO dw.LogCarga (Proceso, Periodo, Estado, Filas, TsLog)
        VALUES ('USP_CARGACONSUMODIARIO', @Mes, 'OK', @Filas, GETDATE());
    END TRY
    BEGIN CATCH
        INSERT INTO dw.LogCarga (Proceso, Periodo, Estado, Filas, TsLog)
        VALUES ('USP_CARGACONSUMODIARIO', @Mes, LEFT('ERROR: ' + ERROR_MESSAGE(), 200), 0, GETDATE());
        THROW;
    END CATCH
END;

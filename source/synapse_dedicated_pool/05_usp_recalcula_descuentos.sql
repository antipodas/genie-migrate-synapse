-- =====================================================================
-- dw.usp_RecalculaDescuentos: descuento de fidelizacion del mes, cliente a cliente
-- El dedicated SQL pool no tiene cursores: se recorre una tabla temporal numerada con WHILE.
-- Reglas (por orden):
--   1. Tiene una solicitud de cambio de comercializadora pendiente -> 20 EUR (RETENCION_CAMBIO_COMERCIALIZADORA)
--   2. 60 meses o mas de antiguedad (a dia 1 del mes) y 3 o mas incidencias en 90 dias -> 10% de su factura del mes, maximo 15 EUR
--   3. 120 meses o mas de antiguedad -> 5 EUR (FIDELIDAD_10_ANOS)
-- Tarda unas 3 horas cada mes: es el proceso que mas tiempo consume del pipeline mensual.
-- =====================================================================
CREATE PROCEDURE dw.usp_RecalculaDescuentos @Periodo CHAR(6)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @IniMes    DATE = CONVERT(DATE, @Periodo + '01', 112);
    DECLARE @FinMes    DATE = EOMONTH(@IniMes);
    DECLARE @i         INT  = 1;
    DECLARE @n         INT;
    DECLARE @IdCliente INT;
    DECLARE @FechaAlta DATE;
    DECLARE @Meses     INT;
    DECLARE @Fact      DECIMAL(12,2);
    DECLARE @Inc       INT;
    DECLARE @Cambio    INT;
    DECLARE @Desc      DECIMAL(8,2);
    DECLARE @Motivo    NVARCHAR(40);

    IF OBJECT_ID('tempdb..#Clientes') IS NOT NULL DROP TABLE #Clientes;
    CREATE TABLE #Clientes
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
    AS
    SELECT ROW_NUMBER() OVER (ORDER BY IdCliente) AS Fila, IdCliente, FechaAlta
    FROM   stg.Cliente
    WHERE  Segmento IN ('RESIDENCIAL', 'PYME');

    SELECT @n = COUNT(*) FROM #Clientes;

    WHILE @i <= @n
    BEGIN
        SELECT @IdCliente = IdCliente, @FechaAlta = FechaAlta FROM #Clientes WHERE Fila = @i;

        SET @Meses = DATEDIFF(MONTH, @FechaAlta, @IniMes);       -- antiguedad a dia 1 del mes

        SELECT @Fact = ISNULL(SUM(ImporteTotal), 0)
        FROM   dw.FacturaMensual
        WHERE  IdCliente = @IdCliente AND Periodo = @Periodo;

        SELECT @Inc = COUNT(*)
        FROM   stg.Incidencia
        WHERE  IdCliente = @IdCliente AND FechaApertura >= DATEADD(DAY, -90, @FinMes);

        SELECT @Cambio = COUNT(*)
        FROM   stg.SolicitudCambio s
        JOIN   stg.PuntoSuministro p ON p.Cups = s.Cups
        WHERE  p.IdCliente = @IdCliente AND s.Estado = 'SOLICITADA';

        SET @Desc   = 0;
        SET @Motivo = NULL;
        IF @Cambio > 0
            SELECT @Desc = 20, @Motivo = 'RETENCION_CAMBIO_COMERCIALIZADORA';
        ELSE IF @Meses >= 60 AND @Inc >= 3
            SELECT @Desc = IIF(ROUND(@Fact * 0.10, 2) > 15, 15, ROUND(@Fact * 0.10, 2)), @Motivo = 'COMPENSACION_INCIDENCIAS';
        ELSE IF @Meses >= 120
            SELECT @Desc = 5, @Motivo = 'FIDELIDAD_10_ANOS';

        IF @Desc > 0
        BEGIN
            DELETE FROM dw.DescuentoFidelizacion WHERE Periodo = @Periodo AND IdCliente = @IdCliente;
            INSERT INTO dw.DescuentoFidelizacion (Periodo, IdCliente, DescuentoEur, Motivo, FechaCalculo)
            VALUES (@Periodo, @IdCliente, @Desc, @Motivo, GETDATE());
        END

        SET @i = @i + 1;
    END

    INSERT INTO dw.LogCarga (Proceso, Periodo, Estado, Filas, TsLog)
    SELECT 'USP_RECALCULADESCUENTOS', @Periodo, 'OK', COUNT(*), GETDATE()
    FROM   dw.DescuentoFidelizacion WHERE Periodo = @Periodo;
END;

-- =====================================================================
-- Comercializadora (FICTICIA) - Azure Synapse Analytics, dedicated SQL pool "sqldwcomercial"
-- DDL del staging (stg) y del data warehouse comercial (dw)
-- =====================================================================
CREATE SCHEMA stg;
GO
CREATE SCHEMA dw;
GO

CREATE TABLE stg.Cliente
(
    IdCliente   INT            NOT NULL,
    Nif         NVARCHAR(12)   NOT NULL,
    Nombre      NVARCHAR(100)  NOT NULL,
    Segmento    NVARCHAR(20)   NOT NULL,   -- RESIDENCIAL / PYME / EMPRESA
    Provincia   NVARCHAR(30)   NULL,
    FechaAlta   DATE           NOT NULL
)
WITH ( DISTRIBUTION = REPLICATE, CLUSTERED COLUMNSTORE INDEX );

CREATE TABLE stg.PuntoSuministro
(
    Cups        NVARCHAR(22)   NOT NULL,
    IdCliente   INT            NOT NULL,
    Tarifa      NVARCHAR(10)   NOT NULL,   -- peaje de acceso (2.0TD)
    PotenciaKw  DECIMAL(8,3)   NOT NULL,
    Provincia   NVARCHAR(30)   NULL,
    FechaAlta   DATE           NOT NULL
)
WITH ( DISTRIBUTION = HASH(Cups), CLUSTERED COLUMNSTORE INDEX );

CREATE TABLE stg.Contrato
(
    IdContrato  INT            NOT NULL,
    Cups        NVARCHAR(22)   NOT NULL,
    IdCliente   INT            NOT NULL,
    Producto    NVARCHAR(40)   NOT NULL,
    PrecioP1    DECIMAL(10,6)  NOT NULL,   -- EUR/kWh punta
    PrecioP2    DECIMAL(10,6)  NOT NULL,   -- EUR/kWh llano
    PrecioP3    DECIMAL(10,6)  NOT NULL,   -- EUR/kWh valle
    FechaInicio DATE           NOT NULL,
    FechaFin    DATE           NULL,
    FechaCarga  DATETIME2(0)   NOT NULL
)
WITH ( DISTRIBUTION = HASH(Cups), CLUSTERED COLUMNSTORE INDEX );

CREATE TABLE stg.CurvaHoraria
(
    Cups        NVARCHAR(22)   NOT NULL,
    FechaHora   DATETIME2(0)   NOT NULL,
    ConsumoKwh  DECIMAL(10,3)  NOT NULL
)
WITH
(
    DISTRIBUTION = HASH(Cups),
    CLUSTERED COLUMNSTORE INDEX,
    PARTITION ( FechaHora RANGE RIGHT FOR VALUES ('2026-07-01', '2026-08-01', '2026-09-01', '2026-10-01') )
);

CREATE TABLE stg.Incidencia
(
    IdIncidencia  INT          NOT NULL,
    IdCliente     INT          NOT NULL,
    Tipo          NVARCHAR(20) NOT NULL,
    FechaApertura DATE         NOT NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED COLUMNSTORE INDEX );

CREATE TABLE stg.SolicitudCambio
(
    IdSolicitud    INT          NOT NULL,
    Cups           NVARCHAR(22) NOT NULL,
    Estado         NVARCHAR(15) NOT NULL,   -- SOLICITADA / RECHAZADA / COMPLETADA
    FechaSolicitud DATE         NOT NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );

CREATE TABLE dw.ConsumoDiario
(
    Cups         NVARCHAR(22)  NOT NULL,
    Fecha        DATE          NOT NULL,
    Periodo      CHAR(2)       NOT NULL,   -- P1 punta / P2 llano / P3 valle
    ConsumoKwh   DECIMAL(14,3) NOT NULL,
    Lecturas     INT           NOT NULL,
    FechaProceso DATETIME2(0)  NOT NULL
)
WITH
(
    DISTRIBUTION = HASH(Cups),
    CLUSTERED COLUMNSTORE INDEX,
    PARTITION ( Fecha RANGE RIGHT FOR VALUES ('2026-07-01', '2026-08-01', '2026-09-01', '2026-10-01') )
);

CREATE TABLE dw.FacturaMensual
(
    Periodo         CHAR(6)       NOT NULL,   -- AAAAMM
    Cups            NVARCHAR(22)  NOT NULL,
    IdCliente       INT           NOT NULL,
    KwhP1           DECIMAL(14,3) NOT NULL,
    KwhP2           DECIMAL(14,3) NOT NULL,
    KwhP3           DECIMAL(14,3) NOT NULL,
    ImporteEnergia  DECIMAL(12,2) NOT NULL,
    ImportePotencia DECIMAL(12,2) NOT NULL,
    ImporteTotal    DECIMAL(12,2) NOT NULL,   -- con impuesto electrico (5,11%) e IVA (21%)
    FechaCalculo    DATETIME2(0)  NOT NULL
)
WITH ( DISTRIBUTION = HASH(Cups), CLUSTERED COLUMNSTORE INDEX );

CREATE TABLE dw.DescuentoFidelizacion
(
    Periodo      CHAR(6)       NOT NULL,
    IdCliente    INT           NOT NULL,
    DescuentoEur DECIMAL(8,2)  NOT NULL,
    Motivo       NVARCHAR(40)  NOT NULL,
    FechaCalculo DATETIME2(0)  NOT NULL
)
WITH ( DISTRIBUTION = HASH(IdCliente), CLUSTERED COLUMNSTORE INDEX );

CREATE TABLE dw.LogCarga
(
    IdLog     INT IDENTITY(1,1) NOT NULL,
    Proceso   NVARCHAR(60)      NOT NULL,
    Periodo   CHAR(6)           NULL,
    Estado    NVARCHAR(200)     NOT NULL,
    Filas     INT               NULL,
    TsLog     DATETIME2(0)      NOT NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );

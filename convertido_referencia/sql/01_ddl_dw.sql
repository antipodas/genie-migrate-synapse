-- Migrado desde Azure Synapse (DW comercial) - conversion de REFERENCIA (manual, desplegada y reconciliada)
-- Origen: source/synapse_dedicated_pool/01_ddl_dw_comercial.sql (solo el esquema dw: el stg llega con la carga de datos)
-- DISTRIBUTION / COLUMNSTORE / HEAP -> eliminados · PARTITION + HASH -> CLUSTER BY · DATETIME2 -> TIMESTAMP_NTZ
-- IDENTITY(1,1) -> GENERATED ALWAYS AS IDENTITY · PascalCase -> snake_case
CREATE SCHEMA IF NOT EXISTS migracion_synapse.dw;

CREATE TABLE IF NOT EXISTS migracion_synapse.dw.consumo_diario (
  cups          STRING        NOT NULL,
  fecha         DATE          NOT NULL,
  periodo       STRING        NOT NULL COMMENT 'P1 punta / P2 llano / P3 valle',
  consumo_kwh   DECIMAL(14,3) NOT NULL,
  lecturas      INT           NOT NULL,
  fecha_proceso TIMESTAMP_NTZ NOT NULL
) CLUSTER BY (fecha, cups);

CREATE TABLE IF NOT EXISTS migracion_synapse.dw.factura_mensual (
  periodo          STRING        NOT NULL COMMENT 'AAAAMM',
  cups             STRING        NOT NULL,
  id_cliente       INT           NOT NULL,
  kwh_p1           DECIMAL(14,3) NOT NULL,
  kwh_p2           DECIMAL(14,3) NOT NULL,
  kwh_p3           DECIMAL(14,3) NOT NULL,
  importe_energia  DECIMAL(12,2) NOT NULL,
  importe_potencia DECIMAL(12,2) NOT NULL,
  importe_total    DECIMAL(12,2) NOT NULL COMMENT 'con impuesto electrico (5,11%) e IVA (21%)',
  fecha_calculo    TIMESTAMP_NTZ NOT NULL
) CLUSTER BY (cups);

CREATE TABLE IF NOT EXISTS migracion_synapse.dw.descuento_fidelizacion (
  periodo       STRING        NOT NULL,
  id_cliente    INT           NOT NULL,
  descuento_eur DECIMAL(8,2)  NOT NULL,
  motivo        STRING        NOT NULL,
  fecha_calculo TIMESTAMP_NTZ NOT NULL
) CLUSTER BY (id_cliente);

CREATE TABLE IF NOT EXISTS migracion_synapse.dw.log_carga (
  id_log  BIGINT GENERATED ALWAYS AS IDENTITY,
  proceso STRING        NOT NULL,
  periodo STRING,
  estado  STRING        NOT NULL,
  filas   INT,
  ts_log  TIMESTAMP_NTZ NOT NULL
);

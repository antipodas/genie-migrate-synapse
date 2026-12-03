-- Tabla de resultados de la version A (traduccion literal), para poder compararla con la B sin pisarse
CREATE TABLE IF NOT EXISTS migracion_synapse.dw.descuento_fidelizacion_literal (
  periodo       STRING        NOT NULL,
  id_cliente    INT           NOT NULL,
  descuento_eur DECIMAL(8,2)  NOT NULL,
  motivo        STRING        NOT NULL,
  fecha_calculo TIMESTAMP_NTZ NOT NULL
) CLUSTER BY (id_cliente);

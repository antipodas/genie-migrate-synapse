-- Ejecuta la cadena mensual convertida (lo que hace el pipeline de Synapse) para septiembre de 2026
CALL migracion_synapse.dw.usp_carga_consumo_diario('202609');
CALL migracion_synapse.dw.usp_facturacion_mensual('202609');
CALL migracion_synapse.dw.usp_recalcula_descuentos('202609');
SELECT proceso, periodo, estado, filas FROM migracion_synapse.dw.log_carga ORDER BY ts_log DESC, id_log DESC LIMIT 3;

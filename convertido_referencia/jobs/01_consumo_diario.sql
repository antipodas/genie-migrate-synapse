-- Tarea del job: consumo diario del mes (antes: actividad SqlPoolStoredProcedure sp_CargaConsumoDiario)
CALL migracion_synapse.dw.usp_carga_consumo_diario(:mes);

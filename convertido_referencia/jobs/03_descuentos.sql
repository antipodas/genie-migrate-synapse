-- Tarea del job: descuentos de fidelizacion (antes: sp_RecalculaDescuentos, ~3 h en Synapse)
CALL migracion_synapse.dw.usp_recalcula_descuentos(:mes);

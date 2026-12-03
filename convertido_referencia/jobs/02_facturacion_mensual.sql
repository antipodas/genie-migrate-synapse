-- Tarea del job: facturacion del mes (antes: sp_FacturacionMensual, dentro de If_CierreDeMes)
CALL migracion_synapse.dw.usp_facturacion_mensual(:mes);

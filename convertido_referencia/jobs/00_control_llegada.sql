-- Tarea del job: control de llegada de datos (antes: Copy_Contratos_Informacional por el SHIR).
-- En produccion la ingesta la hace Lakeflow Connect o Auto Loader; aqui se comprueba que ha llegado la curva del mes.
SELECT assert_true(COUNT(*) > 0, 'No ha llegado la curva horaria del mes') AS curva_del_mes_recibida
FROM migracion_synapse.stg.curva_horaria
WHERE date_format(fecha_hora, 'yyyyMM') = :mes;

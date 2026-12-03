# Databricks notebook source
# MAGIC %md
# MAGIC # nb_calidad_curvas (migrado desde el Spark pool de Synapse)
# MAGIC Calidad de la curva horaria del mes: por CUPS, lecturas esperadas frente a recibidas, huecos y lecturas negativas.
# MAGIC Escribe `migracion_synapse.dw.calidad_curvas`. Los CUPS con completitud < 99,5% o con lecturas negativas van al
# MAGIC informe de incidencias de lectura.
# MAGIC
# MAGIC **Que ha cambiado respecto al notebook de Synapse** (skill `migracion-synapse`, regla 6):
# MAGIC - celda de parametros -> `dbutils.widgets`
# MAGIC - `mssparkutils` -> `dbutils`; sin claves de cuenta en el codigo (el acceso lo gobierna Unity Catalog)
# MAGIC - `spark.read.synapsesql(...)` / `.write.synapsesql(...)` -> `spark.table(...)` / `saveAsTable(...)` en Unity Catalog
# MAGIC - rutas `abfss://curated@...` -> tabla de Unity Catalog; columnas PascalCase -> snake_case
# MAGIC - la logica de negocio, igual

# COMMAND ----------

dbutils.widgets.text("mes", "202609")
mes = dbutils.widgets.get("mes")

# COMMAND ----------

from pyspark.sql import functions as F
import json

ini = f"{mes[:4]}-{mes[4:]}-01"
curva = (spark.table("migracion_synapse.stg.curva_horaria")
         .where((F.col("fecha_hora") >= F.lit(ini).cast("timestamp_ntz"))
                & (F.col("fecha_hora") < F.add_months(F.lit(ini), 1).cast("timestamp_ntz"))))
cups = spark.table("migracion_synapse.stg.punto_suministro").select("cups")
horas_mes = spark.sql(f"SELECT CAST((unix_timestamp(add_months(DATE'{ini}', 1)) - unix_timestamp(DATE'{ini}')) / 3600 AS INT) AS h").first().h

# COMMAND ----------

lecturas = (curva.groupBy("cups")
            .agg(F.count("*").alias("recibidas"),
                 F.sum(F.when(F.col("consumo_kwh") < 0, 1).otherwise(0)).alias("negativas")))

calidad = (cups.join(lecturas, "cups", "left")
           .fillna(0, ["recibidas", "negativas"])
           .withColumn("periodo", F.lit(mes))
           .withColumn("esperadas", F.lit(horas_mes))
           .withColumn("huecos", F.col("esperadas") - F.col("recibidas"))
           .withColumn("pct_completitud", F.round(100 * F.col("recibidas") / F.col("esperadas"), 2))
           .withColumn("estado", F.when((F.col("pct_completitud") < 99.5) | (F.col("negativas") > 0), "REVISAR").otherwise("OK"))
           .select("periodo", "cups", "esperadas", "recibidas", "huecos", "negativas", "pct_completitud", "estado"))

# COMMAND ----------

(calidad.write.mode("overwrite").option("overwriteSchema", "true")
        .saveAsTable("migracion_synapse.dw.calidad_curvas"))

# COMMAND ----------

resultado = spark.table("migracion_synapse.dw.calidad_curvas")
display(resultado.where("estado = 'REVISAR'").orderBy("pct_completitud"))
resumen = {r["estado"]: r["count"] for r in resultado.groupBy("estado").count().collect()}
dbutils.notebook.exit(json.dumps(resumen))

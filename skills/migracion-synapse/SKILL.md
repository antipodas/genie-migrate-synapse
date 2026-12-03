---
name: migracion-synapse
description: "Reglas para migrar a Databricks el DW comercial de Azure Synapse (dedicated SQL pool en T-SQL, esquemas stg y dw; y notebooks PySpark de los Spark pools), con destino el catalogo migracion_synapse de Unity Catalog. Aplicar SOLO cuando el codigo de origen sea T-SQL de Synapse o un notebook de Synapse, en un Migration Project o con Genie Code."
---

# Reglas de migracion: DW comercial (Azure Synapse) -> Databricks

Aplica SIEMPRE estas reglas al convertir codigo del Synapse comercial (T-SQL del dedicated SQL pool o notebooks
PySpark de los Spark pools). Son los estandares de la plataforma de datos: si una regla choca con la conversion por
defecto, manda la regla.

## 1. Nombres y Unity Catalog
- Nombres SIEMPRE de tres partes en el catalogo `migracion_synapse`:
  - `stg.<Tabla>` -> `migracion_synapse.stg.<tabla>`; `dw.<Objeto>` -> `migracion_synapse.dw.<objeto>`.
  - `sqldwcomercial.<esquema>.<Tabla>` (nombre del pool delante) -> igual: `migracion_synapse.<esquema>.<tabla>`.
- PascalCase -> snake_case en tablas, columnas, vistas y procedimientos, sin corchetes ni comillas:
  `CurvaHoraria` -> `curva_horaria`, `IdCliente` -> `id_cliente`, `KwhP1` -> `kwh_p1`, `PrecioP1` -> `precio_p1`,
  `vw_ContratoVigente` -> `vw_contrato_vigente`, `usp_FacturacionMensual` -> `usp_facturacion_mensual`.
- Parametros `@Periodo` -> `p_periodo`; variables `@Filas` -> `v_filas` (snake_case con prefijo).

## 2. Tipos de datos
- `NVARCHAR(n)`, `VARCHAR(n)`, `NCHAR(n)`, `CHAR(n)` -> `STRING`.
- `DATETIME2(n)`, `DATETIME`, `SMALLDATETIME` -> `TIMESTAMP_NTZ` (en Synapse no llevan zona horaria: no uses `TIMESTAMP`).
- `BIT` -> `BOOLEAN`; `MONEY` -> `DECIMAL(19,4)`; `TINYINT` -> `TINYINT`; `UNIQUEIDENTIFIER` -> `STRING`.
- `DECIMAL(p,s)` / `NUMERIC(p,s)` -> `DECIMAL(p,s)` (mismos p y s).

## 3. DDL fisico
- `WITH (DISTRIBUTION = HASH(x) | ROUND_ROBIN | REPLICATE, CLUSTERED COLUMNSTORE INDEX | HEAP)`: eliminar.
  Si habia `HASH(x)` o `PARTITION (col RANGE ...)`, usa `CLUSTER BY (col_particion, x)` (liquid clustering).
- `PARTITION (... RANGE RIGHT FOR VALUES ...)`: no se migra como particion; la columna va la primera en `CLUSTER BY`.
- `IDENTITY(1,1)` -> `BIGINT GENERATED ALWAYS AS IDENTITY`. Las estadisticas (`CREATE STATISTICS`) e indices: eliminar.
- `CREATE SCHEMA x; GO` -> `CREATE SCHEMA IF NOT EXISTS migracion_synapse.x`. Los `GO` se eliminan.
- Tablas: `CREATE TABLE IF NOT EXISTS`. Vistas: `CREATE OR REPLACE VIEW`.

## 4. Procedimientos y logica
- `CREATE PROCEDURE dw.usp_X @P CHAR(6) AS BEGIN ... END` ->
  `CREATE OR REPLACE PROCEDURE migracion_synapse.dw.usp_x(IN p_p STRING) LANGUAGE SQL SQL SECURITY INVOKER AS BEGIN ... END`.
- `SET NOCOUNT ON`, `OPTION (LABEL = ...)`: eliminar (deja el label como comentario).
- `DECLARE @x TIPO = valor` -> `DECLARE v_x TIPO DEFAULT valor`.
- Tablas temporales `#tmp` (CTAS `CREATE TABLE #t WITH (...) AS SELECT`) -> CTE (`WITH`) o subconsulta dentro de la sentencia
  que la usa. NUNCA crear tablas fisicas auxiliares.
- `UPDATE t SET ... FROM #f WHERE t.k = f.k` + `INSERT ... WHERE NOT EXISTS` -> un unico `MERGE INTO`.
- `DELETE` del periodo + `INSERT` (recarga de un mes): se mantiene tal cual (`DELETE FROM ... WHERE`; `INSERT INTO ... SELECT`).
- `BEGIN TRY ... END TRY BEGIN CATCH ... THROW; END CATCH` ->
  `DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN <insert en log_carga>; RESIGNAL; END;` al principio del bloque.
- `@@ROWCOUNT` -> contar con una consulta (`SELECT COUNT(*) ...`) sobre lo que se acaba de cargar.
- `ERROR_MESSAGE()` -> mensaje fijo `'ERROR'` en el log (el error original lo propaga `RESIGNAL`).

## 4.b Patron OBLIGATORIO para bucles fila a fila (`WHILE` sobre una tabla numerada, o cursores)
- NUNCA traduzcas un `WHILE` que recorre filas a un `WHILE`/`FOR` de SQL scripting: en un motor distribuido cada vuelta
  lanza consultas completas y el proceso pasa de minutos a horas.
- Reescribelo EN CONJUNTOS: un `WITH` por cada `SELECT ... INTO @var` del bucle (agregado por la clave del bucle, p. ej.
  `GROUP BY id_cliente`), `LEFT JOIN` de todos a la poblacion del bucle, las reglas `IF/ELSE IF` como un `CASE` en el MISMO
  orden, y una UNICA escritura final (`MERGE INTO` por la clave). Si el original hace `DELETE`+`INSERT` por fila, usa `MERGE`.
- El procedimiento conserva el nombre original en snake_case (p. ej. `migracion_synapse.dw.usp_recalcula_descuentos`).

## 5. Funciones y semantica (ojo: no basta con que compile)
- `ISNULL(a, b)` -> `coalesce(a, b)`; `IIF(c, a, b)` -> `CASE WHEN c THEN a ELSE b END`; `NULLIF` igual.
- `GETDATE()` / `SYSDATETIME()` -> `localtimestamp()` (devuelve `TIMESTAMP_NTZ`, como `DATETIME2`); `CAST(x AS DATE)` igual.
- `CONVERT(DATE, @P + '01', 112)` -> `to_date(p_p || '01', 'yyyyMMdd')`; `CONVERT(CHAR(6), f, 112)` -> `date_format(f, 'yyyyMM')`.
- `EOMONTH(f)` -> `last_day(f)`; `DATEADD(MONTH, n, f)` -> `add_months(f, n)`; `DATEADD(DAY, n, f)` -> `date_add(f, n)`.
- `DATEDIFF(DAY, a, b)` -> `datediff(b, a)` (atencion al orden).
- `DATEDIFF(MONTH, a, b)` cuenta CAMBIOS DE MES, no meses completos. Conviertelo SIEMPRE como
  `(year(b) * 12 + month(b)) - (year(a) * 12 + month(a))`. NO uses `months_between`, `timestampdiff` ni `datediff(MONTH, ...)`:
  dan otro resultado y cambian quien cumple las reglas de antiguedad.
- `DATEPART(WEEKDAY, f)` (DATEFIRST 7: 1 = domingo, 7 = sabado) -> `dayofweek(f)` (misma numeracion).
  `DATEPART(HOUR, f)` -> `hour(f)`; `DATEPART(MONTH, f)` -> `month(f)`.
- `ROUND(x, 2)` igual. `TOP n ... ORDER BY` -> `ORDER BY ... LIMIT n`. Concatenacion con `+` -> `||`. `LEN` -> `length`.
- `LEFT(s, n)` -> `left(s, n)`. `CROSS APPLY` -> `LATERAL` o `JOIN`.
- En `GROUP BY` se puede usar la posicion o el alias; no repitas el `CASE` entero.

## 6. Notebooks de los Spark pools (PySpark) -> notebooks de Databricks
- `from notebookutils import mssparkutils`: eliminar. `mssparkutils.fs.*` -> `dbutils.fs.*`;
  `mssparkutils.notebook.exit/run` -> `dbutils.notebook.exit/run`; `mssparkutils.credentials.getSecret(kv, clave, ls)` ->
  `dbutils.secrets.get(scope="kv-datos-comercial", key=clave)`.
- Claves de cuenta (`spark.conf.set("fs.azure.account.key...")`): eliminar. El acceso al lago lo da Unity Catalog
  (external locations); no se gestionan claves en el codigo.
- `spark.read.synapsesql("sqldwcomercial.<esq>.<Tabla>")` -> `spark.table("migracion_synapse.<esq>.<tabla>")`;
  `df.write...synapsesql("...")` -> `df.write.mode(...).saveAsTable("migracion_synapse.<esq>.<tabla>")`.
- Rutas `abfss://curated@.../comercial/<tabla>/` en Delta -> tabla de Unity Catalog `migracion_synapse.<esq>.<tabla>`;
  ficheros de entrada en `abfss://raw@...` -> volumen `/Volumes/migracion_synapse/aterrizaje/<volumen>/...`.
- Celda de parametros (tag `parameters`) -> `dbutils.widgets.text("nombre", "valor por defecto")` + `dbutils.widgets.get`.
- Magics `%%sql` / `%%pyspark` -> `%sql` / `%python`. Columnas PascalCase -> snake_case (regla 1).
- Mismo resultado: no cambies la logica de negocio; si algo no tiene equivalente, deja `# TODO revisar:` con el motivo.

## 7. Pipelines de Synapse (orquestacion)
- Los pipelines (`pl_*.json`) NO se convierten linea a linea: se redisenan como un Lakeflow Job.
  `SynapseNotebook` -> tarea de notebook; `SqlPoolStoredProcedure` -> tarea SQL con `CALL`; `IfCondition` -> tarea de
  condicion; `dependsOn` -> `depends_on`; `ScheduleTrigger` -> `schedule` (Europe/Madrid); `WebActivity` de aviso ->
  notificaciones del job. `Copy` desde una base de datos por el SHIR -> Lakeflow Connect (o la carga de extractos).

## 8. Estilo
- Cabecera: `-- Migrado desde Azure Synapse (DW comercial) con Genie Migrate` + nombre del objeto original.
- Conserva los comentarios de negocio originales en castellano.

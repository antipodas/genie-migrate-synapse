# Guía paso a paso

Esta guía te lleva de cero a tener la demo montada y a recorrerla entera. **Haz los pasos en orden, uno a uno.**
Cada paso dice:

- **qué haces**;
- ✅ **qué tiene que salir** (si sale, pasa al siguiente);
- ⚠️ **qué haces si no sale**.

| Paso | Qué | Cuánto |
|---|---|---|
| [1](#1-qué-necesitas) | Comprobar que tienes lo necesario | 5 min |
| [2](#2-preparar-tu-ordenador) | Preparar tu ordenador | 5 min |
| [3](#3-montar-la-demo) | Montar la demo (un comando) | 5–10 min, esperando |
| [4](#4-activar-genie-migrate-en-el-workspace) | Activar Genie Migrate en el workspace | 2 min |
| [5](#5-crear-los-migration-projects) | Crear los Migration Projects | 30–60 min, casi todo esperando |
| [6](#6-recorrer-la-demo-los-5-pasos) | Recorrer la demo: los 5 pasos | 30 min |
| [7](#7-qué-destino-elegir-dbsql-notebooks-o-pipelines) | Qué destino elegir: DBSQL, notebooks o pipelines | lectura |
| [8](#8-data-validation-validar-contra-un-synapse-real) | Data Validation: validar contra un Synapse real | lectura |
| [9](#9-si-algo-falla) | Si algo falla | — |
| [10](#10-borrarlo-todo) | Borrarlo todo | 1 min |

---

## Antes de nada: palabras que salen mucho

- **Workspace**: tu entorno de Databricks (la URL que abres en el navegador).
- **Tu carpeta de la demo**: en el workspace, menú de la izquierda → **Workspace** → **Users** → tu usuario →
  `migracion-synapse`. Todo lo de la demo está ahí.
- **Migration project** (proyecto de migración): lo que creas en Genie Migrate. Le das una carpeta de código de Synapse
  y te devuelve el código convertido a Databricks.
- **Skill**: un fichero de texto (`skills/migracion-synapse/SKILL.md`) con las reglas de migración. Si está
  **instalada**, Genie las aplica; si no, no. Se pone y se quita con `setup/skill_on.sh` y `setup/skill_off.sh`.
- **Diff**: lo que ves al abrir un fichero convertido: **arriba el original, abajo lo que propone Genie**.
- **Accept**: el botón que guarda la propuesta de Genie. Si no lo pulsas, no se guarda nada.
- **Ejecutar una sola sentencia en el SQL Editor**: pon el cursor **dentro** de la sentencia y pulsa
  **Cmd+Shift+Enter** (en Windows/Linux, **Ctrl+Shift+Enter**). Ejecuta solo esa sentencia, no el fichero entero.
- **Warehouse**: el motor que ejecuta el SQL. Se elige arriba a la derecha del SQL Editor.

---

## 1. Qué necesitas

Marca cada punto. Si alguno falla, pide ayuda al administrador de tu workspace antes de seguir.

1. Un **workspace de Databricks** con **Unity Catalog**. La demo se probó en Azure, pero no usa nada propio de Azure.
2. Permiso para **crear un catálogo** (`CREATE CATALOG` en el metastore). La demo crea el catálogo `migracion_synapse`.
   - ⚠️ Si no puedes crear catálogos, pide que te creen `migracion_synapse` y te den `ALL PRIVILEGES` sobre él.
3. **Serverless** activado (para notebooks, jobs y pipelines) y un **SQL warehouse** (vale uno serverless pequeño).
4. **Genie Code** activado en el workspace (el asistente que sale arriba a la derecha).
5. Para Genie Migrate en Beta: un administrador debe poder activar la preview **Migration Projects Experimental
   Features** (paso 4).
6. En tu ordenador:
   - la [**Databricks CLI**](https://docs.databricks.com/dev-tools/cli/install.html) (versión reciente);
   - [**uv**](https://docs.astral.sh/uv/getting-started/installation/) (ejecuta los scripts SQL con el SDK de Databricks; se instala con un comando);
   - **git** y una terminal con **bash** (macOS, Linux o WSL en Windows).

---

## 2. Preparar tu ordenador

1. Abre una terminal y descarga el repositorio:
   ```bash
   git clone https://github.com/antipodas/genie-migrate-synapse.git
   cd genie-migrate-synapse
   ```
   - ✅ Tienes una carpeta `genie-migrate-synapse` con `README.md`, `GUIA.md`, `setup/`, `source/`…
2. Conecta la CLI a tu workspace (se abre el navegador para iniciar sesión). Cambia la URL por la tuya y elige un
   nombre de perfil, por ejemplo `demo`:
   ```bash
   databricks auth login --host https://<tu-workspace>.cloud.databricks.com --profile demo
   ```
   - ✅ Termina sin error. Compruébalo con `databricks current-user me --profile demo`: sale tu usuario.
3. Busca el **ID de tu SQL warehouse**:
   ```bash
   databricks warehouses list --profile demo
   ```
   - ✅ Sale una tabla. El ID es la columna `ID` (algo como `1a2b3c4d5e6f7g8h`). Apúntalo.
4. Deja las dos variables preparadas en la terminal (cambia los valores por los tuyos):
   ```bash
   export PROFILE=demo WAREHOUSE=<id-de-tu-warehouse>
   ```
   - ✅ No sale nada. Es normal.
   - ⚠️ **Si cierras la terminal o abres otra, vuelve a ejecutar este `export`** antes de cualquier script.

---

## 3. Montar la demo

1. En la misma terminal, dentro de la carpeta del repositorio:
   ```bash
   setup/recrear_todo.sh
   ```
2. Espera. Va enseñando 8 pasos (`=== [hh:mm:ss] 1/8 …`). Hace esto:
   - sube el repositorio a tu carpeta del workspace (`/Users/<tu-usuario>/migracion-synapse`);
   - crea el catálogo `migracion_synapse` con datos sintéticos (5.000 clientes, 5.500 puntos de suministro y unos
     4 millones de lecturas horarias);
   - despliega la conversión de referencia y ejecuta la cadena mensual (consumo, facturación, descuentos);
   - prepara los pasos 1, 4 y 5 de la demo;
   - crea el **Lakeflow Job** "Carga diaria comercial (migrado desde Synapse: pl_carga_diaria_comercial)" (en pausa) y
     lo ejecuta una vez;
   - comprueba los 10 controles de paridad.
3. ✅ Termina con `LISTO: 10 controles OK y 0 KO.` y, debajo, `LISTO PARA EMPEZAR`.
   - ⚠️ Si sale `ATENCION`: el mensaje dice dónde está el log (`/tmp/recrear_synapse_….log`). Ábrelo y busca la primera
     línea con `FAILED` o `ERROR`. Las causas habituales están en el [paso 9](#9-si-algo-falla).
4. Compruébalo en el navegador: **Workspace** → **Users** → tu usuario → `migracion-synapse`.
   - ✅ Ves las carpetas `source`, `medir`, `reescribir`, `mover`, `validacion`, `proyectos`, `converted`, `vivo`…

> `setup/recrear_todo.sh --solo-datos` rehace datos y código **sin volver a subir la carpeta** (útil si ya has creado
> Migration Projects y no quieres tocarlos).

---

## 4. Activar Genie Migrate en el workspace

1. En el workspace: clic en tu **avatar** (arriba a la derecha) → **Settings** → **Previews**.
2. Busca `Migration` → **Migration Projects Experimental Features** → ponlo en **On**. (Lo tiene que hacer un
   administrador.)
   - ✅ Queda en On. Recarga la página.
3. Menú de la izquierda → **Workspace** → botón **+ New** (o **Create**).
   - ✅ En la lista aparece **Migration project**. Pulsa **Esc** para cerrar sin crear nada.

---

## 5. Crear los Migration Projects

**Para qué:** convertir con Genie tarda minutos. Por eso conviene dejar proyectos **ya convertidos** antes de enseñar la
demo, y en directo crear solo uno pequeño.

| Proyecto | Qué es | ¿Obligatorio? |
|---|---|---|
| **ENSAYO** | Los 6 scripts T-SQL convertidos **sin** skill | Sí: es el "antes" |
| **BACKUP** | Los mismos 6 convertidos **con** skill | Sí: es el "después" |
| **NOTEBOOKS** | 2 scripts T-SQL convertidos a **notebooks PySpark** | No |
| **PIPELINES** | Los 6 scripts convertidos a **Spark Declarative Pipelines** | No (recomendado) |

**El orden importa:** ENSAYO va **sin** skill; BACKUP, NOTEBOOKS y PIPELINES van **con** skill.

### 5.1 · Proyecto ENSAYO (sin skill) · ~12 min, casi todo esperando

1. Quita la skill:
   ```bash
   setup/skill_off.sh
   ```
   - ✅ La última línea dice `Hecho.`
2. En el workspace, abre **Genie Code** (icono arriba a la derecha) → **⚙ Settings** → **Skills**.
   - ✅ No aparece `migracion-synapse`. Cierra el panel.
3. **Workspace** → **+ New** → **Migration project**. Rellena el formulario así:

   | Campo | Qué pones |
   |---|---|
   | **Project name** | `ENSAYO - Synapse DW comercial (sin skill)` |
   | **Save project in** | `Users` → tu usuario → `migracion-synapse` → `proyectos` → **Select** |
   | **Source → Code type** | **T-SQL** (Synapse va dentro de T-SQL) |
   | **Source → Files** | `migracion-synapse` → `source` → **un solo clic** en la carpeta `synapse_dedicated_pool` (sin entrar) → **Select** |
   | **Target → Code type** | **DBSQL** |
   | **Target → carpeta de salida** | `migracion-synapse` → `converted` → un clic en `ensayo_syn` → **Select** |

4. **Create project**.
   - ✅ Se abre el proyecto con **6 ficheros**, de `01_ddl_dw_comercial.sql` a `06_vw_kpi_comercial.sql`.
   - ⚠️ Si salen 0 ficheros: en "Files" elegiste otra carpeta. Borra el proyecto (clic derecho → **Move to trash**) y repite.
5. **Analyze all** → espera ~2 min.
   - ✅ Las pestañas **Lineage** (cajas y flechas) y **Report** tienen contenido.
6. **Convert all** → espera 5–8 min.
   - ✅ Los 6 ficheros terminan en verde (o amarillo, si tienen algo que revisar).
   - ⚠️ Si alguno sale en **rojo**: clic en el fichero → lee el motivo → **Convert** de ese fichero.
7. Abre `04_usp_facturacion_mensual.sql` y `05_usp_recalcula_descuentos.sql` y fíjate en:
   - ¿Nombres en dos partes (`dw.FacturaMensual`) y en mayúsculas (`IdCliente`)? Es lo esperable sin skill: funciona,
     pero no sigue el estándar de nombres de la plataforma.
   - En el 05: ¿ha dejado un bucle `WHILE`/`FOR`? ¿Cómo ha traducido `DATEDIFF(MONTH, …)`? (Ver el paso 4 de la demo.)
8. **No pulses Accept** en este proyecto.

### 5.2 · Proyecto BACKUP (con skill) · ~12 min, casi todo esperando

1. Pon la skill:
   ```bash
   setup/skill_on.sh
   ```
   - ✅ Dice `Skill migracion-synapse INSTALADA en …`
2. **Genie Code** → **⚙** → **Skills** (ciérralo y ábrelo si ya estaba abierto).
   - ✅ Aparece `migracion-synapse`, sin avisos amarillos.
3. **+ New** → **Migration project**, igual que el ENSAYO **salvo** dos campos:
   - **Project name**: `BACKUP - Synapse DW comercial (con skill)`
   - **Target → carpeta de salida**: `converted` → `backup_syn`
4. **Create project** → **Analyze all** (~2 min) → **Convert all** (5–8 min).
5. Abre el `05_usp_recalcula_descuentos.sql`. Comprueba:
   - ✅ No hay `WHILE` ni `FOR`; hay `WITH`, `CASE` y **un solo** `MERGE`.
   - ✅ La antigüedad se calcula como `(year(...)*12 + month(...)) - (year(...)*12 + month(...))`.
   - ✅ El procedimiento se llama `migracion_synapse.dw.usp_recalcula_descuentos`.
6. Abre el `04_usp_facturacion_mensual.sql`. Comprueba:
   - ✅ Nombres en tres partes (`migracion_synapse.dw.factura_mensual`) y en snake_case (`id_cliente`).
   - ✅ Un `MERGE` donde el original tenía `UPDATE … FROM` + `INSERT … NOT EXISTS`.
   - ⚠️ Si no se parece: la skill no se aplicó (repite el punto 2). Aun así puedes seguir: la conversión de referencia
     (`convertido_referencia/sql/`) ya está desplegada.

### 5.3 · (Opcional) Comprobar que la versión de Genie da lo mismo · ~5 min

1. En el BACKUP, abre el diff del `05` → **Accept**.
2. **Workspace** → `migracion-synapse` → `converted` → `backup_syn` → abre `05_usp_recalcula_descuentos.sql` → elige
   tu warehouse arriba a la derecha → **Run all**. (Solo crea el procedimiento.)
3. Abre `reescribir/04_DEMO_EN_VIVO.sql` y ejecuta, una a una (cursor dentro + Cmd+Shift+Enter), las sentencias de
   los `-- PASO 1` a `-- PASO 4`.
   - ✅ El PASO 4 devuelve **dos números iguales** (por ejemplo `6 | 6`).
4. Abre `validacion/02_reconciliacion.sql` → **Run all**.
   - ✅ 10 filas, todas **OK**.
   - ⚠️ Si no salen iguales o hay algún KO, Genie cambió la lógica: vuelve a desplegar la de referencia
     (`convertido_referencia/sql/05_usp_recalcula_descuentos.sql` → **Run all**) y repite. Por esto se reconcilia siempre.

### 5.4 · (Opcional) Proyecto NOTEBOOKS · ~10 min

**Qué es:** el mismo T-SQL, pero Genie Migrate lo convierte a **notebooks PySpark** (Beta). No es lo mismo que los
notebooks del Spark pool (paso 6.3): esos ya son PySpark y los adapta Genie Code.

1. La skill debe seguir puesta (paso 5.2).
2. **+ New** → **Migration project**, igual que el ENSAYO salvo:
   - **Project name**: `NOTEBOOKS - Synapse DW comercial (con skill)`
   - **Target → Code type**: **Notebooks**
   - **Target → carpeta de salida**: `converted` → `notebooks_syn`
3. **Create project**. Marca la casilla solo de `04_usp_facturacion_mensual.sql` y `05_usp_recalcula_descuentos.sql`
   → **Convert selected**.
   - ⚠️ Si te pide analizar antes: **Analyze all**, espera y repite.
4. ✅ Al abrir el `04` sale un notebook con código PySpark (`spark.sql(...)`, `spark.table(...)`).

### 5.5 · (Opcional, recomendado) Proyecto PIPELINES · ~15 min

**Qué es:** el mismo T-SQL con destino **Spark Declarative Pipelines** (Beta, solo para T-SQL). Genie Migrate **crea un
pipeline de Lakeflow** por cada grupo de ficheros y lo valida con un *dry run* (no escribe datos hasta que lo ejecutas).

1. La skill debe seguir puesta. El esquema de destino `migracion_synapse.sdp` ya lo creó el paso 3.
2. **+ New** → **Migration project**, igual que el ENSAYO salvo:
   - **Project name**: `PIPELINES - Synapse DW comercial (con skill)`
   - **Target → Code type**: **Spark Declarative Pipelines**
     (⚠️ si no aparece, tu workspace aún no lo tiene: sáltate este apartado)
   - **Target → carpeta de salida**: `converted` → `pipelines_syn`
3. **Create project**.
   - ✅ En **Files** salen los 6 ficheros **dentro de un grupo** llamado `synapse_dedicated_pool`.
   - ⚠️ Si salen en **Unassigned**: márcalos → **Move** → **New group…** → nombre `dw_comercial`. Lo que queda en
     Unassigned no se convierte.
4. **Analyze all** → espera ~2 min.
5. En la **fila del grupo**, el botón **Convert this group** sale en gris y dice *Choose a catalog and schema…*. Es
   normal: en esa misma fila, clic en **Select catalog and schema** → `migracion_synapse` → `sdp` → confirmar.
6. Pasa el ratón por la fila del grupo → **Convert this group** → espera 5–10 min.
7. En la fila del grupo → **Open pipeline**.
   - ✅ Se abre el editor de pipelines con ficheros SQL en `transformations/` y un grafo de tablas y vistas.
8. Busca (Cmd+F) `TODO: manual review required`: lo que no es declarativo (el `WHILE`, el `TRY/CATCH`) queda marcado
   para revisar, en vez de inventárselo.
9. (Opcional) **Run pipeline**. Si falla, no pasa nada: el objetivo es ver el código y el grafo.

> `setup/borrar_todo.sh` no borra este pipeline (lo crea Genie Migrate a tu nombre). Para quitarlo:
> **Jobs & Pipelines** → el pipeline → **⋮** → **Delete**.

### 5.6 · Dejarlo listo

1. Ejecuta:
   ```bash
   setup/preparar_demo.sh
   ```
   - ✅ Termina con `LISTO PARA EMPEZAR`. Quita la skill (para instalarla en directo), vacía lo que crea el paso 5 de la
     demo y deja una copia limpia del notebook de Synapse en `vivo/`.
2. **Repite este comando antes de cada demo.**

---

## 6. Recorrer la demo: los 5 pasos

Abre los ficheros desde **Workspace** → `migracion-synapse`. En los `.sql`, elige tu warehouse arriba a la derecha y
ejecuta **una sentencia cada vez** (cursor dentro + Cmd+Shift+Enter), en el orden en que aparecen.

### 6.1 · Paso 1 · Medir · `medir/01_MEDIR_EN_VIVO.sql`

**Idea:** antes de convertir una línea hay que saber qué hay, cuánto pesa, qué se usa y en qué orden se migra.

> **En un Synapse real** esto se mide con dos herramientas, que no se sustituyen entre sí:
> - **[Lakebridge Profiler](https://databrickslabs.github.io/lakebridge/docs/assessment/profiler/synapse/)**
>   (Databricks Labs, gratis): **qué corre, cuánto y quién lo usa**. Lee metadatos, consultas y sesiones de los
>   dedicated y serverless pools y métricas de Azure Monitor, en solo lectura. Es la base del TCO y de las oleadas.
>   Para un pool dedicado sin workspace de Synapse, usa el perfil *Legacy Synapse*.
> - **Analyze** del Migration Project (Beta): **qué código hay, cuánto pesa y qué depende de qué** (paso 6.2).
>
> En esta demo, el uso es sintético y se mide con SQL para que veas qué se calcula.

1. `-- PASO 1.1`: el `CREATE OR REPLACE TABLE … inventario_codigo` lee el código de Synapse desde un volumen y cuenta
   lo que encarece una migración (bucles, temporales, `UPDATE … FROM`, `mssparkutils`, `synapsesql`, actividades…).
   Luego el `SELECT` de debajo.
   - ✅ 9 ficheros. El `05_usp_recalcula_descuentos.sql` sale como **ALTA** (bucles); el pipeline, **REDISENAR**; los
     notebooks, **BAJA**.
2. `-- PASO 1.2`: complejidad por componente.
   - ✅ DEDICATED POOL 23,0 · PIPELINES 11,2 · SPARK POOL 8,9.
3. `-- PASO 1.3`: uso real de 90 días (actividad sintética del Synapse).
   - ✅ Arriba, el pipeline (~69 h) y el notebook de ingesta (~37 h).
4. `-- PASO 1.4`: código × uso = propuesta de oleadas.
   - ✅ 4 filas: notebooks y SQL sin bucles en la oleada 1; el `WHILE`, en un piloto; los pipelines, a rediseñar.
5. `-- PASO 1.5`: lo que no se usa.
   - ✅ 1 fila: `DW.VW_TOPCONSUMIDORES`. Nadie la consulta: no se migra, se retira.
   - ⚠️ Si `read_files` falla: `SELECT * FROM migracion_synapse.origen_meta.inventario_codigo;` (quedó guardada).

### 6.2 · Paso 2 · Mapear · un Migration Project nuevo

1. Abre `source/synapse_dedicated_pool/01_ddl_dw_comercial.sql`: T-SQL de Synapse real (`DISTRIBUTION = HASH`,
   `CLUSTERED COLUMNSTORE INDEX`, `PARTITION … RANGE RIGHT`, `IDENTITY`).
2. Abre `04_usp_facturacion_mensual.sql`: CTAS con `#temporales`, `UPDATE … FROM`, `TRY/CATCH`, `@@ROWCOUNT`.
3. En la carpeta `proyectos`: **+ New** → **Migration project**, como el ENSAYO, con nombre
   `Migración - DW comercial (Synapse a DBSQL) - vivo` y carpeta de salida `converted` → `vivo_syn`.
4. **Create project** → **Analyze all**.
   - ⚠️ Si tarda más de 2–3 min, enseña **Lineage** y **Report** en el proyecto BACKUP: es lo mismo.
5. **Lineage**: el `01` (DDL) alimenta a todo; la vista de contrato vigente la lee la facturación; la facturación
   alimenta los descuentos y los KPI. Eso es lo que se migra junto y en qué orden.

### 6.3 · Paso 3 · Convertir con reglas propias (skill) y adaptar los notebooks

1. En el proyecto "vivo": marca `02_vw_contrato_vigente`, `04_usp_facturacion_mensual` y `05_usp_recalcula_descuentos`
   → **Convert selected**. No esperes: sigue.
2. **El antes:** en el proyecto ENSAYO, abre el `04`. Convierte bien, pero con nombres que no siguen el estándar.
3. **Instalar la skill desde la interfaz:** **Genie Code** → **⚙** → **Skills** → **+ Add skill** → elige
   `skills/migracion-synapse/SKILL.md` de tu copia local.
   - ⚠️ Si da error: `setup/skill_on.sh` hace lo mismo desde la terminal.
4. Abre el `SKILL.md` y recórrelo: nombres de tres partes y snake_case; tipos (`DATETIME2` → `TIMESTAMP_NTZ`); fuera
   `DISTRIBUTION`/`COLUMNSTORE`, `CLUSTER BY`; temporales → CTE; `UPDATE … FROM` → `MERGE`; regla 4.b (un `WHILE` fila a
   fila se reescribe en conjuntos); regla 5 (`DATEDIFF(MONTH)` de T-SQL cuenta cambios de mes, no meses completos);
   regla 6 (notebooks de Synapse).
5. **El después:** en el proyecto BACKUP, abre el `04` y el `05` (ver lo que hay que comprobar en el paso 5.2).
6. (Opcional) Proyecto NOTEBOOKS: el mismo T-SQL como notebook PySpark. Proyecto PIPELINES: **Open pipeline** y el grafo.
7. **Notebooks del Spark pool con Genie Code.** Genie Migrate traduce SQL; el PySpark de los Spark pools lo adapta
   **Genie Code** (el agente sobre el que está construido Genie Migrate) con la misma skill:
   1. Abre `vivo/nb_calidad_curvas_synapse` (el notebook de Synapse tal cual). Fíjate en `mssparkutils`,
      `spark.read.synapsesql(...)`, `.write.synapsesql(...)` y las rutas `abfss://`.
   2. La skill tiene que estar puesta. Abre **Genie Code** (modo **Agent**) y escribe:
      > Adapta este notebook de Synapse a Databricks siguiendo la skill migracion-synapse. Mantén la lógica de negocio y no cambies los umbrales.
   3. Revisa la propuesta: `dbutils.widgets`, sin `mssparkutils` ni claves, `spark.table("migracion_synapse.stg.curva_horaria")`,
      `saveAsTable("migracion_synapse.dw.calidad_curvas")` → **Accept**.
   4. Conecta el notebook a **Serverless** → **Run all**.
      - ✅ Al final: `{"OK": 5227, "REVISAR": 273}`, lo mismo que `convertido_referencia/spark/nb_calidad_curvas`.
      - ⚠️ Si Genie Code tarda o se lía, abre la versión de referencia: es lo que tiene que salir.

### 6.4 · Paso 4 · Reescribir el WHILE · `reescribir/04_DEMO_EN_VIVO.sql`

**Idea:** traducir no es migrar. Lo fila a fila se reescribe en conjuntos y se vuelve a probar.

1. Mira el original: `source/synapse_dedicated_pool/05_usp_recalcula_descuentos.sql` (`WHILE @i <= @n`, cuatro
   consultas, un `DELETE` y un `INSERT` por cliente).
2. En `04_DEMO_EN_VIVO.sql`, una a una:
   - `-- PASO 1` (`TRUNCATE`) → ✅ 1 s.
   - `-- PASO 2` (versión A: el bucle traducido tal cual, **solo 10 clientes**) → ✅ ~35 s. Unos 3,5 s por cliente:
     para los 4.604, más de 4 horas.
   - `-- PASO 3` (versión B: en conjuntos, **todos** los clientes) → ✅ ~8 s.
   - `-- PASO 4` (¿mismo resultado?) → ✅ `6 | 6`.
   - (Opcional) `-- PASO 6` (la trampa de `DATEDIFF`) → ✅ `4455 | 44`: traducido "a ojo" con `months_between`,
     compila y corre… y 44 clientes cambian de regla de descuento.

### 6.5 · Paso 5 · Mover y probar · `mover/01_MOVER_EN_VIVO.sql` y `validacion/02_reconciliacion.sql`

**Idea:** la paridad se demuestra, no se supone.

1. `-- PASO 5.1`: el `LIST '/Volumes/…'` → ✅ 5 carpetas de extractos Parquet (como los que deja un `CETAS` del
   dedicated pool). El `SELECT` del manifiesto → ✅ 5 filas, con filas, suma de control y hash calculados en el origen.
2. `-- PASO 5.2`: **selecciona con el ratón** desde `CREATE SCHEMA IF NOT EXISTS migracion_synapse.carga` hasta el
   último `COPY INTO` y pulsa **Cmd+Enter** (ejecuta lo seleccionado).
   - ✅ ~15–20 s, sin error: casi 4 millones de filas cargadas.
   - ⚠️ Si `COPY INTO` carga 0 filas: ya estaban cargadas. `COPY INTO` es idempotente: no duplica.
3. `-- PASO 5.3`: crea y consulta `controles_carga` → ✅ 5 filas **OK** (mismas filas, misma suma, mismo hash).
4. Abre `validacion/02_reconciliacion.sql` → **Run all** → ✅ **10 filas OK**: cada objeto convertido contra un cálculo
   independiente (5.500 puntos facturados, 656.510,65 € de facturación, 2.085 clientes con descuento…).
5. Vuelve a `01_MOVER_EN_VIVO.sql`, `-- PASO 5.5` → ✅ `5 | 5 | 0 | GO`. Así se cierra una oleada: con una decisión
   basada en evidencia (GO, AJUSTAR o STOP).
6. **El pipeline, como Lakeflow Job:** menú **Jobs & Pipelines** → "Carga diaria comercial (migrado desde Synapse…)" →
   **Tasks** (el grafo: control de llegada → consumo diario y calidad en paralelo → condición de cierre de mes →
   facturación → descuentos) → **Runs** (la ejecución en verde).

---

## 7. Qué destino elegir: DBSQL, notebooks o pipelines

En Genie Migrate el destino (*target*) se elige **al crear el proyecto**. Para T-SQL hay tres. Esta es nuestra
recomendación; la documentación describe los destinos, no cuándo usar cada uno.

| | **Databricks SQL** (GA) | **Notebooks PySpark** (Beta) | **Spark Declarative Pipelines** (Beta, solo T-SQL) |
|---|---|---|---|
| **Qué sale** | Tablas, vistas y procedimientos en SQL de Databricks | Notebooks con la API de DataFrames (y `spark.sql`) | Un pipeline de Lakeflow por grupo de ficheros, validado con *dry run* |
| **Elígelo si** | Lo mantiene un equipo SQL, lo consume BI o quieres revisarlo línea a línea | El equipo que lo hereda programa en PySpark, o se va a mezclar con Python | Es una carga programada que encadena tablas (staging → DW) |
| **Ojo** | Es el único destino en GA | El orden de ejecución lo pones tú (un job) | Lo procedural (`WHILE`, `TRY/CATCH`) queda como `TODO` para revisar |

**Regla rápida:** consulta y BI → DBSQL · equipo PySpark → notebooks · cargas encadenadas → pipelines.
El mismo código puede tener un proyecto por destino, y la skill se aplica a los tres.

---

## 8. Data Validation: validar contra un Synapse real

En la demo, la carga se valida a mano (paso 6.5: filas, suma y hash). Con un Synapse real, Genie Migrate lo hace por ti
con **Data Validation** (Beta, para SQL Server y Synapse). No se puede probar con esta demo porque necesita un Synapse
de verdad.

**Cómo funciona**

```
  Synapse dedicated pool  ──Lakehouse Federation──▶  Data Validation  ◀──  Tabla migrada en Unity Catalog
  (no se copia nada)        (conexión SQL Server)    (pestaña del proyecto T-SQL; un job serverless por tabla)
```

1. **Esquema:** empareja las columnas (por nombre o con un mapeo) y comprueba que cada par se puede comparar.
2. **Count:** compara el número de filas. Rápido.
3. **Count + Data diff:** con **columnas clave**, compara fila a fila: filas que solo están en un lado, claves
   duplicadas y valores que cambian, columna a columna.

Resultado por tabla: **Match**, **Mismatch** o **Couldn't compare**, con el detalle (hasta 1.000 claves por tipo de
diferencia) en un `results.json` en la carpeta del proyecto.

**Qué necesitas**

- Un Migration Project con origen **T-SQL**.
- Una conexión de **Lakehouse Federation** de tipo **SQL Server** que apunte al dedicated pool, y su catálogo foráneo.
- Las tablas migradas en un catálogo de Unity Catalog, con `USE CATALOG`, `USE SCHEMA` y `SELECT` sobre el catálogo
  (no basta con permisos por tabla), y `USE CONNECTION` sobre la conexión.
- Serverless con **acceso de red** al Synapse (el firewall tiene que dejar pasar el tráfico del serverless).

**Cómo se usa:** en el proyecto, pestaña **Data Validation** → **Start configuration** → elige la conexión, marca
*The source is Azure Synapse*, el catálogo foráneo y el catálogo destino → **Add tables** (hasta 250) → **Configure**
cada tabla (tabla destino, columnas clave, exclusiones, reglas propias) → **Run** (**Count** o **Count + Data diff**).

**Límites de la Beta:** solo SQL Server y Synapse · una configuración por proyecto · hasta 250 tablas y 20
comparaciones a la vez · comparación **exacta**, sin tolerancia numérica (para un cambio de formato a propósito, una
regla propia por columna) · se lanza bajo demanda, no se programa · resultados en JSON, no en tablas.

**Importante:** Data Validation valida **tablas**. Que el **código** convertido calcula lo mismo se prueba con controles
como los de `validacion/02_reconciliacion.sql`.

Detalle: [Validate migrated data with Genie Migrate](https://docs.databricks.com/aws/en/migration/genie-migrate/validate).

---

## 9. Si algo falla

| Qué pasa | Qué haces |
|---|---|
| Un script dice `Define PROFILE=…` o `Define WAREHOUSE=…` | Vuelve a ejecutar el `export` del paso 2.4 en esa terminal |
| `uv: command not found` | Instala uv (paso 1.6) y abre una terminal nueva |
| Error al crear el catálogo (permisos o *storage location*) | Pide `CREATE CATALOG` al administrador, o que te creen `migracion_synapse` con una ubicación gestionada, y repite el paso 3 |
| `TABLE_OR_VIEW_NOT_FOUND` en `migracion_synapse.…` | `setup/recrear_todo.sh --solo-datos` |
| No aparece **Migration project** en **+ New** | La preview del paso 4 está en Off (o no la tiene tu workspace) |
| No aparece el destino **Spark Declarative Pipelines** | Aún no está en tu workspace: sáltate el 5.5 |
| *Analyze* o *Convert* tardan mucho | Enseña el proyecto BACKUP, que ya está convertido |
| Un fichero sale en rojo al convertir | Clic → lee el motivo → **Convert** de ese fichero |
| Aviso amarillo al subir la skill | `setup/skill_on.sh` |
| Error al ejecutar código convertido | Botón **Diagnose error** → revisa la propuesta → **Accept** |
| `COPY INTO` carga 0 filas | Ya estaba cargado (es idempotente). Para repetir desde cero: `setup/preparar_demo.sh` |
| El warehouse no arranca | Elige otro warehouse en el desplegable |

---

## 10. Borrarlo todo

```bash
setup/borrar_todo.sh
```

Te pide escribir `BORRAR`. Borra el catálogo `migracion_synapse`, la carpeta `migracion-synapse` (con los Migration
Projects), el job y la skill. No toca nada más. El pipeline del proyecto PIPELINES se borra a mano (paso 5.5).

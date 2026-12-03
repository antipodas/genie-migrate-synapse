# De Azure Synapse a Databricks con Genie Migrate

Demo completa, de punta a punta, de cómo migrar un **Azure Synapse** (dedicated SQL pool, Spark pools y pipelines) a
**Databricks** con **Genie Migrate** y **Genie Code**, siguiendo buenas prácticas: medir, mapear, convertir con reglas
propias, reescribir lo que va fila a fila, mover los datos y **probar que da lo mismo**.

> La empresa es **ficticia** (una comercializadora eléctrica) y todos los datos son **sintéticos**: se generan al montar
> la demo. No hace falta tener un Synapse: el "código de Synapse" viene en la carpeta `source/`.
>
> No es un producto oficial de Databricks. Varias funciones de Genie Migrate que se usan aquí están en **Beta**
> (ver [Estado de cada pieza](#estado-de-cada-pieza)).

**¿Por dónde empiezo?** Lee la **[guía paso a paso (GUIA.md)](GUIA.md)**. Está escrita para que cualquiera la pueda
seguir sin saber nada de antemano: cada paso dice qué hacer, qué tiene que salir y qué hacer si no sale.

---

## Qué se enseña

```
  1 MEDIR            2 MAPEAR            3 CONVERTIR             4 REESCRIBIR          5 MOVER Y PROBAR
  ─────────────      ─────────────       ───────────────────     ─────────────────     ──────────────────────
  Inventario del     Migration Project   Genie Migrate + skill   El bucle WHILE        COPY INTO a Delta,
  código y del uso   → Analyze:          (T-SQL → DBSQL,         fila a fila, en       controles de carga,
  real (90 días):    linaje y            notebooks o pipelines)  conjuntos: de horas   paridad del código
  qué va primero y   complejidad         + Genie Code para los   a segundos, con el    (10 controles) y el
  qué se retira                          notebooks PySpark       mismo resultado       pipeline como Lakeflow Job
```

| Pieza de Synapse | Cómo se migra en la demo | Resultado en Databricks |
|---|---|---|
| Tablas, vistas y procedimientos T-SQL (dedicated pool) | **Genie Migrate** (Migration Project) + skill | Databricks SQL en Unity Catalog |
| Bucle `WHILE` fila a fila | Reescritura en conjuntos (regla de la skill) | Un único `MERGE`: de ~4,5 h a ~8 s |
| Notebooks PySpark (Spark pools) | **Genie Code** + la misma skill | Notebooks de Databricks en serverless |
| Pipeline de Synapse (Copy, notebooks, procedimientos, If) | Rediseño | Lakeflow Job |
| Datos | Extractos Parquet + `COPY INTO` + controles | Tablas Delta, con paridad demostrada |

Lo que se mide en la propia demo (Azure, SQL warehouse serverless): el `WHILE` traducido tal cual tarda **36,5 s para
10 clientes** (≈ 4,5 h para todos); reescrito en conjuntos, **8,4 s para los 4.604**, con el mismo resultado.
`COPY INTO` de 3,95 M filas en ~3 s. **10 de 10** controles de paridad en OK.

---

## Arranque rápido (si ya sabes lo que haces)

```bash
git clone https://github.com/antipodas/genie-migrate-synapse.git && cd genie-migrate-synapse
export PROFILE=<tu-perfil-de-la-cli> WAREHOUSE=<id-de-tu-sql-warehouse>
setup/recrear_todo.sh      # monta todo (~5-10 min) y termina con "LISTO: 10 controles OK y 0 KO."
setup/preparar_demo.sh     # deja la demo lista para enseñarla (~1 min); repítelo antes de cada demo
```

Después, los Migration Projects se crean desde la interfaz: [GUIA.md, paso 5](GUIA.md#5-crear-los-migration-projects).
Para borrarlo todo: `setup/borrar_todo.sh`.

**Necesitas:** un workspace de Databricks con Unity Catalog, Genie Code, serverless y un SQL warehouse; la
[Databricks CLI](https://docs.databricks.com/dev-tools/cli/install.html) autenticada; y
[`uv`](https://docs.astral.sh/uv/) (para ejecutar los scripts SQL). Detalle en [GUIA.md, paso 1](GUIA.md#1-qué-necesitas).

---

## Qué hay en cada carpeta

| Carpeta | Qué hay |
|---|---|
| `source/synapse_dedicated_pool/` | 6 scripts T-SQL del dedicated pool: DDL con `DISTRIBUTION`/`COLUMNSTORE`/`PARTITION`, vista, CTAS + `#temporales`, `UPDATE … FROM`, `TRY/CATCH`, bucle `WHILE` fila a fila |
| `source/synapse_spark_pool/` | 2 notebooks PySpark exportados de Synapse (`mssparkutils`, `synapsesql`, `abfss://`) |
| `source/synapse_pipelines/` | El pipeline de Synapse (Copy por un integration runtime, notebooks, procedimientos, If de cierre de mes, trigger) |
| `skills/migracion-synapse/SKILL.md` | La skill: las reglas de migración que Genie aplica (nombres, tipos, DDL, procedimientos, `WHILE` → conjuntos, `DATEDIFF`, notebooks, pipelines) |
| `convertido_referencia/` | Una conversión de referencia, ya revisada: SQL, notebook y Lakeflow Job. Es la que se despliega y se reconcilia |
| `medir/` | Paso 1: inventario del código y del uso |
| `reescribir/` | Paso 4: el `WHILE` traducido tal cual frente a reescrito en conjuntos |
| `mover/` | Paso 5: carga a Delta con `COPY INTO` y controles de carga |
| `validacion/` | Paso 5: los 10 controles de paridad del código convertido |
| `setup/` | Scripts de montaje, preparación y borrado (usan `PROFILE` y `WAREHOUSE`) |

Todo se crea en el catálogo **`migracion_synapse`** y en la carpeta **`/Users/<tu-usuario>/migracion-synapse`** del
workspace. No toca nada más.

---

## Estado de cada pieza

Según la documentación pública de Genie Migrate (diciembre de 2026). Lo que está en Beta lo activa un administrador en
**Settings → Previews → Migration Projects Experimental Features**.

| Pieza | Estado |
|---|---|
| Genie Migrate: T-SQL (Synapse incluido) → Databricks SQL | GA |
| Analyze: complejidad y linaje | Beta |
| Destino notebooks PySpark | Beta |
| Destino Spark Declarative Pipelines (solo T-SQL; puede no aparecer aún en todos los workspaces) | Beta |
| Data Validation (SQL Server y Synapse) | Beta |
| Notebooks PySpark de los Spark pools | No son origen de Genie Migrate: se adaptan con Genie Code + skill |

Documentación: [Genie Migrate](https://docs.databricks.com/aws/en/migration/genie-migrate/) ·
[Convertir](https://docs.databricks.com/aws/en/migration/genie-migrate/convert) ·
[Validar datos](https://docs.databricks.com/aws/en/migration/genie-migrate/validate).

## Licencia

[MIT](LICENSE).

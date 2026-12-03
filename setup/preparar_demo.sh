#!/bin/bash
# DEJA LA DEMO LISTA PARA EMPEZAR (a T-30 min y despues de cada ensayo). ~1 min.
#   - arranca el warehouse · quita las skills (en directo se instala la de Synapse)
#   - vacia lo que crea el paso 5 (para que el COPY INTO cargue en directo) y la tabla de la version A del paso 4
#   - deja una copia limpia del notebook de Synapse en migracion-synapse/vivo/ (para adaptarlo en directo con Genie Code)
#   - comprueba que estan los datos, el codigo y los extractos
# Uso: PROFILE=<perfil> WAREHOUSE=<id> setup/preparar_demo.sh
cd "$(dirname "$0")/.."
P="${PROFILE:?Define PROFILE=<perfil de la CLI>}"; : "${WAREHOUSE:?Define WAREHOUSE=<id del SQL warehouse>}"
ME=$(databricks current-user me --profile "$P" -o json | python3 -c "import sys,json;print(json.load(sys.stdin)['userName'])")
W="/Users/$ME/migracion-synapse"
echo "1/5 Arrancando el warehouse..."
databricks warehouses start "$WAREHOUSE" --profile "$P" >/dev/null 2>&1 || true
echo "2/5 Quitando skills..."
PROFILE="$P" setup/skill_off.sh >/dev/null 2>&1
echo "3/5 Reseteando el paso 5 (Mover) y la version A del paso 4..."
T=$(mktemp /tmp/prep_XXXX); mv "$T" "$T.sql"; T="$T.sql"
cat > "$T" <<'SQL'
DROP SCHEMA IF EXISTS migracion_synapse.carga CASCADE;
DROP TABLE IF EXISTS migracion_synapse.aterrizaje.controles_carga;
TRUNCATE TABLE migracion_synapse.dw.descuento_fidelizacion_literal;
SQL
setup/run.sh "$T" >/dev/null 2>&1 || { echo "ERROR al resetear: existe el catalogo migracion_synapse? (si no: setup/recrear_todo.sh --solo-datos)"; exit 1; }
echo "4/5 Copia limpia del notebook de Synapse en $W/vivo/nb_calidad_curvas_synapse ..."
databricks workspace mkdirs "$W/vivo" --profile "$P"
databricks workspace import "$W/vivo/nb_calidad_curvas_synapse" --file source/synapse_spark_pool/nb_calidad_curvas.ipynb \
  --format JUPYTER --language PYTHON --overwrite --profile "$P" >/dev/null
echo "5/5 Comprobando..."
cat > "$T" <<'SQL'
SELECT 'clientes staging (5000)' AS que, CAST(COUNT(*) AS STRING) AS valor FROM migracion_synapse.stg.cliente
UNION ALL SELECT 'lecturas curva horaria sep-2026', CAST(COUNT(*) AS STRING) FROM migracion_synapse.stg.curva_horaria
UNION ALL SELECT 'procedimientos convertidos (4)', CAST(COUNT(*) AS STRING) FROM migracion_synapse.information_schema.routines WHERE routine_schema = 'dw'
UNION ALL SELECT 'facturas 202609 (5500)', CAST(COUNT(*) AS STRING) FROM migracion_synapse.dw.factura_mensual WHERE periodo = '202609'
UNION ALL SELECT 'actividad del origen (Medir)', CAST(COUNT(*) AS STRING) FROM migracion_synapse.origen_meta.log_consultas_origen
UNION ALL SELECT 'tablas en el manifiesto (Mover, 5)', CAST(COUNT(*) AS STRING) FROM migracion_synapse.aterrizaje.manifiesto_extraccion
SQL
OUT=$(setup/run.sh "$T" 2>&1); rm -f "$T"
echo "$OUT" | grep -E '^\s+.* \| ' | grep -v 'que | valor'
if echo "$OUT" | grep -q FAILED; then echo "ATENCION: falta algo. Ejecuta setup/recrear_todo.sh --solo-datos"; exit 1; fi
echo
echo "LISTO PARA EMPEZAR. Sigue con GUIA.md (paso 6: la demo)."

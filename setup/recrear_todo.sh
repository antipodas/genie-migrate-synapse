#!/bin/bash
# MONTA LA DEMO DESDE CERO (~10 min). Idempotente: si ya existe, lo rehace.
# Sube el kit, crea los datos sinteticos, despliega el codigo de referencia, ejecuta la cadena, prepara Medir y Mover,
# crea el Lakeflow Job y termina comprobando los 10 controles de paridad.
# NO crea los Migration Projects (solo se pueden crear desde la UI): ver GUIA.md, paso 5.
# Uso: PROFILE=<perfil> WAREHOUSE=<id> setup/recrear_todo.sh
#      ... setup/recrear_todo.sh --solo-datos   (no vuelve a subir el kit: no toca la carpeta ni los Migration Projects)
set -e
cd "$(dirname "$0")/.."
P="${PROFILE:?Define PROFILE=<perfil de la CLI>}"; : "${WAREHOUSE:?Define WAREHOUSE=<id del SQL warehouse>}"
ME=$(databricks current-user me --profile "$P" -o json | python3 -c "import sys,json;print(json.load(sys.stdin)['userName'])")
W="/Users/$ME/migracion-synapse"
SOLO_DATOS=0; [ "$1" = "--solo-datos" ] && SOLO_DATOS=1
LOG="/tmp/recrear_synapse_$(date +%H%M%S).log"
echo "Log completo en $LOG"
paso() { echo; echo "=== [$(date +%H:%M:%S)] $1"; }

paso "1/8 Arrancando el warehouse $WAREHOUSE"
databricks warehouses start "$WAREHOUSE" --profile "$P" >/dev/null 2>&1 || true

if [ $SOLO_DATOS = 1 ]; then
  paso "2/8 (--solo-datos) No se sube el kit: se conservan $W y los Migration Projects"
  databricks workspace get-status "$W" --profile "$P" >/dev/null 2>&1 || { echo "ERROR: no existe $W. Ejecuta sin --solo-datos."; exit 1; }
else
  paso "2/8 Subiendo el kit a $W"
  TMPKIT=$(mktemp -d /tmp/kit_synapse_XXXX)
  rsync -a --exclude .git --exclude .DS_Store --exclude __pycache__ ./ "$TMPKIT/"
  databricks workspace import-dir "$TMPKIT" "$W" --profile "$P" --overwrite >>"$LOG" 2>&1
  rm -rf "$TMPKIT"
fi
for d in proyectos converted/ensayo_syn converted/backup_syn converted/notebooks_syn converted/pipelines_syn converted/vivo_syn vivo; do
  databricks workspace mkdirs "$W/$d" --profile "$P"
done

paso "3/8 Datos sinteticos del staging (curva horaria de ~4 M lecturas)"
setup/run.sh setup/01_setup_staging.sql >>"$LOG" 2>&1

paso "4/8 Codigo convertido de referencia y cadena mensual (consumo, facturacion, descuentos)"
setup/run.sh convertido_referencia/sql/0*.sql validacion/01_ejecutar_cadena.sql >>"$LOG" 2>&1

paso "5/8 Paso 4 · Reescribir: version A (traduccion literal del WHILE)"
setup/run.sh reescribir/00_tabla_literal.sql reescribir/01_traduccion_literal.sql >>"$LOG" 2>&1

paso "6/8 Paso 1 · Medir: actividad sintetica del Synapse y codigo en el volumen"
setup/run.sh medir/00_setup_medir.sql >>"$LOG" 2>&1
PROFILE="$P" medir/subir_codigo.sh >>"$LOG" 2>&1

paso "7/8 Paso 5 · Mover: extractos Parquet y manifiesto · Lakeflow Job (y una ejecucion de prueba, ~1 min)"
setup/run.sh mover/00_setup_extractos.sql >>"$LOG" 2>&1
PROFILE="$P" WAREHOUSE="$WAREHOUSE" setup/crear_job.sh --ejecutar 2>&1 | tee -a "$LOG" | grep -E "Job creado|Ejecucion"

paso "8/8 Comprobando: 10 controles de paridad"
OUT=$(setup/run.sh validacion/02_reconciliacion.sql 2>&1); echo "$OUT" >>"$LOG"
OK=$(echo "$OUT" | grep -cE '\| OK( \(tolerancia\))?$' || true)
KO=$(echo "$OUT" | grep -cE '\| KO$' || true)
echo "$OUT" | grep -E '\| (OK|KO|OK \(tolerancia\))$'
echo
if [ "$KO" = "0" ] && [ "$OK" -ge 10 ]; then echo "LISTO: $OK controles OK y 0 KO."
else echo "ATENCION: $OK OK y $KO KO. Mira el log: $LOG"; exit 1; fi
PROFILE="$P" WAREHOUSE="$WAREHOUSE" setup/preparar_demo.sh | tail -3
echo "Falta (solo desde la UI): crear los Migration Projects, ver GUIA.md, paso 5."

#!/bin/bash
# Crea (o recrea) el Lakeflow Job que sustituye al pipeline de Synapse pl_carga_diaria_comercial. Schedule PAUSADO.
# Uso: PROFILE=<perfil> WAREHOUSE=<id> setup/crear_job.sh [--ejecutar]
set -e
cd "$(dirname "$0")/.."
P="${PROFILE:?Define PROFILE}"; WH="${WAREHOUSE:?Define WAREHOUSE}"
ME=$(databricks current-user me --profile "$P" -o json | python3 -c "import sys,json;print(json.load(sys.stdin)['userName'])")
W="/Workspace/Users/$ME/migracion-synapse"
NAME="Carga diaria comercial (migrado desde Synapse: pl_carga_diaria_comercial)"
for id in $(databricks jobs list --profile "$P" -o json | python3 -c "import sys,json;[print(j['job_id']) for j in json.load(sys.stdin) if j.get('settings',{}).get('name')==sys.argv[1]]" "$NAME"); do
  databricks jobs delete "$id" --profile "$P" && echo "Job antiguo $id borrado"
done
SPEC=$(sed -e "s#__W__#$W#g" -e "s#__WH__#$WH#g" convertido_referencia/jobs/job_carga_diaria_comercial.json)
JOB_ID=$(databricks jobs create --json "$SPEC" --profile "$P" -o json | python3 -c "import sys,json;print(json.load(sys.stdin)['job_id'])")
echo "Job creado: $JOB_ID"
echo "$JOB_ID" > /tmp/migracion_synapse_job_id
if [ "$1" = "--ejecutar" ]; then
  databricks jobs run-now "$JOB_ID" --profile "$P" -o json | python3 -c "import sys,json;r=json.load(sys.stdin);print('Ejecucion:', r.get('state',{}).get('result_state'), r.get('run_page_url'))"
fi

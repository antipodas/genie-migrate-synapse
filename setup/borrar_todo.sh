#!/bin/bash
# BORRA TODO lo de esta demo: catalogo migracion_synapse, carpeta migracion-synapse (con los Migration Projects),
# el Lakeflow Job y la skill. No toca nada mas (ni el warehouse ni otros catalogos).
# Uso: PROFILE=<perfil> setup/borrar_todo.sh [--solo-datos]   (--solo-datos: conserva la carpeta y los proyectos)
cd "$(dirname "$0")/.."
P="${PROFILE:?Define PROFILE=<perfil de la CLI>}"
ME=$(databricks current-user me --profile "$P" -o json | python3 -c "import sys,json;print(json.load(sys.stdin)['userName'])")
W="/Users/$ME/migracion-synapse"
echo "Se va a borrar: catalogo migracion_synapse, skill migracion-synapse, el job de la demo"
[ "$1" = "--solo-datos" ] || echo "                y la carpeta $W (incluidos los Migration Projects)"
read -r -p "Escribe BORRAR para continuar: " R; [ "$R" = "BORRAR" ] || { echo "Cancelado."; exit 1; }
PROFILE="$P" setup/skill_off.sh >/dev/null 2>&1 && echo "OK skills quitadas"
NAME="Carga diaria comercial (migrado desde Synapse: pl_carga_diaria_comercial)"
for id in $(databricks jobs list --profile "$P" -o json | python3 -c "import sys,json;[print(j['job_id']) for j in json.load(sys.stdin) if j.get('settings',{}).get('name')==sys.argv[1]]" "$NAME"); do
  databricks jobs delete "$id" --profile "$P" && echo "OK job $id borrado"
done
if databricks catalogs get migracion_synapse --profile "$P" >/dev/null 2>&1; then
  databricks catalogs delete migracion_synapse --force --profile "$P" && echo "OK catalogo migracion_synapse borrado"
else echo "-- el catalogo migracion_synapse no existia"; fi
if [ "$1" != "--solo-datos" ]; then
  if databricks workspace get-status "$W" --profile "$P" >/dev/null 2>&1; then
    databricks workspace delete "$W" --recursive --profile "$P" && echo "OK carpeta $W borrada"
  else echo "-- la carpeta $W no existia"; fi
fi
echo "Hecho."

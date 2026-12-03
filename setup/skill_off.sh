#!/bin/bash
# Quita las skills de migracion (personales y de workspace): la skill migracion-synapse.
# Uso: PROFILE=<perfil> setup/skill_off.sh
P="${PROFILE:?Define PROFILE=<perfil de la CLI>}"
ME=$(databricks current-user me --profile "$P" -o json | python3 -c "import sys,json;print(json.load(sys.stdin)['userName'])")
for BASE in "/Users/$ME/.assistant/skills" /Workspace/.assistant/skills; do
  for s in migracion-synapse; do
    if databricks workspace get-status "$BASE/$s" --profile "$P" >/dev/null 2>&1; then
      databricks workspace delete "$BASE/$s" --recursive --profile "$P" && echo "Skill $s QUITADA de $BASE"
    fi
  done
done
echo "Hecho."

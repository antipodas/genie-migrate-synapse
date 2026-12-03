#!/bin/bash
# Instala la skill migracion-synapse para Genie Code (lo mismo que Genie Code -> Settings -> Skills -> Add skill).
# Uso: PROFILE=<perfil> setup/skill_on.sh
#   Por defecto, skill PERSONAL: /Users/<tu usuario>/.assistant/skills/migracion-synapse/SKILL.md
#   SCOPE=workspace setup/skill_on.sh -> para TODO el workspace: /Workspace/.assistant/skills/migracion-synapse/SKILL.md
set -e
cd "$(dirname "$0")/.."
P="${PROFILE:?Define PROFILE=<perfil de la CLI>}"
ME=$(databricks current-user me --profile "$P" -o json | python3 -c "import sys,json;print(json.load(sys.stdin)['userName'])")
if [ "${SCOPE:-user}" = "workspace" ]; then BASE=/Workspace/.assistant/skills; else BASE="/Users/$ME/.assistant/skills"; fi
databricks workspace mkdirs "$BASE/migracion-synapse" --profile "$P"
databricks workspace import "$BASE/migracion-synapse/SKILL.md" --file skills/migracion-synapse/SKILL.md --format AUTO --overwrite --profile "$P"
echo "Skill migracion-synapse INSTALADA en $BASE/migracion-synapse/SKILL.md"

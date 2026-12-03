#!/bin/bash
# Sube la carpeta source/ (codigo de Synapse) al volumen del paso 1 · Medir.
# Uso: PROFILE=<perfil CLI> medir/subir_codigo.sh
cd "$(dirname "$0")/.."
databricks fs cp -r --overwrite source dbfs:/Volumes/migracion_synapse/origen_meta/codigo_origen --profile "${PROFILE:?Define PROFILE=<perfil de la CLI>}"
databricks fs ls dbfs:/Volumes/migracion_synapse/origen_meta/codigo_origen --profile "$PROFILE"

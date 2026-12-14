#!/usr/bin/env bash
# Deletes everything this project created in Azure.
set -euo pipefail
RG=${RG:-rg-portfolio-azdo}
az group delete --name "$RG" --yes
if [[ $(az group exists --name "$RG") == false ]]; then
  echo "Clean: $RG is gone"
else
  echo "NOT clean: $RG still exists" >&2
  exit 1
fi

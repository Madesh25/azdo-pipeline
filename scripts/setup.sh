#!/usr/bin/env bash
# Run once, locally or in Cloud Shell, after az login (needs Owner on the subscription).
# Usage: setup.sh <unique-acr-name> [location]
set -euo pipefail
acr=${1:?unique registry name, letters and numbers only}
location=${2:-centralindia}
RG=${RG:-rg-portfolio-azdo}

for ns in Microsoft.App Microsoft.ContainerRegistry Microsoft.OperationalInsights Microsoft.ManagedIdentity; do
  az provider register --namespace "$ns" --wait
done
az group create --name "$RG" --location "$location" --output none
az deployment group create -g "$RG" -n shared --template-file "$(dirname "$0")/../infra/main.bicep" \
  --parameters acrName="$acr" --query properties.outputs.loginServer.value -o tsv

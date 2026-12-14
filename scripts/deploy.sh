#!/usr/bin/env bash
# Usage: deploy.sh <staging|prod> <sha256:digest> <version>
# Needs RG, ACR_NAME and IMAGE_NAME in the environment.
set -euo pipefail

env_name=${1:?environment}
digest=${2:?image digest}
version=${3:?version}
: "${RG:?}" "${ACR_NAME:?}" "${IMAGE_NAME:?}"
[[ $digest == sha256:* ]] || { echo "Not an image digest: $digest" >&2; exit 1; }

cd "$(dirname "$0")/.."   # so infra/ resolves from any working directory
app="demo-$env_name"
attempts=${SMOKE_ATTEMPTS:-30}
delay=${SMOKE_DELAY:-5}
az config set extension.use_dynamic_install=yes_without_prompt --only-show-errors

# Remember what is running now, so a failed release can be undone
running() { az containerapp show -g "$RG" -n "$app" --query "$1" -o tsv 2>/dev/null || true; }
previous_image=$(running 'properties.template.containers[0].image')
previous_version=$(running "properties.template.containers[0].env[?name=='APP_VERSION'].value | [0]")

deploy() {
  az deployment group create -g "$RG" -n "$app" --template-file infra/app.bicep \
    --parameters env="$env_name" image="$1" version="$2" \
    --query properties.outputs.fqdn.value -o tsv
}

# Passes only when the NEW version answers, not the old revision
smoke() {
  local url="https://$1/version" body i
  for ((i = 1; i <= attempts; i++)); do
    body=$(curl -fsS --max-time 10 "$url" 2>/dev/null || true)
    if [[ ${body// /} == *"\"version\":\"$2\""* ]]; then
      echo "Smoke test passed: $body"
      return 0
    fi
    sleep "$delay"
  done
  echo "Smoke test failed: $url never returned version $2" >&2
  return 1
}

rollback() {
  if [[ -z $previous_image ]]; then
    echo "First release, nothing to roll back to" >&2
    return 0
  fi
  echo "Rolling back to $previous_image" >&2
  local fqdn
  fqdn=$(deploy "$previous_image" "$previous_version")
  smoke "$fqdn" "$previous_version"
}

server=$(az acr show --name "$ACR_NAME" --query loginServer -o tsv)

if fqdn=$(deploy "$server/$IMAGE_NAME@$digest" "$version") && smoke "$fqdn" "$version"; then
  echo "Released $version to $env_name: https://$fqdn"
else
  rollback || echo "Rollback also failed, check $app in the portal" >&2
  exit 1
fi

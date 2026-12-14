#!/usr/bin/env bash
# Tests deploy.sh with a fake az and curl. Nothing touches Azure.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cat > "$tmp/az" <<'FAKE'
#!/usr/bin/env bash
case "$*" in
  "config set"*) ;;
  "acr show"*) echo reg.azurecr.io ;;
  *"containers[0].image"*) echo "${FAKE_PREVIOUS:-}" ;;
  *APP_VERSION*) [[ -n ${FAKE_PREVIOUS:-} ]] && echo 1 ;;
  "deployment group create"*)
    for a in "$@"; do [[ $a == version=* ]] && echo "${a#version=}" > "$STATE/live"; [[ $a == image=* ]] && echo "${a#image=}" >> "$STATE/images"; done
    echo app.example ;;
esac
FAKE
cat > "$tmp/curl" <<'FAKE'
#!/usr/bin/env bash
v=$(cat "$STATE/live")
[[ $v == "${FAKE_BROKEN:-none}" ]] && exit 22
echo "{\"environment\":\"staging\",\"version\":\"$v\"}"
FAKE
chmod +x "$tmp/az" "$tmp/curl"

fails=0
run() { # name, expected exit, expected live version, previous image, broken version
  rm -f "$tmp/live" "$tmp/images"
  PATH="$tmp:$PATH" STATE="$tmp" FAKE_PREVIOUS="$4" FAKE_BROKEN="$5" SMOKE_ATTEMPTS=2 SMOKE_DELAY=0 \
    RG=rg ACR_NAME=reg IMAGE_NAME=demo-app bash scripts/deploy.sh staging sha256:abc 2 >"$tmp/out" 2>&1
  local code=$? live
  live=$(cat "$tmp/live" 2>/dev/null)
  if [[ $code == "$2" && $live == "$3" ]]; then echo "PASS $1"; else echo "FAIL $1 (exit $code, live $live)"; cat "$tmp/out"; fails=1; fi
}

run "good release" 0 2 "reg.azurecr.io/demo-app@sha256:old" none
run "bad release rolls back" 1 1 "reg.azurecr.io/demo-app@sha256:old" 2
run "bad first release, no rollback" 1 2 "" 2
exit $fails

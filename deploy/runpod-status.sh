#!/usr/bin/env bash
# =============================================================================
# Show Runpod pods (or one pod) and their browser desktop URLs.
#
# Usage:
#   deploy/runpod-status.sh             # list all pods
#   POD_ID=abc deploy/runpod-status.sh  # full JSON details for one pod
#   deploy/runpod-status.sh abc         # full JSON details for one pod
# =============================================================================
set -Eeuo pipefail
cd "$(dirname "$0")"
# shellcheck source=deploy/runpod-common.sh
source ./runpod-common.sh

require_tools
require_api_key

KASM_PORT="${KASM_PORT:-6901}"
POD_ID="${POD_ID:-${1:-}}"

if [ -n "$POD_ID" ]; then
  do_api GET "/pods/$POD_ID" || exit 1
  api_ok || { err "HTTP $API_HTTP_CODE:"; print_api_body; exit 1; }
  print_api_body
  log "Desktop URL: $(proxy_url "$POD_ID" "$KASM_PORT")"
  exit 0
fi

do_api GET /pods || exit 1
api_ok || { err "HTTP $API_HTTP_CODE:"; print_api_body; exit 1; }

count="$(printf '%s' "$API_BODY" | pods_array | jq 'length')"
if [ "$count" = "0" ]; then
  log "No pods."
  exit 0
fi

printf '%-22s %-16s %-12s %-22s %s\n' "POD ID" "NAME" "STATUS" "GPU" "DESKTOP URL"
printf '%s' "$API_BODY" | pods_array | jq -r '
  .[] | [
    .id,
    (.name // "-"),
    (.desiredStatus // .lastStatusChange // "-"),
    ((.gpu.displayName // .machine.gpuDisplayName // "-")
       + " x" + ((.gpu.count // .gpuCount // 1) | tostring))
  ] | @tsv' |
while IFS=$'\t' read -r id name status gpu; do
  printf '%-22s %-16s %-12s %-22s %s\n' \
    "$id" "$name" "$status" "$gpu" "$(proxy_url "$id" "$KASM_PORT")"
done

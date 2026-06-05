#!/usr/bin/env bash
# =============================================================================
# Terminate (delete) a Runpod pod. This destroys the pod and its container
# disk. A persistent network volume, if you used one, is managed/billed
# separately by Runpod and is NOT removed here.
#
# Usage:
#   POD_ID=abc123 deploy/runpod-down.sh
#   deploy/runpod-down.sh abc123
#   deploy/runpod-down.sh --all          # terminate every pod named $POD_NAME
#
# Pass -y (or FORCE=1) to skip the confirmation prompt. In a non-interactive
# shell (e.g. CI) confirmation is required via -y/FORCE=1, to avoid accidents.
# =============================================================================
set -Eeuo pipefail
cd "$(dirname "$0")"
# shellcheck source=deploy/runpod-common.sh
source ./runpod-common.sh

require_tools
require_api_key

POD_NAME="${POD_NAME:-ue-desktop}"
FORCE="${FORCE:-0}"
ALL=0
POD_ID="${POD_ID:-}"

for arg in "$@"; do
  case "$arg" in
    -y|--yes) FORCE=1 ;;
    --all)    ALL=1 ;;
    -*)       err "Unknown option: $arg"; exit 1 ;;
    *)        POD_ID="$arg" ;;
  esac
done

confirm() {
  local what="$1" reply
  [ "$FORCE" = "1" ] && return 0
  if [ ! -t 0 ]; then
    err "Refusing to terminate $what without confirmation in a non-interactive shell."
    err "Re-run with -y or FORCE=1 to proceed."
    return 1
  fi
  printf '\033[1;33m[runpod]\033[0m Terminate %s? [y/N] ' "$what" >&2
  read -r reply
  case "$reply" in y|Y|yes|YES) return 0 ;; *) return 1 ;; esac
}

terminate_one() {
  local id="$1"
  confirm "pod $id" || { warn "Skipped $id."; return 0; }
  log "Terminating $id..."
  do_api DELETE "/pods/$id" || return 1
  if api_ok; then
    log "Terminated $id."
  else
    err "Failed to terminate $id (HTTP $API_HTTP_CODE):"
    print_api_body
    return 1
  fi
}

if [ "$ALL" = "1" ]; then
  log "Finding pods named \"$POD_NAME\"..."
  do_api GET /pods || exit 1
  api_ok || { err "Failed to list pods (HTTP $API_HTTP_CODE):"; print_api_body; exit 1; }
  ids="$(printf '%s' "$API_BODY" | pods_array | jq -r --arg n "$POD_NAME" '.[] | select(.name==$n) | .id')"
  if [ -z "$ids" ]; then
    log "No pods named \"$POD_NAME\"."
    exit 0
  fi
  rc=0
  while IFS= read -r id; do
    [ -n "$id" ] || continue
    terminate_one "$id" || rc=1
  done <<<"$ids"
  exit "$rc"
fi

if [ -z "$POD_ID" ]; then
  err "No pod id given. Pass POD_ID=..., an id argument, or --all."
  exit 1
fi
terminate_one "$POD_ID"

#!/usr/bin/env bash
# =============================================================================
# Shared helpers for the Runpod deploy scripts. This file is *sourced*, not run.
#
# These scripts drive Runpod's REST API to start/stop a GPU pod running this
# image. No secrets live in the repo: your Runpod API key and the desktop
# password are supplied through environment variables at run time.
# =============================================================================

# Colored logging, matching the repo's other scripts.
log()  { printf '\033[1;34m[runpod]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[runpod][warn]\033[0m %s\n' "$*" >&2; }
err()  { printf '\033[1;31m[runpod][error]\033[0m %s\n' "$*" >&2; }

RUNPOD_API_BASE="${RUNPOD_API_BASE:-https://rest.runpod.io/v1}"

require_tools() {
  local missing=0 t
  for t in curl jq; do
    command -v "$t" >/dev/null 2>&1 || { err "Required tool not found: $t"; missing=1; }
  done
  [ "$missing" -eq 0 ] || exit 1
}

require_api_key() {
  if [ -z "${RUNPOD_API_KEY:-}" ]; then
    err "RUNPOD_API_KEY is not set."
    cat <<'HOWTO' >&2

Create an API key at https://www.runpod.io/console/user/settings ("API Keys")
and export it before running these scripts:

    export RUNPOD_API_KEY="rpa_..."

In CI, store it as a repository secret named RUNPOD_API_KEY.
HOWTO
    exit 1
  fi
}

# api METHOD PATH [JSON_BODY]
# Prints the response body, a newline, then the HTTP status code.
api() {
  local method="$1" path="$2" body="${3:-}"
  local args=(-sS -X "$method" "$RUNPOD_API_BASE$path"
              -H "Authorization: Bearer $RUNPOD_API_KEY"
              -H "Content-Type: application/json"
              -w $'\n%{http_code}')
  if [ -n "$body" ]; then
    curl "${args[@]}" -d "$body"
  else
    curl "${args[@]}"
  fi
}

# do_api METHOD PATH [BODY]
# Calls api(), splitting the result into the globals API_HTTP_CODE and API_BODY.
# Returns non-zero (with a friendly hint) on a transport/network error.
do_api() {
  local resp
  if ! resp="$(api "$@")"; then
    err "Network/curl error talking to Runpod ($1 $2)."
    warn "In a sandboxed web session the network policy may block rest.runpod.io —"
    warn "see https://code.claude.com/docs/en/claude-code-on-the-web"
    return 1
  fi
  API_HTTP_CODE="${resp##*$'\n'}"
  API_BODY="${resp%$'\n'*}"
  return 0
}

api_ok() { [ "${API_HTTP_CODE:-0}" -ge 200 ] && [ "${API_HTTP_CODE:-0}" -lt 300 ]; }

# Pretty-print the last API body (falls back to raw text if it is not JSON).
print_api_body() { printf '%s\n' "$API_BODY" | jq . 2>/dev/null || printf '%s\n' "$API_BODY"; }

# Runpod exposes http ports behind a per-pod HTTPS proxy at this hostname.
proxy_url() { printf 'https://%s-%s.proxy.runpod.net\n' "$1" "$2"; }

# Normalize a list response into a bare JSON array on stdout, regardless of
# whether the API returns an array or wraps it in {pods:[...]} / {data:[...]}.
pods_array() { jq -c 'if type=="array" then . else (.pods // .data // []) end'; }

#!/usr/bin/env bash
# =============================================================================
# Start a GPU pod on Runpod running this image
# (ghcr.io/david-256/unreal-engine-container). Opens a browser-based GPU
# desktop on port 6901 behind Runpod's HTTPS proxy.
#
# Configuration comes from environment variables (all optional except the API
# key). Nothing sensitive is stored in the repo.
#
# Usage:
#   RUNPOD_API_KEY=rpa_... VNC_PW='strong-pass' deploy/runpod-up.sh
#
# Common overrides (defaults shown):
#   POD_NAME=ue-desktop
#   IMAGE="ghcr.io/david-256/unreal-engine-container:latest"
#   GPU_TYPE="NVIDIA GeForce RTX 4090"   GPU_COUNT=1
#   CLOUD_TYPE=SECURE          # SECURE (datacenter) or COMMUNITY (cheaper)
#   CONTAINER_DISK_GB=30       # wiped on restart
#   VOLUME_GB=150              # persistent /workspace (0 = no volume)
#   VOLUME_PATH=/workspace
#   PORTS=6901/http            # comma-separated "port/proto" list
#
# Any of the image's env vars can be passed through too: VNC_USER,
# VNC_RESOLUTION, VNC_DPI, KASM_SSL, KASM_FRAMERATE, TZ, UNREAL_DOWNLOAD_URL,
# AUTO_INSTALL_UNREAL. Power users can merge extra env via POD_ENV_JSON='{...}'.
# =============================================================================
set -Eeuo pipefail
cd "$(dirname "$0")"
# shellcheck source=deploy/runpod-common.sh
source ./runpod-common.sh

require_tools
require_api_key

POD_NAME="${POD_NAME:-ue-desktop}"
IMAGE="${IMAGE:-ghcr.io/david-256/unreal-engine-container:latest}"
GPU_TYPE="${GPU_TYPE:-NVIDIA GeForce RTX 4090}"
GPU_COUNT="${GPU_COUNT:-1}"
CLOUD_TYPE="${CLOUD_TYPE:-SECURE}"
CONTAINER_DISK_GB="${CONTAINER_DISK_GB:-30}"
VOLUME_GB="${VOLUME_GB:-150}"
VOLUME_PATH="${VOLUME_PATH:-/workspace}"
PORTS="${PORTS:-6901/http}"
KASM_PORT="${KASM_PORT:-6901}"

if [ -z "${VNC_PW:-}" ]; then
  warn "VNC_PW is not set: the image will generate a random password and print it"
  warn "to the pod logs. Setting a strong VNC_PW is strongly recommended."
fi

# Build the pod env object from the variables that are actually set.
ENV_JSON='{}'
add_env() {
  local key="$1" val="${2:-}"
  [ -n "$val" ] || return 0
  ENV_JSON="$(jq -c --arg k "$key" --arg v "$val" '. + {($k): $v}' <<<"$ENV_JSON")"
}
add_env VNC_PW              "${VNC_PW:-}"
add_env VNC_USER            "${VNC_USER:-}"
add_env VNC_RESOLUTION      "${VNC_RESOLUTION:-}"
add_env VNC_DPI             "${VNC_DPI:-}"
add_env KASM_PORT           "$KASM_PORT"
add_env KASM_SSL            "${KASM_SSL:-}"
add_env KASM_FRAMERATE      "${KASM_FRAMERATE:-}"
add_env TZ                  "${TZ:-}"
add_env UNREAL_DOWNLOAD_URL "${UNREAL_DOWNLOAD_URL:-}"
add_env AUTO_INSTALL_UNREAL "${AUTO_INSTALL_UNREAL:-}"

# Escape hatch: merge an arbitrary JSON object of extra env vars.
if [ -n "${POD_ENV_JSON:-}" ]; then
  ENV_JSON="$(jq -c --argjson extra "$POD_ENV_JSON" '. + $extra' <<<"$ENV_JSON")"
fi

# Assemble the request body; jq guarantees correct escaping and typing.
body="$(jq -n \
  --arg     name          "$POD_NAME" \
  --arg     image         "$IMAGE" \
  --arg     gpu           "$GPU_TYPE" \
  --argjson gpuCount      "$GPU_COUNT" \
  --arg     cloudType     "$CLOUD_TYPE" \
  --argjson containerDisk "$CONTAINER_DISK_GB" \
  --arg     ports         "$PORTS" \
  --argjson env           "$ENV_JSON" \
  '{
     name:              $name,
     imageName:         $image,
     gpuTypeIds:        [$gpu],
     gpuCount:          $gpuCount,
     cloudType:         $cloudType,
     computeType:       "GPU",
     containerDiskInGb: $containerDisk,
     ports:             ($ports | split(",") | map(gsub("^\\s+|\\s+$"; ""))),
     env:               $env
   }')"

# Attach a persistent volume only when one is requested.
if [ "${VOLUME_GB}" -gt 0 ] 2>/dev/null; then
  body="$(jq -c --argjson v "$VOLUME_GB" --arg p "$VOLUME_PATH" \
            '. + {volumeInGb: $v, volumeMountPath: $p}' <<<"$body")"
fi

log "Creating pod \"$POD_NAME\": $GPU_COUNT x $GPU_TYPE ($CLOUD_TYPE)"
log "Image: $IMAGE"

do_api POST /pods "$body" || exit 1

if ! api_ok; then
  err "Runpod returned HTTP $API_HTTP_CODE:"
  print_api_body
  if printf '%s' "$API_BODY" | grep -qi 'gpu'; then
    warn "If this is about GPU availability, try CLOUD_TYPE=COMMUNITY or another GPU_TYPE."
    warn 'Valid GPU type ids look like: "NVIDIA GeForce RTX 4090", "NVIDIA RTX A6000", "NVIDIA A100 80GB PCIe".'
  fi
  exit 1
fi

POD_ID="$(printf '%s' "$API_BODY" | jq -r '.id // empty')"
if [ -z "$POD_ID" ]; then
  warn "Pod created but no id was found in the response:"
  print_api_body
  exit 0
fi

URL="$(proxy_url "$POD_ID" "$KASM_PORT")"
log "Pod created: $POD_ID"
log "Desktop URL (ready in ~1-2 min): $URL"
log "Log in as 'kasm_user' (or VNC_USER) with your VNC_PW."
log "Status:    POD_ID=$POD_ID deploy/runpod-status.sh"
log "Tear down: POD_ID=$POD_ID deploy/runpod-down.sh"

# Make results easy to consume from CI / other scripts.
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  { echo "pod_id=$POD_ID"; echo "url=$URL"; } >> "$GITHUB_OUTPUT"
fi
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### Runpod pod started"
    echo
    echo "- **Pod ID:** \`$POD_ID\`"
    echo "- **Desktop:** $URL"
    echo "- **GPU:** $GPU_COUNT x $GPU_TYPE ($CLOUD_TYPE)"
  } >> "$GITHUB_STEP_SUMMARY"
fi

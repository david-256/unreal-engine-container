#!/usr/bin/env bash
# =============================================================================
# Launch the Unreal Engine editor on the GPU.
#
# On Linux, Unreal uses the Vulkan RHI by default, which talks directly to the
# NVIDIA GPU (via the driver libraries injected by the container runtime).
# Any extra arguments are passed straight through to UnrealEditor, e.g. a
# .uproject path:
#   launch-unreal.sh /workspace/MyProject/MyProject.uproject
# =============================================================================
set -Eeuo pipefail

UNREAL_INSTALL_DIR="${UNREAL_INSTALL_DIR:-/workspace/UnrealEngine}"
EDITOR_BIN="$UNREAL_INSTALL_DIR/Engine/Binaries/Linux/UnrealEditor"

if [ ! -x "$EDITOR_BIN" ]; then
  echo "UnrealEditor not found at: $EDITOR_BIN" >&2
  echo "Install it first:  /opt/gpu-desktop/install-unreal.sh" >&2
  exit 1
fi

# Help Slate/GTK render crisply on HiDPI / 4K displays.
export QT_AUTO_SCREEN_SCALE_FACTOR="${QT_AUTO_SCREEN_SCALE_FACTOR:-1}"

# Optional OpenGL bridge for GPUs/setups where direct Vulkan presentation
# misbehaves; enable by setting USE_VGL=true (requires VirtualGL to be present).
if [ "${USE_VGL:-false}" = "true" ] && command -v vglrun >/dev/null 2>&1; then
  exec vglrun -d "${VGL_DISPLAY:-egl}" "$EDITOR_BIN" "$@"
fi

exec "$EDITOR_BIN" "$@"

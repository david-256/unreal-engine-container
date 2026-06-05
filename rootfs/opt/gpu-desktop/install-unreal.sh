#!/usr/bin/env bash
# =============================================================================
# Download and install a pre-built Linux Unreal Engine into the persistent
# workspace volume.
#
# The Unreal Engine is NOT bundled in this image: the Epic Games EULA forbids
# redistributing the engine in a public image. You provide the download (from
# your own Epic account), and it is installed into /workspace so it survives
# pod restarts.
#
# Usage:
#   UNREAL_DOWNLOAD_URL="https://...zip" install-unreal.sh
#   install-unreal.sh "https://...zip"
# =============================================================================
set -Eeuo pipefail

log()  { printf '\033[1;34m[unreal]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[unreal][warn]\033[0m %s\n' "$*" >&2; }
err()  { printf '\033[1;31m[unreal][error]\033[0m %s\n' "$*" >&2; }

UNREAL_INSTALL_DIR="${UNREAL_INSTALL_DIR:-/workspace/UnrealEngine}"
UNREAL_DOWNLOAD_URL="${UNREAL_DOWNLOAD_URL:-${1:-}}"
FORCE="${FORCE:-false}"

EDITOR_BIN="$UNREAL_INSTALL_DIR/Engine/Binaries/Linux/UnrealEditor"

if [ -x "$EDITOR_BIN" ] && [ "${FORCE,,}" != "true" ]; then
  log "Unreal Engine already present at $UNREAL_INSTALL_DIR (set FORCE=true to reinstall)."
  exit 0
fi

if [ -z "$UNREAL_DOWNLOAD_URL" ]; then
  err "No download URL provided."
  cat <<'HOWTO'

How to get a Linux Unreal Engine download link:
  1. Sign in at https://www.unrealengine.com/en-US/linux with your Epic account.
  2. Download the latest "Unreal Engine for Linux" archive, OR start the
     download and copy the direct link (right-click -> Copy link address).
  3. Provide it to this script, for example:
        UNREAL_DOWNLOAD_URL="<paste link>" /opt/gpu-desktop/install-unreal.sh
     or set UNREAL_DOWNLOAD_URL as a pod environment variable.

Note: links are tied to your session and may expire; grab a fresh one if the
download returns 403/expired.
HOWTO
  exit 1
fi

WORK="$(dirname "$UNREAL_INSTALL_DIR")/.ue-download"
ARCHIVE="$WORK/engine-archive"
EXTRACT="$WORK/extracted"
mkdir -p "$WORK" "$EXTRACT" "$UNREAL_INSTALL_DIR"

log "Downloading Unreal Engine (large: typically 20-40+ GB). This can take a while..."
curl -fL --retry 5 --retry-delay 5 -C - -o "$ARCHIVE" "$UNREAL_DOWNLOAD_URL"

log "Extracting archive..."
kind="$(file -b "$ARCHIVE" 2>/dev/null || echo unknown)"
case "$kind" in
  *Zip*)                unzip -q -o "$ARCHIVE" -d "$EXTRACT" ;;
  *gzip*|*XZ*|*bzip2*|*tar*) tar -xf "$ARCHIVE" -C "$EXTRACT" ;;
  *)
    case "$UNREAL_DOWNLOAD_URL" in
      *.zip)                       unzip -q -o "$ARCHIVE" -d "$EXTRACT" ;;
      *.tar.gz|*.tgz|*.tar.xz|*.txz|*.tar.bz2|*.tar) tar -xf "$ARCHIVE" -C "$EXTRACT" ;;
      *) err "Could not determine archive type (detected: $kind)."; exit 1 ;;
    esac ;;
esac

log "Locating engine root..."
found="$(find "$EXTRACT" -maxdepth 6 -type f -name UnrealEditor -path '*/Engine/Binaries/Linux/*' 2>/dev/null | head -n1 || true)"
if [ -z "$found" ]; then
  # Some archives ship the editor without the +x bit; match by directory layout.
  found="$(find "$EXTRACT" -maxdepth 6 -type d -path '*/Engine/Binaries/Linux' 2>/dev/null | head -n1 || true)"
  [ -n "$found" ] && found="$found/UnrealEditor"
fi
if [ -z "$found" ]; then
  err "Could not find Engine/Binaries/Linux/UnrealEditor inside the archive."
  exit 1
fi
ENGINE_ROOT="${found%/Engine/Binaries/Linux/UnrealEditor}"
log "Engine root: $ENGINE_ROOT"

log "Installing into $UNREAL_INSTALL_DIR ..."
# Same filesystem as the download dir, so this is a fast rename when possible.
shopt -s dotglob
if ! mv "$ENGINE_ROOT"/* "$UNREAL_INSTALL_DIR"/ 2>/dev/null; then
  rsync -a "$ENGINE_ROOT"/ "$UNREAL_INSTALL_DIR"/
fi
shopt -u dotglob

# Zip archives can drop the executable bit; restore it for engine binaries.
find "$UNREAL_INSTALL_DIR/Engine/Binaries/Linux" -maxdepth 1 -type f -exec chmod +x {} + 2>/dev/null || true
chmod +x "$UNREAL_INSTALL_DIR/Engine/Build/BatchFiles/"*.sh 2>/dev/null || true

log "Cleaning up temporary files..."
rm -rf "$WORK"

if [ -x "$EDITOR_BIN" ]; then
  log "Done. Launch the editor with: /opt/gpu-desktop/launch-unreal.sh"
else
  warn "Install finished but $EDITOR_BIN is not executable. Check the archive contents."
fi

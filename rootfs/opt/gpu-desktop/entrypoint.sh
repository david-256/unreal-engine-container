#!/usr/bin/env bash
# =============================================================================
# Container entrypoint: configure auth + display, then start the KasmVNC
# desktop and keep the container alive while streaming logs.
# =============================================================================
set -Eeuo pipefail

log()  { printf '\033[1;34m[desktop]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[desktop][warn]\033[0m %s\n' "$*" >&2; }
err()  { printf '\033[1;31m[desktop][error]\033[0m %s\n' "$*" >&2; }

export HOME="${HOME:-/root}"
export USER="${USER:-root}"
export DISPLAY="${DISPLAY:-:1}"

# ---- configuration (all overridable via environment variables) --------------
VNC_USER="${VNC_USER:-kasm_user}"
KASM_PORT="${KASM_PORT:-6901}"
VNC_RESOLUTION="${VNC_RESOLUTION:-1920x1080}"
VNC_DPI="${VNC_DPI:-96}"
KASM_FRAMERATE="${KASM_FRAMERATE:-30}"
KASM_SSL="${KASM_SSL:-false}"
KASM_HW3D="${KASM_HW3D:-false}"
DRINODE="${DRINODE:-/dev/dri/renderD128}"
WORKSPACE_DIR="${WORKSPACE_DIR:-/workspace}"
AUTO_INSTALL_UNREAL="${AUTO_INSTALL_UNREAL:-false}"

mkdir -p "$WORKSPACE_DIR" "$HOME/.vnc" "$HOME/Desktop"

# ---- password / web basic-auth ----------------------------------------------
# KasmVNC reads ~/.kasmpasswd; the password is stored as a $5$kasm$ SHA-256
# crypt hash. If no password is supplied we generate a strong random one and
# print it once, so the desktop is never left open with a known default.
GENERATED_PW=0
if [ -z "${VNC_PW:-}" ]; then
  VNC_PW="$(openssl rand -base64 18 | tr -dc 'A-Za-z0-9' | cut -c1-16)"
  GENERATED_PW=1
fi
PW_HASH="$(openssl passwd -5 -salt kasm "$VNC_PW")"
printf '%s:%s:ow\n' "$VNC_USER" "$PW_HASH" > "$HOME/.kasmpasswd"
chmod 600 "$HOME/.kasmpasswd"

# ---- SSL mode ----------------------------------------------------------------
# Default: plain HTTP inside the container. On Runpod the platform proxy adds
# real HTTPS (valid certificate) in front of it. Set KASM_SSL=true to make
# KasmVNC serve HTTPS itself with a self-signed cert (for direct/local access).
if [ "${KASM_SSL,,}" = "true" ]; then REQUIRE_SSL=true; else REQUIRE_SSL=false; fi
write_kasm_yaml() {
  cat > "$1" <<EOF
network:
  interface: 0.0.0.0
  ssl:
    require_ssl: ${REQUIRE_SSL}
    pem_certificate: /etc/ssl/certs/ssl-cert-snakeoil.pem
    pem_key: /etc/ssl/private/ssl-cert-snakeoil.key
EOF
}
# Write to both the user- and server-level config paths so the SSL toggle
# applies regardless of which one KasmVNC reads first.
mkdir -p /etc/kasmvnc
write_kasm_yaml "$HOME/.vnc/kasmvnc.yaml"
write_kasm_yaml "/etc/kasmvnc/kasmvnc.yaml" 2>/dev/null || true

# ---- HiDPI / 4K font scaling -------------------------------------------------
cat > "$HOME/.Xresources" <<EOF
Xft.dpi: ${VNC_DPI}
Xft.antialias: true
Xft.hinting: true
Xft.hintstyle: hintslight
Xft.rgba: rgb
EOF

# Desktop session script (dbus + audio + XFCE).
install -m 0755 /etc/gpu-desktop/xstartup "$HOME/.vnc/xstartup"

# ---- optional GPU framebuffer acceleration for KasmVNC -----------------------
HW3D_ARGS=()
if [ "${KASM_HW3D,,}" = "true" ]; then
  if [ -e "$DRINODE" ]; then
    HW3D_ARGS=(-hw3d -drinode "$DRINODE")
    log "KasmVNC hardware 3D enabled on $DRINODE"
  else
    warn "KASM_HW3D=true but render node $DRINODE is missing; continuing without it"
  fi
fi

# ---- GPU sanity check --------------------------------------------------------
if command -v nvidia-smi >/dev/null 2>&1 && nvidia-smi -L >/dev/null 2>&1; then
  nvidia-smi -L | sed 's/^/[desktop] GPU: /'
else
  warn "No NVIDIA GPU detected. On Runpod pick a GPU pod; with 'docker run' add '--gpus all'."
fi

# ---- clean any stale X locks (e.g. after a restart) -------------------------
vncserver -kill "$DISPLAY" >/dev/null 2>&1 || true
rm -f "/tmp/.X${DISPLAY#:}-lock" "/tmp/.X11-unix/X${DISPLAY#:}" 2>/dev/null || true

# ---- ensure the hostname resolves -------------------------------------------
# KasmVNC's vncserver aborts at startup if it cannot resolve the machine's
# hostname. Some hosts (e.g. Runpod) give the container a hostname that is not
# present in /etc/hosts, which makes the desktop crash-loop with
# "KasmVNC failed to start". Map it to loopback when it does not resolve.
host="${HOSTNAME:-$(cat /proc/sys/kernel/hostname 2>/dev/null || true)}"
if [ -n "$host" ] && ! getent hosts "$host" >/dev/null 2>&1; then
  printf '127.0.0.1 %s\n' "$host" >> /etc/hosts 2>/dev/null \
    && log "Added '$host' to /etc/hosts (hostname was not resolvable)" \
    || warn "Could not update /etc/hosts; vncserver may fail to resolve '$host'"
fi

# ---- start the desktop -------------------------------------------------------
log "Starting KasmVNC (display ${DISPLAY}, web port ${KASM_PORT}, ssl=${REQUIRE_SSL}, ${VNC_RESOLUTION}@${VNC_DPI}dpi)"
# Capture vncserver's own output so a startup failure shows *why*, instead of
# silently crash-looping.
if ! vncserver "$DISPLAY" \
  -websocketPort "$KASM_PORT" \
  -httpd "${KASM_VNC_PATH:-/usr/share/kasmvnc}/www" \
  -geometry "$VNC_RESOLUTION" \
  -depth 24 \
  -FrameRate="$KASM_FRAMERATE" \
  -interface 0.0.0.0 \
  -BlacklistThreshold=0 \
  -FreeKeyMappings \
  "${HW3D_ARGS[@]}" \
  </dev/null >/tmp/vncserver-start.log 2>&1; then
  err "KasmVNC failed to start. vncserver output:"
  cat /tmp/vncserver-start.log 2>/dev/null || true
  err "KasmVNC session log(s):"
  cat "$HOME"/.vnc/*.log 2>/dev/null || true
  exit 1
fi

# ---- optional: install Unreal Engine on first start --------------------------
if [ "${AUTO_INSTALL_UNREAL,,}" = "true" ]; then
  log "AUTO_INSTALL_UNREAL=true -> launching Unreal installer in the background"
  ( /opt/gpu-desktop/install-unreal.sh || err "Unreal installation failed (see log above)" ) &
fi

# ---- access banner -----------------------------------------------------------
cat <<EOF

==============================================================================
  GPU Remote Desktop is up
------------------------------------------------------------------------------
  Username : ${VNC_USER}
EOF
if [ "$GENERATED_PW" -eq 1 ]; then
  cat <<EOF
  Password : ${VNC_PW}    <-- auto-generated; set VNC_PW to choose your own
EOF
else
  cat <<EOF
  Password : (the value you passed in VNC_PW)
EOF
fi
cat <<EOF
  Web port : ${KASM_PORT} (inside the container)

  Runpod   : open the HTTP ${KASM_PORT} endpoint of your pod, e.g.
             https://<POD_ID>-${KASM_PORT}.proxy.runpod.net
  Local    : http://localhost:${KASM_PORT}  (or https:// if KASM_SSL=true)
==============================================================================

EOF

# ---- keep PID 1 alive + surface desktop logs --------------------------------
trap 'log "Stopping desktop..."; vncserver -kill "$DISPLAY" >/dev/null 2>&1 || true; exit 0' TERM INT
touch "$HOME/.vnc/keepalive.log"
exec tail -F "$HOME"/.vnc/*.log

# syntax=docker/dockerfile:1

# =============================================================================
# GPU-accelerated Linux remote desktop (KasmVNC + CUDA + Vulkan)
# Browser-accessible over HTTPS, password protected, tuned for NVIDIA GPUs.
# Designed to run as a cloud GPU container (e.g. Runpod) and to host
# heavy 3D applications such as the Unreal Engine editor.
# =============================================================================

# CUDA runtime base. Override with --build-arg CUDA_TAG=... to bump CUDA.
ARG CUDA_TAG=12.4.1-runtime-ubuntu22.04
FROM nvidia/cuda:${CUDA_TAG}

# ---- build-time configuration -----------------------------------------------
ARG KASMVNC_VERSION=1.3.4
ARG TARGETARCH=amd64
ARG DEBIAN_FRONTEND=noninteractive

# OCI metadata (filled in by CI). Kept generic on purpose.
ARG VERSION=dev
ARG BUILD_DATE
ARG VCS_REF
LABEL org.opencontainers.image.title="gpu-remote-desktop" \
      org.opencontainers.image.description="GPU-accelerated Linux remote desktop (KasmVNC + CUDA + Vulkan) accessible over HTTPS with password authentication." \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.created="${BUILD_DATE}" \
      org.opencontainers.image.revision="${VCS_REF}"

# ---- runtime environment defaults -------------------------------------------
# NVIDIA container runtime reads these to inject the driver + Vulkan/EGL/GL
# userspace libraries. "graphics" (included in "all") is required for Vulkan.
ENV NVIDIA_VISIBLE_DEVICES=all \
    NVIDIA_DRIVER_CAPABILITIES=all \
    LANG=en_US.UTF-8 \
    LANGUAGE=en_US:en \
    LC_ALL=en_US.UTF-8 \
    TZ=UTC \
    HOME=/root \
    USER=root \
    DISPLAY=:1 \
    SHELL=/bin/bash \
    KASM_VNC_PATH=/usr/share/kasmvnc \
    WORKSPACE_DIR=/workspace \
    UNREAL_INSTALL_DIR=/workspace/UnrealEngine

# ---- system packages --------------------------------------------------------
RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl wget gnupg2 locales tzdata tini sudo openssl jq file \
      rsync unzip zip xz-utils bzip2 git nano less net-tools iproute2 procps psmisc \
      python3 python3-pip \
      # --- XFCE desktop (lean but complete) ---
      xfce4-session xfwm4 xfdesktop4 xfce4-panel xfce4-settings xfsettingsd \
      xfce4-terminal thunar mousepad xfconf \
      dbus-x11 x11-xserver-utils x11-utils xauth \
      fonts-dejavu fonts-liberation fonts-noto-core \
      # --- audio (streamed to the browser by KasmVNC) ---
      pulseaudio pulseaudio-utils \
      # --- OpenGL / Vulkan loaders + diagnostics ---
      libgl1 libglu1-mesa libglvnd0 libegl1 libgles2 libglx0 \
      mesa-utils mesa-vulkan-drivers libvulkan1 vulkan-tools \
      # --- self-signed cert provider for KasmVNC HTTPS mode ---
      ssl-cert \
      # --- common runtime libs for 3D apps / the Unreal Engine editor ---
      libsdl2-2.0-0 libfontconfig1 libfreetype6 \
      libnss3 libnspr4 libasound2 \
      libxss1 libxtst6 libxrandr2 libxrender1 libxext6 libxi6 libxfixes3 \
      libxcursor1 libxdamage1 libxcomposite1 libxkbcommon0 libxkbcommon-x11-0 \
      libx11-6 libx11-xcb1 libxcb1 libxcb-randr0 libxcb-xkb1 libxcb-icccm4 \
      libxcb-image0 libxcb-keysyms1 libxcb-render-util0 libxcb-shape0 libxcb-xinerama0 \
      libgbm1 libdrm2 libpci3 zlib1g \
    && locale-gen en_US.UTF-8 \
    && apt-get clean && rm -rf /var/lib/apt/lists/*

# ---- KasmVNC server (modern, web-native VNC with built-in HTTPS) ------------
RUN set -eux; \
    url="https://github.com/kasmtech/KasmVNC/releases/download/v${KASMVNC_VERSION}/kasmvncserver_jammy_${KASMVNC_VERSION}_${TARGETARCH}.deb"; \
    curl -fSL --retry 5 --retry-delay 3 -o /tmp/kasmvnc.deb "$url"; \
    apt-get update; \
    apt-get install -y --no-install-recommends /tmp/kasmvnc.deb; \
    rm -f /tmp/kasmvnc.deb; \
    apt-get clean; rm -rf /var/lib/apt/lists/*

# ---- self-signed certificate (used only when KASM_SSL=true) -----------------
RUN make-ssl-cert generate-default-snakeoil --force-overwrite || true

# ---- project files (entrypoint, helpers, desktop launchers, configs) --------
COPY rootfs/ /
RUN chmod +x /opt/gpu-desktop/*.sh \
    && mkdir -p /workspace /root/Desktop \
    && cp /usr/share/applications/unreal-*.desktop /root/Desktop/ 2>/dev/null || true \
    && chmod +x /root/Desktop/*.desktop 2>/dev/null || true

EXPOSE 6901
VOLUME ["/workspace"]
WORKDIR /workspace

# tini reaps zombies and forwards signals for a clean shutdown.
ENTRYPOINT ["/usr/bin/tini", "--", "/opt/gpu-desktop/entrypoint.sh"]

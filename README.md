# GPU Remote Desktop (CUDA + Vulkan + KasmVNC)

[![build-image](https://github.com/david-256/unreal-engine-container/actions/workflows/build-image.yml/badge.svg)](https://github.com/david-256/unreal-engine-container/actions/workflows/build-image.yml)

A ready-to-run container image for a **GPU-accelerated Linux desktop you use from
your web browser** — encrypted over HTTPS and protected by a password. It is
built for cloud GPU hosts with NVIDIA cards (such as [Runpod](https://runpod.io))
and is tuned to run heavy 3D software like the **Unreal Engine** editor.

Think of it as your own remote workstation: spin up a GPU pod, open a URL, type a
password, and you are on a full Linux desktop with a real NVIDIA GPU behind it.

## Why this project exists

Modern 3D tools — game engines, renderers, simulators — need a capable GPU. Not
every machine has one. Instead of buying hardware, you can rent a cloud GPU by
the hour and drive a full graphical desktop from any browser, including a laptop
with no dedicated graphics card. This image packages everything needed for that:
the GPU stack (CUDA + Vulkan/OpenGL), a lightweight desktop, and a secure
browser-based remote-desktop server — with first-class support for crisp output
on high-resolution (4K) monitors.

## Features

- 🖥️ **Browser-based desktop** via [KasmVNC](https://github.com/kasmtech/KasmVNC)
  — no client to install, works on any modern browser.
- 🔒 **HTTPS + password** — the connection is encrypted and the desktop is locked
  behind a password, so a leaked/guessed URL alone does not grant access.
- 🎮 **NVIDIA GPU ready** — CUDA runtime plus the Vulkan and OpenGL loaders, so
  GPU-accelerated apps (Unreal Engine uses Vulkan on Linux) run on the real GPU.
- 🟦 **Unreal Engine friendly** — all common engine runtime libraries are
  pre-installed; a helper installs the engine into a persistent volume on demand.
- 🖼️ **4K / HiDPI aware** — dynamic resolution that follows your browser window
  plus adjustable DPI scaling for sharp, correctly-sized UI.
- 🔊 **Audio** streamed to the browser.
- ⚙️ **Fully env-var configurable** — passwords and tuning live in environment
  variables (see the table below), nothing sensitive is baked into the image.
- 🤖 **Automated public builds** — every version tag is built by GitHub Actions
  and published to the GitHub Container Registry (GHCR), free and public.

## How it works

```
Browser  ──HTTPS──▶  Runpod proxy  ──HTTP──▶  KasmVNC (:6901)  ──▶  XFCE desktop
                     (valid TLS cert)         (password auth)        + NVIDIA GPU
                                                                     (CUDA/Vulkan)
```

- **Base:** `nvidia/cuda` (Ubuntu 22.04) — provides the CUDA runtime; the NVIDIA
  Container Toolkit on the host injects the GPU driver, Vulkan and OpenGL
  libraries at runtime.
- **Desktop:** a lean XFCE session.
- **Remote access:** KasmVNC serves the desktop to the browser and enforces the
  password. Behind Runpod's proxy it runs as plain HTTP and the proxy supplies a
  valid HTTPS certificate; for direct/local use it can serve self-signed HTTPS
  itself (`KASM_SSL=true`).

---

## Quick start on Runpod

1. **Create a custom template** (Runpod → *Templates* → *New Template*):
   - **Container image:** `ghcr.io/david-256/unreal-engine-container:latest`
   - **Container disk:** generous if you will install Unreal (e.g. **30 GB**).
   - **Volume disk:** large enough for the engine + projects — **150 GB+**
     recommended — mounted at **`/workspace`**.
   - **Expose HTTP ports:** `6901`
   - **Environment variables:** at minimum set `VNC_PW` (see the table below).
2. **Deploy a pod** from the template on a GPU of your choice.
3. When the pod is running, open the **HTTP 6901** endpoint. Runpod gives you a
   URL like `https://<POD_ID>-6901.proxy.runpod.net` with a valid HTTPS
   certificate.
4. Log in with username **`kasm_user`** and the password you set in `VNC_PW`.
   (If you did not set one, a random password is generated and printed in the
   pod **logs** — open them to read it.)

> The proxy URL is somewhat predictable, so **the password is what actually
> protects your desktop. Always set a strong `VNC_PW`.**

## Why Runpod: persistent, reattachable storage

A practical reason to prefer Runpod (at least for now) is its **network
volumes** — persistent storage that lives independently of any single pod and
can be **reattached to a new pod later** (within the same data center). That fits
this image perfectly: install the Unreal Engine once into `/workspace`, tear the
pod down so you stop paying for the GPU, then bring up a fresh pod with the same
volume next time — no re-downloading tens of gigabytes.

As of writing, Vast.ai ties storage to the individual instance and has no
equivalent portable network volume you can detach and reattach across instances,
so Runpod is the better home for a persistent Unreal workspace here. (Provider
features change; verify current offerings before deciding.)

## Quick start locally (with an NVIDIA GPU)

Requires Docker and the [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html).

```bash
docker run -d --rm --gpus all \
  --shm-size=1g \
  -p 6901:6901 \
  -e VNC_PW="change-me-please" \
  -v ue-workspace:/workspace \
  ghcr.io/david-256/unreal-engine-container:latest

# then open http://localhost:6901  (user: kasm_user)
```

Or use the provided `docker-compose.yml` (edit the image/password first):

```bash
docker compose up
```

---

## Environment variables

| Variable | Default | Description |
|---|---|---|
| `VNC_PW` | _(random, printed to logs)_ | **Desktop login password. Set this.** If unset, a strong random one is generated and shown once in the logs. |
| `VNC_USER` | `kasm_user` | Login username. |
| `VNC_RESOLUTION` | `1920x1080` | Initial desktop resolution. KasmVNC auto-resizes to your browser window, so this is mainly the startup size. |
| `VNC_DPI` | `96` | UI/font scaling DPI. Use `144` (150 %) or `192` (200 %) for a 4K monitor. |
| `KASM_PORT` | `6901` | Web port inside the container (expose this on Runpod). |
| `KASM_SSL` | `false` | `false` = serve plain HTTP (correct behind the Runpod proxy, which provides HTTPS). `true` = serve self-signed HTTPS directly (local/direct access). |
| `KASM_FRAMERATE` | `30` | Max frames/second streamed. Raise to `60` for smoother motion (more bandwidth). |
| `KASM_HW3D` | `false` | `true` enables KasmVNC GPU framebuffer acceleration (needs a DRI render node). |
| `DRINODE` | `/dev/dri/renderD128` | Render node used when `KASM_HW3D=true`. |
| `NVIDIA_VISIBLE_DEVICES` | `all` | Which GPUs to expose to the container. |
| `NVIDIA_DRIVER_CAPABILITIES` | `all` | Driver capabilities; must include `graphics` for Vulkan (included in `all`). |
| `UNREAL_DOWNLOAD_URL` | _(empty)_ | Direct link to a **pre-built Linux Unreal Engine** archive from your Epic account (used by the installer). |
| `UNREAL_INSTALL_DIR` | `/workspace/UnrealEngine` | Where the engine is installed (on the persistent volume). |
| `AUTO_INSTALL_UNREAL` | `false` | `true` runs the Unreal installer automatically on start (needs `UNREAL_DOWNLOAD_URL`). |
| `WORKSPACE_DIR` | `/workspace` | Persistent data directory — mount your volume here. |
| `TZ` | `UTC` | Timezone, e.g. `Europe/Berlin`. |

No password or other secret is ever baked into the image — everything is supplied
at runtime through these variables.

---

## Installing Unreal Engine

> **The Unreal Engine is intentionally *not* included in this image.** Epic's
> EULA forbids redistributing the engine inside a public image, so you install it
> yourself from your own Epic account. It is placed on the `/workspace` volume and
> therefore persists across pod restarts — you only download it once per volume.

**Get a download link**

1. Sign in at <https://www.unrealengine.com/en-US/linux> with your Epic account.
2. Download the latest *Unreal Engine for Linux* archive, **or** start the
   download and copy the direct link (right-click → *Copy link address*).

**Install it** (inside the desktop, open a terminal):

```bash
UNREAL_DOWNLOAD_URL="<paste your link>" /opt/gpu-desktop/install-unreal.sh
```

or set `UNREAL_DOWNLOAD_URL` as a pod environment variable and either run the
script, double-click the **“Install Unreal Engine”** desktop icon, or set
`AUTO_INSTALL_UNREAL=true` to install on first boot.

The archive is large (typically 20–40 GB), so make sure your `/workspace` volume
has enough space. The download resumes if interrupted.

**Launch the editor**

```bash
/opt/gpu-desktop/launch-unreal.sh
# optionally with a project:
/opt/gpu-desktop/launch-unreal.sh /workspace/MyProject/MyProject.uproject
```

or use the **“Unreal Editor”** desktop icon. On Linux, Unreal renders through
**Vulkan** on the NVIDIA GPU by default.

> Prefer to **build from source**? Link your GitHub account to Epic, clone
> `EpicGames/UnrealEngine`, then run `Setup.sh`, `GenerateProjectFiles.sh` and
> `make` into `/workspace`. This image already contains the editor's runtime
> dependencies.

---

## 4K / HiDPI tips

- KasmVNC matches the desktop resolution to your browser window. **Maximise the
  browser** (or go fullscreen) on your 4K monitor to get a true high-resolution,
  sharp image.
- Increase `VNC_DPI` so the UI is not tiny: try `144` (150 %) or `192` (200 %).
- For smoother motion at high resolution, raise `KASM_FRAMERATE` (e.g. `60`) —
  this uses more bandwidth.
- In the KasmVNC toolbar (left edge of the screen) you can tune streaming
  quality; pick a higher quality for sharper still images.
- In Unreal, enable *Editor Preferences → Appearance → Enable High DPI Support*
  for crisp editor UI.

## Verifying the GPU

Open a terminal in the desktop and run:

```bash
nvidia-smi          # should list your GPU
vulkaninfo | head   # should report an NVIDIA Vulkan device
glxinfo -B          # OpenGL renderer info
```

If `nvidia-smi` shows nothing, the pod has no GPU attached, or (locally) you
forgot `--gpus all`.

---

## Image tags & automated builds

Images are published to **GHCR**, free and public:

```
ghcr.io/david-256/unreal-engine-container:latest     # newest from the main branch
ghcr.io/david-256/unreal-engine-container:1.2.3      # a specific release
ghcr.io/david-256/unreal-engine-container:1.2        # latest 1.2.x
```

The GitHub Actions workflow (`.github/workflows/build-image.yml`) runs on every
push. It **publishes** only for the `main` branch and for version tags; other
branches and pull requests are built for validation only.

**Cut a release** (this triggers a published, versioned build):

```bash
git tag v1.0.0
git push origin v1.0.0
```

> First publish: after the first successful build, open the package on GitHub
> (your profile → *Packages*) and set its visibility to **Public** if it isn't
> already. GHCR packages can default to private.

## Building locally

```bash
docker build -t gpu-remote-desktop .
# bump CUDA if you like:
docker build --build-arg CUDA_TAG=12.6.3-runtime-ubuntu22.04 -t gpu-remote-desktop .
```

---

## Security notes

- **Always set a strong `VNC_PW`.** The Runpod proxy URL is guessable; the
  password is your real access control.
- Behind the Runpod proxy you get encrypted HTTPS for free. For direct/local
  exposure, set `KASM_SSL=true` to serve HTTPS (self-signed; the browser will
  warn once).
- The image contains **no secrets and no personal data** — all credentials are
  provided at runtime via environment variables.
- Treat the pod as a single-user workstation; don't expose extra ports you don't
  need.

## Unreal Engine licensing

The Unreal Engine is owned by Epic Games and governed by the
[Unreal Engine EULA](https://www.unrealengine.com/eula). The EULA does **not**
allow redistributing the engine inside a public container image, which is exactly
why this image ships *without* it and installs it from your own account instead.
The MIT license in this repo covers only the wrapper (Dockerfile, scripts, docs).

## Troubleshooting

| Symptom | Fix |
|---|---|
| Black screen after login | Give it a few seconds; if it persists, increase `--shm-size` (use `1g`+) and check the pod logs. |
| `nvidia-smi` not found / no GPU | Use a GPU pod on Runpod, or add `--gpus all` locally; ensure the NVIDIA Container Toolkit is installed. |
| Vulkan can't see the GPU | Ensure `NVIDIA_DRIVER_CAPABILITIES` includes `graphics` (default `all`). Check `vulkaninfo`. |
| Runpod page won't load | Confirm port `6901` is exposed as an **HTTP** port and that `KASM_SSL` is `false` (default) so the proxy can reach the HTTP backend. |
| Forgot the password | Set `VNC_PW` and restart the pod, or read the generated one from the logs. |
| Desktop icons won't launch | Right-click the icon → *Allow Launching* (XFCE marks new launchers untrusted). |
| Unreal editor won't start | Run `/opt/gpu-desktop/launch-unreal.sh` from a terminal to see errors; ensure the install finished and `/workspace` has free space. |

## License

MIT — see [LICENSE](LICENSE). The Unreal Engine is licensed separately by Epic
Games and is not part of this repository or image.

# Deploy to Runpod (GPU cloud)

Scripts to start, inspect, and stop a GPU pod on [Runpod](https://runpod.io)
running this image — a browser-based GPU desktop on port `6901` behind Runpod's
HTTPS proxy. They call the Runpod REST API directly (`curl` + `jq`), so there is
nothing to install beyond those two tools.

**No secrets live in the repo.** Your Runpod API key and the desktop password
are read from environment variables at run time.

## One-time setup

1. **Get a Runpod API key:** Runpod console → *Settings* → *API Keys* → create
   one (looks like `rpa_...`).
2. **Export it** (and a desktop password):

   ```bash
   export RUNPOD_API_KEY="rpa_..."
   export VNC_PW="a-strong-password"
   ```

> Running this from a Claude Code **web/sandbox session?** Outbound traffic is
> governed by the environment's network policy. The script needs to reach
> `rest.runpod.io`; if it can't, pick a network policy that allows it when you
> create the environment. See the
> [Claude Code on the web docs](https://code.claude.com/docs/en/claude-code-on-the-web).
> Provide `RUNPOD_API_KEY` as an environment variable in the environment config
> (not committed to the repo).

## Start a pod

```bash
deploy/runpod-up.sh
```

Prints the pod id and a desktop URL like `https://<POD_ID>-6901.proxy.runpod.net`
(ready ~1–2 minutes later). Log in as `kasm_user` with your `VNC_PW`.

Override anything via environment variables (defaults shown):

| Variable | Default | Meaning |
|---|---|---|
| `POD_NAME` | `ue-desktop` | Pod name. |
| `IMAGE` | `ghcr.io/david-256/unreal-engine-container:latest` | Image to run. |
| `GPU_TYPE` | `NVIDIA GeForce RTX 4090` | GPU type id (see below). |
| `GPU_COUNT` | `1` | Number of GPUs. |
| `CLOUD_TYPE` | `SECURE` | `SECURE` (datacenter) or `COMMUNITY` (cheaper). |
| `CONTAINER_DISK_GB` | `30` | Container disk (wiped on restart). |
| `VOLUME_GB` | `150` | Persistent `/workspace` volume (`0` = none). |
| `VOLUME_PATH` | `/workspace` | Volume mount path. |
| `PORTS` | `6901/http` | Comma-separated `port/proto` list. |

Any of the image's env vars are passed through if set: `VNC_USER`,
`VNC_RESOLUTION`, `VNC_DPI`, `KASM_SSL`, `KASM_FRAMERATE`, `TZ`,
`UNREAL_DOWNLOAD_URL`, `AUTO_INSTALL_UNREAL`. For anything else, merge a JSON
object via `POD_ENV_JSON='{"FOO":"bar"}'`.

Example — cheaper community A6000, auto-installing Unreal on boot:

```bash
CLOUD_TYPE=COMMUNITY \
GPU_TYPE="NVIDIA RTX A6000" \
UNREAL_DOWNLOAD_URL="https://...epic-linux-archive..." \
AUTO_INSTALL_UNREAL=true \
deploy/runpod-up.sh
```

Common GPU type ids: `"NVIDIA GeForce RTX 4090"`, `"NVIDIA GeForce RTX 3090"`,
`"NVIDIA RTX A6000"`, `"NVIDIA RTX A5000"`, `"NVIDIA A100 80GB PCIe"`,
`"NVIDIA H100 80GB HBM3"`.

## Check status

```bash
deploy/runpod-status.sh            # table of all pods + their desktop URLs
deploy/runpod-status.sh <POD_ID>   # full JSON for one pod
```

## Stop a pod

```bash
POD_ID=<id> deploy/runpod-down.sh     # asks for confirmation
deploy/runpod-down.sh <id> -y         # no prompt
deploy/runpod-down.sh --all -y        # every pod named $POD_NAME
```

Terminating destroys the pod and its container disk. A persistent network
volume (if used) is managed/billed separately by Runpod and is **not** removed.
**A running GPU pod costs money — tear it down when you're done.**

## Run it from GitHub Actions (manual)

`.github/workflows/deploy-runpod.yml` lets you start a pod from the **Actions**
tab without a local shell. It is **manual-only** (`workflow_dispatch`) and never
runs on push.

1. Add a repo secret `RUNPOD_API_KEY` (and optionally `VNC_PW`) under
   *Settings → Secrets and variables → Actions*.
2. *Actions → deploy-runpod → Run workflow*, pick the GPU/disk inputs.
3. The pod id and desktop URL appear in the run's **summary**.

(The workflow only starts pods. Stop them with `runpod-down.sh` or from the
Runpod console so a forgotten secret can't rack up cost.)

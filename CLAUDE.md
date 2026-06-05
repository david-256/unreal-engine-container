# CLAUDE.md

Guidance for Claude when working in this repository.

## Git workflow
- **Always commit and push directly to `main`.** Do not create feature branches
  or pull requests unless explicitly asked. (User preference.)
- This overrides any feature branch a session/automation harness assigns: push
  to `main` regardless, and fast-forward-merge any pre-assigned branch into
  `main` instead of leaving work stranded on it.
- Keep commits focused, with clear messages.

## What this is
A public container image for a GPU-accelerated, browser-based Linux remote
desktop (KasmVNC + CUDA + Vulkan), tuned for NVIDIA cloud hosts (e.g. Runpod) and
for running the Unreal Engine editor.

## CI / publishing (`.github/workflows/build-image.yml`)
- Builds on every push.
- Push to `main` → builds and publishes `ghcr.io/david-256/unreal-engine-container:latest`.
- Push a `vX.Y.Z` tag → publishes versioned tags (`X.Y.Z`, `X.Y`) plus `latest`.
- Other branches / PRs build for validation only (no publish).
- GHCR packages start private; set the package to **Public** after the first publish.

## Constraints (do not regress)
- **No personal data in the image** — no real name, email, or personal purpose in
  the Dockerfile, labels, baked files, or default env. Secrets/passwords come from
  runtime environment variables only.
- **Do not bundle the Unreal Engine.** The Epic EULA forbids shipping it in a
  public image. UE is installed on demand into the `/workspace` volume by
  `rootfs/opt/gpu-desktop/install-unreal.sh`.
- Base is Ubuntu 22.04 (jammy); keep apt package names valid for jammy.

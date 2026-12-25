<div align="right">

[![License: MIT](https://img.shields.io/badge/license-MIT-blue?style=for-the-badge)](LICENSE)
[![ww](https://img.shields.io/badge/ww--working--wuff-kelpie--shell-black?style=for-the-badge)](https://github.com/toxicwind/ww)
[![Bun nightly](https://img.shields.io/badge/bun-1.4.x--canary-f9f1e1?style=for-the-badge&logo=bun)](https://bun.sh)

</div>

# ww — Working Wuff 🐕

**The pens's visual desktop shell** — an Australian-kelpie-themed fork of
end-4's `dots-hyprland` (the `illogical-impulse` quickshell rice), hardened
for **CachyOS / AMD Ryzen 7 8700F / RTX 3090 (SM_86) / 62 GiB DDR5**.

The handle: upstream's shell is `ii` (**i**llogical-**i**mpulse initials).
Ours is `ww` — **W**orking **W**uff — same two-word-initials pattern, kelpie
spirit: the herding dog that rounds up your desktop and never stops.

```ascii
  ╔══════════════════════════════════════════════════════════════╗
  ║  ww — Working Wuff (Australian kelpie mascot)                ║
  ║  ──────────────────────────────────────────                  ║
  ║  • Hyprland + QuickShell Wayland desktop environment         ║
  ║  • Declarative install.conf.yaml & flat package manifest     ║
  ║  • Male furry e621 wallpapers (SFW, score>80, auto-upscale) ║
  ║  • Art/Anime/Furry-aware focus detection (Canny edges)      ║
  ║  • Crash-proof grim+slurp screenshot pipeline               ║
  ║  • Mac Launcher (114-app Launchpad for QuickShell)          ║
  ║  • PAM keyring (no more gnome-keyring-daemon --start)       ║
  ║  • Styled hyprlock (clock, user, password field, feedback)  ║
  ║  • NVIDIA NVENC/NVDEC + G-Sync + PipeWire tuning            ║
  ╚══════════════════════════════════════════════════════════════╝
```

## Family — the kelpie pen (`pens/kelpie`)

This repo is the **visual shell** product. The kelpie pen coordinates the
full shell pack:

| Product | Repo | Role |
|---|---|---|
| **ww** (this repo) | `toxicwind/ww` | the visual quickshell shell (Working Wuff) |
| **whistle** | `toxicwind/whistle` | the engine: env doctrine (`whistle.ts`), deploy (`muster.ts`), doctor (`scent.ts`) |
| **cuprite** | `toxicwind/cuprite` | the browser-keeper: one persistent chromium on the Xvnc `:99` lane, CDP `:25234`, viewed via TigerVNC anchored top-of-DP-2 (bottom = grid, never steals focus) |

Naming doctrine: one dog, one job per name — the kelpie *whistles* the env
truth, *musters* the dotfiles, *scents* config rot, and *herds* the desktop
as the Working Wuff shell.

## Lineage & provenance

- **Upstream**: [end-4/dots-hyprland](https://github.com/end-4/dots-hyprland)
  (16.5K★) — the `ii` / illogical-impulse quickshell rice. Upstream wiki:
  [ii.clsty.link](https://ii.clsty.link). We keep upstream URLs intact.
- **This fork**: previously `toxicwind/pens-end4` / `sovereign-end4`
  (archived) — consolidated 2026-11-02 into `ww`, carrying the LIVE-derived
  shell (1124 files, upstream-new flattened `modules/` layout, 97 paths of
  pens customization) rather than the stale repo trees.
- **The full rename** (`ii → ww`, `Iterative Instinct → Working Wuff`,
  `illogical-impulse → working-wuff`) ran via the **lapidary** engine
  (`pens/geode/products/lapidary`, binary-guarded) — 107 edits / 83 files in
  one committed pass, preserving upstream wiki URLs and the e621 pipeline.

## What's Different from Upstream

> **Path convention:** `hypr/...`, `modules/...`, `scripts/...` below are
> relative to their *installed* locations (`~/.config/hypr/`,
> `~/.config/quickshell/ww/`); in this repo they live under `dots/.config/...`
> (see `install.conf.yaml`).

### System / Hardware Targeting

| Aspect | Upstream | This Fork |
| --- | --- | --- |
| **Distro** | Generic Arch | **CachyOS (znver4)** — compiled for Zen 4 |
| **GPU** | Agnostic | **RTX 3090 24 GB** — CUDA 12.x, NVENC/NVDEC, VRAM-aware |
| **Kernel** | Any | `linux-cachyos` + `nvidia-dkms` (znver4) |
| **Memory** | Default | **zswap (zstd, 25% RAM = 15.5 GiB) + 138 GiB NVMe swap (pri=10)** |
| **Audio** | PipeWire defaults | WirePlumber + `pavucontrol-qt` + `cava` |

### Booru / Wallpaper Sources — e621 Male Furry Focus

| File | What it does |
| --- | --- |
| `scripts/colors/random/random_e621_wall.sh` | **The e621 pipeline** — e621 API: `male anthro rating:s score:>80 -low_res -sketch -comic -text -monochrome -animated order:random`, parses `userAgent` from `~/.config/working-wuff/config.json`, auto-upscales <1080p via `upscayl-bin` (digital-art-4x), calls `switchwall.sh` |
| `scripts/colors/wallpaper-ml/` | ML wallpaper picking (`pick-smart.ts`, `subject-center.py`, `render-oriented.py`) — orientation-aware, subject-centered |
| `modules/common/Config.qml` | `e621`, `e621.net` in `fileKeywords`/`linkKeywords` (NSFW detection) |

### Hyprland Core

Key changes (see the full table in git history): `focuswindow` plugin,
window rules for the DP-2 keeper surface, `hl.env("qsConfig", "ww")` as the
shell handle source of truth.

## Shell stack

- `.bashrc` — modular: env → PATH → ffs/run-fast shim → ble.sh
- `.bashrc.env` — env vars only (no logic); parsed by `whistle.ts` (the
  whistle repo's env SSOT)
- `ble.sh` — bash line editor, loaded last
- starship prompt, fish + foot + kitty + fuzzel + hypr + quickshell **ww**

## Ops layer (`bin/`, `lib/`, `deploy/`)

All quickshell operations go through `bin/`:

- `qs-launch [-c ww] [--systemd]` — canonical launcher (env auto-detect,
  single-instance guard, detached; `--systemd` = foreground for the unit)
- `qs-restart`, `qs-stop` — bounce/stop, systemd-aware
- `qs-doctor [--repair]` — health: binary, config resolution + sha256 vs
  canonical repo, wayland socket, hyprland instance, process, IPC
  reachability, unit state, DP-1/DP-2 layer surfaces
- `qs-install` — idempotent install: config symlink, `quickshell-ww.service`
  user unit, hyprland execs wiring
- `deploy/quickshell-ww.service` — systemd user unit (supervised, no-op-safe
  on headless boots)

## Install

```bash
git clone https://github.com/toxicwind/ww.git
cd ww && ./setup install        # or: bin/qs-install (config+unit only)
```

## Lock screen + keyring

SDDM (sequoia, autologin) gets you to the desktop; **hyprlock** is the only lock
surface you ever see afterwards — and until 2026-12-03 it had **no config at all**,
so every lock fell back to hyprlock's unstyled built-in default.

```bash
bash scripts/deploy-lock-screen.sh           # lock screen + PAM keyring
bash scripts/deploy-lock-screen.sh --lock     # only ~/.config/hyprlock
bash scripts/deploy-lock-screen.sh --keyring  # only /etc/pam.d (needs root)
bash scripts/deploy-lock-screen.sh --check    # report state, change nothing
```

The keyring half **replaces** the old `scripts/apply-keyring-pam.sh`. That version
was broken three ways: it `sed`-patched `/etc/pam.d/system-auth` against brittle
regexes that silently skipped an entry when a line didn't match, it needed an
interactive sudo mid-run, and it rewrote `/etc/pam.d/hyprlock` wholesale as a
"run once" step. This one writes the exact files in this repo, backs them up
content-hashed, and is safe to re-run.

Verify a config before deploying it — hyprlock parses and reports option errors,
which is how the first revision of `configs/hyprlock.conf` was caught using five
options that don't exist in v0.9.6:

```bash
hyprlock --config configs/hyprlock.conf    # clean = only "no wayland compositor"
```

## License

Upstream: **GPL-3.0**. Personal fork changes: **MIT** — do whatever, but keep
the e621 male furry wallpaper pipeline if you like it. 🦊

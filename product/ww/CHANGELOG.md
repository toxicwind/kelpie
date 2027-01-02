# Changelog

Auto-backfilled from git history 2026-11-02 (real commits only).

## 2026-11-01
- chore(pens-sweep): fold forward uncommitted tree state (2026-11-01T22:48:04-07:00) (8efbae60)

## 2026-10-30
- chore(eidos): commit-first final (8876b738)

## 2026-10-22
- rig: add bin/run + bin/check + mise task (dotbot manifest bootstrap + YAML gate) (b6c19a19)

## 2026-10-16
- snapshot: round-2 forward-commit 2026-10-16 (2b96e238)
- snapshot: forward-commit dirty worktree 2026-10-16 (pre weave-land) (6928e68a)

## 2026-10-12
- fix(shell): guard file drag in quickshell and disable broken in-process find builtin (30a8b6cb)
- chore: sync working tree (e2d16dea)

## 2026-10-03
- docs: merge decisions record (6e08e97c)

## 2026-09-29
- config: mirror readme-check block into canonical dots/.bashrc (17c9b831)

## 2026-09-23
- wezterm: tab bar config, keybindings, and symlink setup (bc29eed7)

## 2026-09-22
- emergent merge: consolidate working copy and resolve merge trees (f902901b)
- emergent merge: restore orphaned merge tree and resolve conflicts (167930d4)

## 2026-09-21
- keeper: delegate window focus to native hl.dsp + add keeper toggle button (lane keeper-browser-toggle) (511c671e)
- fix: remove .github/README.md shadowing root README (GitHub readme resolver picked .github/ over root); merge  (322766b0)
- bar: size clock group to content to fix workspace-number/time collision (3f100607)
- Corrective follow-up: complete the system-tuning commit (fedb26a0)
- yote: secret hygiene + suspend disable + doc fixes (2026-09-21) (9e904729)
- yote: first-class kernel/Btrfs fixes (2026-09-21) (054e869a)
- kernel-profiles: add audit.py snapshot/compare + bore baseline (2026-09-21) (ac3b4764)

## 2026-09-19
- quickshell rework: theme + hypr color follow-ups (66eb4c61)
- wallpaper: non-blocking upscale notify in switchwall.sh (detached-pipeline wedge fix) (a7228337)
- kernel-profiles: fix QML -- Process/StdioCollector need Quickshell.Io import (0fddf336)
- kernel-profiles: reactive drift classification (DRIFT_EXPLAINED) (2014e4e2)
- merge origin/main (kernel-profiles lane-1 work, no overlap) (3a38c4ba)
- wallpaper-ml: WPML_PROVIDER override, CPU crop policy, provenance docs (94bede12)
- wallpaper: Bun port of oriented pipeline + e621 native-tag smart pick (4e0485d8)

## 2026-09-18
- kernel-profiles: add missing Quickshell.Io import to bar module (e519e988)
- kernel-profiles: verdict 826daec0 implementation (lane-1) (f257ad27)
- kernel-profiles: maximal-use implementation (debate 826daec0 verdict) (17511316)
- quickshell: fix prune-stale-sockets deleting the live instance IPC dir (2fd511eb)
- limine/kernel-profiles: production-grade renderer + NVIDIA cmdline fixes (88705ea2)
- shell audit 2026-09-18 (lane C): straggler state + dots/install fixes (204890db)

## 2026-09-17
- Merge remote-tracking branch 'origin/main' (24adbf5e)
- maximal-push audit 2026-09-17: commit straggler state (a9e71b8d)
- kernel-profiles: default -> BORE znver4 LLM (explicit path); add bore-madvise THP A/B variant (bc6af398)
- bashrc.env: GITHUB_ACTOR default (morphe GitHub Packages registry auth) (6b42986d)
- bashrc.env: ANDROID_HOME=/opt/android-sdk (default, overridable) (2a061cdc)
- secrets auto-wiring: .bashrc.env loads ~/.secrets (89 vars, nounset-safe); README status (96540112)
- ffs first-class: ff/ffg/ffr/ffo/ffsym/ffrefs/ffmap aliases, ffs in doctor binaries (c17d16cb)
- wezterm: preserve local 39-line shell-integration customization over upstream 577-line copy (11da4f8f)

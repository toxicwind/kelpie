# DIVERGENCE.md — ww vs upstream (the omp-wtf three-way doctrine)

> The fork audit is not two-way. Three vertices, computed live:
> **canary** = what end-4 ships right now · **diverged** = the tree we forked
> from · **ours** = what ww actually ships.

## Audit snapshot (2026-11-02, the founding audit)

```
canary    end-4/dots-hyprland @ 2f2a376fd   "gentoo: quickshell update + small change (#3687)"
diverged  pre-0.55-luaification base (pens lineage — histories re-rooted,
          no merge-base; compare TREES not commits)
ours      toxicwind/ww @ e4fb66bb6          "live-shell cutover — true current shell"

canary tree:      910 files
ours tree:       1124 files
shared paths:     696 (rename-normalized ii→ww)
pens-only:      +428 paths (scripts, custom hypr lua, limine, kernel-profiles,
                  sdata ops, e621 pipeline, ML wallpaper stack)
upstream-only:      0 taken-but-unforked paths pending
content-diverged:  38 files (both sides touched) — the wtf surface
```

## The wtf surface (both sides changed it — 38 files)

These need a **rebase decision** every upstream sync: take theirs, keep ours,
or merge. Grouped by what we did to them:

### A. Pure handle rename (mechanical, auto-resolvable)
Every `ii → ww` / `illogical-impulse → working-wuff` string flip. On sync:
re-apply via lapidary (`pens/geode/products/lapidary`, rules in
`/tmp/ww-rename.lapidary` — persist to `docs/ww-rename.lapidary`).

### B. pens-customized (REAL divergence, merge-by-hand)

| File | Our change vs upstream |
|---|---|
| `modules/common/Config.qml` | e621/e621.net in fileKeywords/linkKeywords (NSFW detection); pens config paths |
| `modules/common/Directories.qml` | pens state/cache dirs (`working-wuff` name) |
| `modules/ii/background/Background.qml` | wallpaper-ml oriented rendering hooks |
| `modules/ii/bar/*` (BarContent, Workspaces, SysTrayItem, UtilButtons, CircleUtilButton) | pens bar modules: kernel-profiles widget, DP-2 keeper surface, android-style quick toggles |
| `modules/ii/notificationPopup/NotificationPopup.qml` | pens notification pipeline (structured, dedupe-ready) |
| `modules/ii/overview/*` (OverviewWidget, SearchBar, SearchWidget) | 114-app mac launcher integration |
| `modules/ii/overlay/recorder/Recorder.qml` | grim+slurp crash-proof screenshot pipeline |
| `modules/ii/sidebarLeft/anime/BooruResponse.qml` | e621 booru integration |
| `modules/ii/wallpaperSelector/*` | e621 + ML wallpaper picker source |
| `modules/settings/QuickConfig.qml` | pens settings surface |
| `modules/common/models/quickToggles/ScreenSnipToggle.qml` | screenSnip via grim |

### C. Upstream-only features we HAVE taken (shared paths, not diverged)
Material scheme engine, waffle family, cheatsheet, dock, lock — carried
byte-identical through the live-shell cutover.

## Upstream sync procedure (forward-only)

1. `git fetch upstream main`
2. Tree-diff upstream vs `docs/UPSTREAM-BASE/` snapshot (the diverged vertex)
3. For wtf-surface files: apply the A-group lapidary rules first, then
   hand-merge B-group per table above
4. Re-snapshot `UPSTREAM-BASE`, commit `sync: upstream <ref>`
5. `bin/qs-doctor --repair` + `systemctl --user restart quickshell-ww.service`
6. Pixel-proof: `grim` the desktop + `DISPLAY=:99 xdotool search` for the
   keeper lane

## The natives-row equivalent (structural gaps)

| Gap | Upstream | Ours | Consequence |
|---|---|---|---|
| Panel families | `ii` + `waffle` | `ww` + `waffle` (identifier renamed) | Upstream QML snippets referencing `qs.modules.ii.*` need the rename pass |
| Config dir | `~/.config/illogical-impulse/` | `~/.config/working-wuff/` | Scripts parsing that path must use Directories.qml |
| Hyprland version | 0.55-luaified | pre-lua pens lua config | Upstream 0.55 changes need a lua-migration pass before sync |

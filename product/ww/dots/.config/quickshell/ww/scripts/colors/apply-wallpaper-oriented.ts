#!/usr/bin/env bun
/**
 * apply-wallpaper-oriented.ts — wallpaper picker apply path (Bun port of
 * apply-wallpaper-oriented.sh; .sh removed 2026-09-19 after live verification).
 *
 * Orientation-aware per-monitor wallpaper + Material color-scheme regeneration,
 * run SEQUENTIALLY so the two config.json writers never race (both use
 * read-modify-write via tmp+mv).
 *
 * Usage: apply-wallpaper-oriented.ts <image> [dark|light]
 */
const SCRIPT_DIR = import.meta.dir;
const IMG = process.argv[2];
const MODE = process.argv[3] ?? "dark";
if (!IMG) {
  console.error("need <image>");
  process.exit(1);
}

// 1. Wallpaper: per-monitor orientation-aware render -> background.wallpaperPathsJson
//    (quickshell Background.qml picks it up live via its FileView watcher).
//    Bun.$ throws on non-zero exit: a failed render never reaches the color step.
await Bun.$`bun ${SCRIPT_DIR}/set-wallpaper-oriented.ts --apply ${IMG}`;

// 2. Colors: legacy switchwall.sh pipeline for the Material/matugen scheme.
//    Writes .background.wallpaperPath (same value, benign) + thumbnailPath and
//    regenerates colors. It never paints directly (no awww/swww/hyprpaper calls),
//    so it cannot fight the per-monitor rendering from step 1.
await Bun.$`${SCRIPT_DIR}/switchwall.sh --mode ${MODE} --image ${IMG}`;

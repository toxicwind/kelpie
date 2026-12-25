#!/usr/bin/env bun
/**
 * set-wallpaper-oriented.ts — orientation-aware per-monitor wallpaper setter.
 * Bun port of set-wallpaper-oriented.sh (.sh removed 2026-09-19 after the
 * Bun path was verified live: byte-identical assignment JSON and renders
 * vs the .sh on portrait + landscape monitors).
 *
 * What it does:
 *   1. Reads `hyprctl monitors -j`, computes PHYSICAL geometry per monitor
 *      (transform 1/3/5/7 = rotated -> width/height swapped).
 *   2. SELECTION: from a pool dir (or single image), picks the best-aspect
 *      image per monitor: score = |log(imgAspect/monAspect)| + 2.0 if the
 *      image is smaller than the monitor in either dimension (upscale penalty).
 *   3. RENDER: shells out to wallpaper-ml/render-oriented.py, which keeps the
 *      OpenCV edge+saturation saliency crop (with ISNet subject-centroid when
 *      available) and the ImageMagick center-crop fallback — the CV math is
 *      NOT rewritten in TS. Lanczos resample to exact physical resolution.
 *   4. Default (no flags): renders to $CACHE_DIR and prints a JSON assignment.
 *      NOTHING on the live session is touched.
 *   5. --apply: additionally writes background.wallpaperPathsJson (a JSON-encoded
 *      string -- never a raw object, which crashes quickshell's JsonAdapter) into
 *      ~/.config/illogical-impulse/config.json (backup taken first).
 *      Quickshell's Background.qml prefers the per-monitor path when present
 *      and falls back to background.wallpaperPath otherwise.
 */
import { join, resolve } from "node:path";
import { existsSync, statSync } from "node:fs";
import { readdir } from "node:fs/promises";

const SCRIPT_DIR = import.meta.dir;
const WPML_DIR = join(SCRIPT_DIR, "wallpaper-ml");
const RENDER_PY = join(WPML_DIR, "render-oriented.py");
const IMG_EXTS = [".png", ".jpg", ".jpeg", ".webp", ".avif", ".bmp"];

let APPLY = false;
let POOL_DIR = "";
let INPUT = "";
const args = process.argv.slice(2);
for (let i = 0; i < args.length; i++) {
  const a = args[i];
  if (a === "--apply") APPLY = true;
  else if (a === "--pool") POOL_DIR = args[++i] ?? "";
  else if (a === "-h" || a === "--help") {
    console.log("Usage: set-wallpaper-oriented.ts [--apply] [--pool DIR] <image|wallpaper-dir>");
    process.exit(0);
  } else INPUT = a;
}
if (!INPUT && !POOL_DIR) {
  console.error("need <image|dir> or --pool DIR");
  process.exit(1);
}
if (POOL_DIR) POOL_DIR = resolve(POOL_DIR);
if (INPUT) INPUT = resolve(INPUT);

const HOME = process.env.HOME ?? "";
const XDG_CACHE_HOME = process.env.XDG_CACHE_HOME || join(HOME, ".cache");
const XDG_CONFIG_HOME = process.env.XDG_CONFIG_HOME || join(HOME, ".config");
const OUT_DIR = join(XDG_CACHE_HOME, "quickshell", "wallpaper-per-monitor");
await Bun.$`mkdir -p ${OUT_DIR}`.quiet();
const SHELL_CONFIG_FILE = join(XDG_CONFIG_HOME, "illogical-impulse", "config.json");

let MAGICK = "magick";
if ((await Bun.$`which magick`.quiet().nothrow()).exitCode !== 0) MAGICK = "convert";

// --- 1. monitor geometries (transform-aware) ---
interface Monitor { name: string; width: number; height: number; transform?: number }
let monJson: Monitor[];
try {
  monJson = (await Bun.$`hyprctl monitors -j`.json()) as Monitor[];
  if (!Array.isArray(monJson)) throw new Error("not an array");
} catch {
  console.error("hyprctl monitors failed");
  process.exit(1);
}

// --- pool list (same set/order as the old find | sort) ---
function isDir(p: string): boolean {
  try { return statSync(p).isDirectory(); } catch { return false; }
}
async function listPool(dir: string): Promise<string[]> {
  const names = await readdir(dir);
  return names
    .filter((n) => {
      const dot = n.lastIndexOf(".");
      if (dot < 0) return false;
      if (!IMG_EXTS.includes(n.slice(dot).toLowerCase())) return false;
      try { return !statSync(join(dir, n)).isDirectory(); } catch { return false; }
    })
    .sort()
    .map((n) => join(dir, n));
}
let pool: string[];
if (POOL_DIR) pool = await listPool(POOL_DIR);
else if (isDir(INPUT)) pool = await listPool(INPUT);
else pool = [INPUT];
if (!pool.length) {
  console.error("empty pool");
  process.exit(1);
}

// --- 2. dims via magick (same skip-unreadable semantics) ---
async function dims(p: string): Promise<[number, number] | null> {
  try {
    const t = (await Bun.$`${MAGICK} identify -format "%w %h" ${p}`.quiet().text())
      .trim().split(/\s+/);
    const w = parseInt(t[0], 10), h = parseInt(t[1], 10);
    if (w > 0 && h > 0) return [w, h];
  } catch { /* skip */ }
  return null;
}
const poolInfo = new Map<string, [number, number]>();
for (const p of pool) {
  const d = await dims(p);
  if (d) poolInfo.set(p, d);
}
if (!poolInfo.size) {
  console.error("no readable images in pool");
  process.exit(1);
}

// --- 2+3. selection per monitor, then ONE batched render call (amortizes
// the cv2 import exactly like the .sh's single python process did) ---
interface Job { name: string; best: string; w: number; h: number; out: string; bestS: number }
const jobs: Job[] = [];
for (const m of monJson) {
  const name = m.name;
  let w = m.width, h = m.height;
  if ([1, 3, 5, 7].includes(m.transform ?? 0)) [w, h] = [h, w]; // rotated: physical
  const ma = w / h;
  let best: string | null = null, bestS = Infinity;
  for (const [p, [iw, ih]] of poolInfo) {
    let s = Math.abs(Math.log(iw / ih / ma));
    if (iw < w || ih < h) s += 2.0; // would need upscaling
    if (s < bestS) { bestS = s; best = p; }
  }
  const safe = name.replace(/[^a-zA-Z0-9_-]/g, "_");
  jobs.push({ name, best: best!, w, h, out: join(OUT_DIR, `${safe}-${w}x${h}.png`), bestS });
}
const renderArgv: string[] = [];
for (const j of jobs) renderArgv.push(j.best, String(j.w), String(j.h), j.out);
const renderRes = (await Bun.$`python3 ${RENDER_PY} ${MAGICK} ${renderArgv}`
  .env({ ...process.env, WPML_DIR }).json()) as Array<{ saliency: boolean; subject_crop: boolean }>;
interface Assignment {
  source: string; output: string; geometry: string;
  aspect_score: number; saliency: boolean; subject_crop: boolean;
}
const result: Record<string, Assignment> = {};
jobs.forEach((j, i) => {
  result[j.name] = {
    source: j.best, output: j.out, geometry: `${j.w}x${j.h}`,
    aspect_score: Number(j.bestS.toFixed(4)),
    saliency: renderRes[i].saliency, subject_crop: renderRes[i].subject_crop,
  };
});
console.log(JSON.stringify(result, null, 1));

// --- 5. apply: write per-monitor paths into quickshell config ---
if (APPLY) {
  if (!existsSync(SHELL_CONFIG_FILE)) {
    console.error(`no ${SHELL_CONFIG_FILE}`);
    process.exit(1);
  }
  const d = new Date();
  const pad = (n: number) => String(n).padStart(2, "0");
  const stamp = `${d.getFullYear()}${pad(d.getMonth() + 1)}${pad(d.getDate())}` +
    `${pad(d.getHours())}${pad(d.getMinutes())}${pad(d.getSeconds())}`;
  await Bun.$`cp ${SHELL_CONFIG_FILE} ${SHELL_CONFIG_FILE}.bak-wporiented-${stamp}`.quiet();
  // Stored as a JSON *string* (wallpaperPathsJson), never a raw object:
  // quickshell 0.2.1's JsonAdapter segfaults deserializing an object into
  // `property var` (see Config.qml).
  const pathsJson = JSON.stringify(
    Object.fromEntries(Object.entries(result).map(([k, v]) => [k, v.output])),
  );
  const cfg = (await Bun.file(SHELL_CONFIG_FILE).json()) as any;
  cfg.background = cfg.background ?? {};
  cfg.background.wallpaperPathsJson = pathsJson;
  delete cfg.background.wallpaperPaths;
  const tmp = SHELL_CONFIG_FILE + ".tmp";
  await Bun.write(tmp, JSON.stringify(cfg, null, 2) + "\n");
  await Bun.$`mv ${tmp} ${SHELL_CONFIG_FILE}`.quiet();
  console.log(`applied wallpaperPathsJson to ${SHELL_CONFIG_FILE} (quickshell picks it up live)`);
}

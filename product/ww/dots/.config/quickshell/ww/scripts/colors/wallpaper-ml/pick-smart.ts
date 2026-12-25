#!/usr/bin/env bun
/**
 * pick-smart.ts — e621-native-tag ranked wallpaper pick from a folder.
 *
 * Replaces the WD-ViT ONNX tagger (dropped 2026-09-19 per Chris: e621's
 * community tags are more maximal than anything local inference outputs).
 *
 * For each image in <wallpaper-dir>:
 *   1. md5 the file, query https://e621.net/posts.json?tags=md5:<hash>
 *      (descriptive User-Agent, ~1 req/s between lookups, 15s timeout).
 *   2. Cache the flattened native tag list in the per-directory sidecar
 *      .wallpaper-ml-cache.json (keyed by filename, validated by mtime+size;
 *      lookup errors are cached and retried after 1h).
 *   3. Files with no e621 md5 match fall back to filename token heuristics —
 *      never a local tagger model.
 *
 * Ranking (lower wins), same shape as the old ML scorer:
 *   aspect_term + upscale_penalty
 *     - FURRY_BOOST * furry * male_p
 *     + WM_PENALTY * watermark_p
 *
 *   furry      = 1 when `anthro`/`feral` or any species tag is present
 *               (e621 has no generic `furry` tag; anthro+species is the signal)
 *   male_p     = 1 for `male` (or male/*) without `female`; 0.5 when both; else 0
 *   watermark_p= 1 for `watermark`; 0.6 for text/logo/signature
 *
 * Prints JSON: {"path","score","furry","male","watermark","tag_source",
 * "post_id","top_tags","candidates","e621_lookups","timing_ms","tagger":"e621"}.
 * Exit 0 with a path; exit 3 with {"error": ...} when nothing is pickable
 * (Wallpapers.qml falls back to randomFromCurrentFolder on either).
 *
 * Env: FURRY_BOOST (3.0), WM_PENALTY (1.5), WPML_TARGET_ASPECT,
 *      WPML_CACHE (.wallpaper-ml-cache.json), WPML_E621_DELAY_MS (1100),
 *      WPML_E621_UA (User-Agent override).
 */

import { createHash } from "node:crypto";
import { join, extname, basename, resolve } from "node:path";
import { readdir, stat } from "node:fs/promises";

const IMG_EXTS = new Set([".jpg", ".jpeg", ".png", ".webp", ".avif", ".bmp"]);
const CACHE_NAME = process.env.WPML_CACHE ?? ".wallpaper-ml-cache.json";
const FURRY_BOOST = parseFloat(process.env.FURRY_BOOST ?? "3.0");
const WM_PENALTY = parseFloat(process.env.WM_PENALTY ?? "1.5");
const TARGET_ASPECT = parseFloat(process.env.WPML_TARGET_ASPECT ?? "") || 0;
const E621_DELAY_MS = parseInt(process.env.WPML_E621_DELAY_MS ?? "1100", 10);
const ERROR_TTL_MS = 3_600_000; // retry failed lookups after 1h
const UA =
  process.env.WPML_E621_UA ??
  "quickshell-ii-wallpaper-picker/1.0 (https://github.com/toxicwind/Pens-scripts-end4)";

// filename-heuristic token sets (whole-token match on the lowercased basename)
const MALE_TOKENS = new Set(["male", "boy", "man", "men", "bara", "yaoi", "boyfriend", "husband"]);
const FEMALE_TOKENS = new Set(["female", "girl", "woman", "women", "yuri", "girlfriend", "wife"]);
const FURRY_TOKENS = new Set(["furry", "furries", "anthro", "feral", "kemono", "protogen", "scalie", "fursuit"]);
const WM_TOKENS = new Set(["watermark", "sample", "preview", "logo", "signature"]);

interface CacheEnt {
  mtime: number;
  size: number;
  md5: string;
  w: number;
  h: number;
  tags: string[];
  species: string[];
  post_id: number | null;
  rating: string | null;
  source: "e621" | "none" | "error";
  checked_at: number;
}

let MAGICK = "magick";
async function detectMagick(): Promise<void> {
  const r = await Bun.$`which magick`.quiet().nothrow();
  if (r.exitCode !== 0) MAGICK = "convert";
}

async function dimsOf(p: string): Promise<[number, number]> {
  try {
    const t = (await Bun.$`${MAGICK} identify -format "%w %h" ${p}`.quiet().text())
      .trim().split(/\s+/);
    const w = parseInt(t[0], 10), h = parseInt(t[1], 10);
    if (w > 0 && h > 0) return [w, h];
  } catch { /* unreadable -> 0,0 */ }
  return [0, 0];
}

async function md5File(p: string): Promise<string> {
  const hash = createHash("md5");
  const reader = Bun.file(p).stream().getReader();
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    hash.update(value);
  }
  return hash.digest("hex");
}

let lastReq = 0;
async function throttle(): Promise<void> {
  const wait = E621_DELAY_MS - (Date.now() - lastReq);
  if (wait > 0) await Bun.sleep(wait);
  lastReq = Date.now();
}

interface Lookup { tags: string[]; species: string[]; postId: number | null; rating: string | null; }

/** e621 md5: lookup. Returns null on network/HTTP failure (caller caches error). */
async function e621Lookup(md5: string): Promise<Lookup | null> {
  await throttle();
  const ctrl = new AbortController();
  const to = setTimeout(() => ctrl.abort(), 15_000);
  try {
    const res = await fetch(`https://e621.net/posts.json?tags=md5:${md5}&limit=1`, {
      headers: { "User-Agent": UA },
      signal: ctrl.signal,
    });
    if (!res.ok) return null;
    const data = (await res.json()) as any;
    const posts = data?.posts ?? [];
    if (!posts.length) return { tags: [], species: [], postId: null, rating: null };
    const p = posts[0];
    const tags: string[] = [];
    let species: string[] = [];
    const t = p.tags ?? {};
    for (const [cat, v] of Object.entries(t)) {
      const arr: string[] = Array.isArray(v) ? v as string[]
        : typeof v === "string" && v ? (v as string).split(" ") : [];
      if (cat === "species") species = arr;
      tags.push(...arr);
    }
    return { tags, species, postId: p.id ?? null, rating: p.rating ?? null };
  } catch {
    return null;
  } finally {
    clearTimeout(to);
  }
}

function signalTags(tags: string[]): string[] {
  const s = new Set(tags);
  const sig = ["male", "anthro", "feral", "watermark", "text", "logo", "signature", "female"];
  const out = sig.filter((t) => s.has(t));
  for (const t of tags) {
    if (out.length >= 8) break;
    if (!out.includes(t)) out.push(t);
  }
  return out.slice(0, 8);
}

function scoreFromTags(
  tags: string[], species: string[], w: number, h: number,
): { score: number; furry: number; male: number; wm: number } {
  const s = new Set(tags);
  const hasMale = s.has("male") || tags.some((t) => t.startsWith("male/"));
  const hasFemale = s.has("female") || tags.some((t) => t.startsWith("female/"));
  const male = hasMale && !hasFemale ? 1 : hasMale && hasFemale ? 0.5 : 0;
  const furry = s.has("anthro") || s.has("feral") || species.length > 0 ? 1 : 0;
  const wm = s.has("watermark") ? 1
    : s.has("text") || s.has("logo") || s.has("signature") ? 0.6 : 0;
  let score = 0;
  if (TARGET_ASPECT && w > 0 && h > 0)
    score += Math.abs(Math.log(w / h / TARGET_ASPECT));
  if (w > 0 && h > 0 && w * h < 1_000_000) score += 2.0; // would need upscaling
  score += -FURRY_BOOST * furry * male + WM_PENALTY * wm;
  return { score, furry, male, wm };
}

function heuristicScores(file: string): { furry: number; male: number; wm: number } {
  const toks = new Set(
    basename(file).toLowerCase().replace(/\.[a-z0-9]+$/, "").split(/[^a-z0-9]+/).filter(Boolean),
  );
  const has = (set: Set<string>) => [...set].some((t) => toks.has(t));
  const hasM = has(MALE_TOKENS), hasF = has(FEMALE_TOKENS);
  return {
    furry: has(FURRY_TOKENS) ? 1 : 0,
    male: hasM && !hasF ? 1 : hasM && hasF ? 0.5 : 0,
    wm: has(WM_TOKENS) ? 0.8 : 0,
  };
}

function scoreFromHeuristic(
  file: string, w: number, h: number,
): { score: number; furry: number; male: number; wm: number } {
  const { furry, male, wm } = heuristicScores(file);
  let score = 0;
  if (TARGET_ASPECT && w > 0 && h > 0)
    score += Math.abs(Math.log(w / h / TARGET_ASPECT));
  if (w > 0 && h > 0 && w * h < 1_000_000) score += 2.0;
  score += -FURRY_BOOST * furry * male + WM_PENALTY * wm;
  return { score, furry, male, wm };
}

async function loadCache(poolDir: string): Promise<Record<string, CacheEnt>> {
  try {
    return await Bun.file(join(poolDir, CACHE_NAME)).json() as Record<string, CacheEnt>;
  } catch {
    return {};
  }
}

async function saveCache(poolDir: string, cache: Record<string, CacheEnt>): Promise<void> {
  const p = join(poolDir, CACHE_NAME);
  const tmp = p + ".tmp";
  await Bun.write(tmp, JSON.stringify(cache));
  await Bun.$`mv ${tmp} ${p}`.quiet();
}

async function main(): Promise<number> {
  const t0 = Date.now();
  const poolDir = process.argv[2];
  if (!poolDir) {
    console.log(JSON.stringify({ error: "usage: pick-smart.ts <wallpaper-dir>" }));
    return 2;
  }
  await detectMagick();

  let files: string[];
  try {
    files = (await readdir(poolDir))
      .filter((f) => IMG_EXTS.has(extname(f).toLowerCase()))
      .sort();
  } catch (e) {
    console.log(JSON.stringify({ error: `cannot list ${poolDir}: ${e}` }));
    return 3;
  }

  const absDir = resolve(poolDir);
  const cache = await loadCache(absDir);
  let dirty = false;
  let lookups = 0;

  const ranked: Array<{
    score: number; file: string; furry: number; male: number; wm: number;
    tagSource: string; postId: number | null; topTags: string[];
  }> = [];

  for (const f of files) {
    const full = join(absDir, f);
    let st: { mtimeMs: number; size: number };
    try {
      const s = await stat(full);
      if (!s.isFile()) continue;
      st = { mtimeMs: s.mtimeMs, size: s.size };
    } catch { continue; }

    let ent = cache[f];
    const fresh =
      ent && ent.mtime === st.mtimeMs && ent.size === st.size && Array.isArray(ent.tags);
    if (fresh && ent.source === "error" && Date.now() - ent.checked_at < ERROR_TTL_MS) {
      // recent lookup error: filename heuristic, no re-query
    } else if (!fresh) {
      const md5 = await md5File(full);
      if (!(ent && ent.md5 === md5 && Array.isArray(ent.tags))) {
        const [w, h] = await dimsOf(full);
        if (w === 0) { console.error(`pick-smart: skip unreadable ${f}`); continue; }
        const lk = await e621Lookup(md5);
        lookups++;
        if (lk) {
          ent = {
            mtime: st.mtimeMs, size: st.size, md5, w, h,
            tags: lk.tags, species: lk.species, post_id: lk.postId, rating: lk.rating,
            source: lk.postId ? "e621" : "none", checked_at: Date.now(),
          };
        } else {
          ent = {
            mtime: st.mtimeMs, size: st.size, md5, w, h,
            tags: [], species: [], post_id: null, rating: null,
            source: "error", checked_at: Date.now(),
          };
        }
        cache[f] = ent;
        dirty = true;
      } else {
        // same content, only mtime touched: refresh stat fields
        ent.mtime = st.mtimeMs; ent.size = st.size;
        cache[f] = ent; dirty = true;
      }
    }

    const [w, h] = [ent.w ?? 0, ent.h ?? 0];
    if (ent.source === "e621" && ent.tags.length > 0) {
      const r = scoreFromTags(ent.tags, ent.species ?? [], w, h);
      ranked.push({
        score: r.score, file: f, furry: r.furry, male: r.male, wm: r.wm,
        tagSource: "e621", postId: ent.post_id, topTags: signalTags(ent.tags),
      });
    } else {
      const r = scoreFromHeuristic(f, w, h);
      ranked.push({
        score: r.score, file: f, furry: r.furry, male: r.male, wm: r.wm,
        tagSource: "filename", postId: null, topTags: [],
      });
    }
  }

  if (dirty) await saveCache(absDir, cache);

  const timing_ms = Date.now() - t0;
  if (!ranked.length) {
    console.log(JSON.stringify({ error: "no pickable images", timing_ms }));
    return 3;
  }
  ranked.sort((a, b) => a.score - b.score);
  const win = ranked[0];
  console.log(JSON.stringify({
    path: join(absDir, win.file),
    score: Math.round(win.score * 1e4) / 1e4,
    furry: win.furry,
    male: win.male,
    watermark: win.wm,
    tag_source: win.tagSource,
    post_id: win.postId,
    top_tags: win.topTags,
    candidates: ranked.length,
    e621_lookups: lookups,
    timing_ms,
    tagger: "e621",
  }));
  return 0;
}

process.exit(await main());

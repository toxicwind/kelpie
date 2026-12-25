# wallpaper-ml — Bun-oriented wallpaper pipeline docs

Wallpaper flow for quickshell `ii` (2026-09-19). All entrypoints are Bun
TypeScript; the only Python left is the verbatim CV render helper and the
ISNet subject-centroid helper.

## File map

| File | Role |
|---|---|
| `scripts/colors/set-wallpaper-oriented.ts` | Orientation-aware per-monitor setter. Reads `hyprctl monitors -j` (swaps w/h for transforms 1/3/5/7), picks the best image per monitor with the legacy score (`abs(log(imgAspect/monAspect))` + `2.0` upscale penalty), batches all monitor renders into **one** `render-oriented.py` invocation (amortizes the cv2 import), writes exact-resolution PNGs, optionally `--apply`s (writes `background.wallpaperPathsJson` as a JSON string, backs up `config.json` first). |
| `scripts/colors/apply-wallpaper-oriented.ts` | Picker apply path: 1) `set-wallpaper-oriented.ts --apply <img>`, 2) `switchwall.sh --mode <dark\|light> --image <img>` (sequential, never parallel — avoids config.json write races). |
| `scripts/colors/wallpaper-ml/render-oriented.py` | CV math extracted verbatim from the old `.sh` embedded script. Per job: ISNet subject centroid first (when `WPML_SUBJECT_CROP=1`), else OpenCV edge+saturation saliency crop, else ImageMagick Lanczos center crop. Outputs exact `w×h`. |
| `scripts/colors/wallpaper-ml/subject-center.py` | ISNet (anime-seg) subject centroid → JSON `{cx, cy, bbox, coverage, ms, provider}`. Prints `{}` when no confident subject (caller falls back). |
| `scripts/colors/wallpaper-ml/pick-smart.ts` | Smart pick: md5 → e621 native community tags (cached per-directory), furry-male focused ranking, filename-heuristic fallback. Never a local tagger model (dropped per Chris 2026-09-19 — e621 tags are more maximal). |
| `services/Wallpapers.qml` | `apply()` → `["bun", apply-wallpaper-oriented.ts, path, mode]`; smart-pick button → `["bun", pick-smart.ts, dir]` → `root.select()` → `root.apply()`. |

Deleted 2026-09-19 (verified live first): `set-wallpaper-oriented.sh`,
`apply-wallpaper-oriented.sh`, `wallpaper-ml/tag-pool.py` (WD-ViT v3),
`wallpaper-ml/pick-smart.py`.

## ISNet / anime-seg provenance

- **Model:** ISNet (`isnet_is`) trained for anime-character segmentation.
- **Source:** <https://huggingface.co/skytnt/anime-seg> (`isnetis.onnx`);
  training code <https://github.com/SkyTNT/anime-segmentation>.
- **License:** Apache-2.0 (repo carries a LICENSE file; ecosyste.ms and
  downstream third-party notices both identify the model as Apache-2.0).
- **SHA-256:** `f15622d853e8260172812b657053460e20806f04b9e05147d49af7bed31a6e99`
  (176,069,933 bytes) — matches the hash published by independent downstream
  redistributors, confirming the cached file is the genuine upstream artifact.
- **Cache location:** `~/.cache/quickshell/wallpaper-ml/isnetis.onnx`
  (override with `WPML_SEG_MODEL`).
- **Dependencies:** `onnxruntime`, `numpy`, `Pillow` (system python3).
- **Env knobs:** `WPML_SEG_MODEL`, `WPML_SEG_MIN_COVERAGE` (default `0.02`,
  ignore tiny/spurious detections; coverage > `0.98` also rejected),
  `WPML_PROVIDER` (`auto`|`cpu`|`cuda`, default `auto`),
  `WPML_SUBJECT_CROP` (`1` default; `0` forces the saliency path),
  `WPML_DIR` (locates `subject-center.py`, set by the caller).
- **Re-download:** `python3 -c "import urllib.request;
  urllib.request.urlretrieve('https://huggingface.co/skytnt/anime-seg/resolve/main/isnetis.onnx',
  '~/.cache/quickshell/wallpaper-ml/isnetis.onnx')"` then verify the SHA-256
  above before use.

## Crop policy (measured 2026-09-19, pens, RTX 3090)

`subject-center.py` on a 1489×2048 portrait (1024×1024 inference):

| Provider (`WPML_PROVIDER`) | Time/call |
|---|---|
| `cpu` (forced) | 818–837 ms |
| `cuda` (auto) | ~797 ms |

**Policy:** ISNet subject crop stays **primary** on CPU too — ~0.8 s/call is
well under the ~3 s per-call budget, so there is no CPU-only demotion to
saliency. The 1024×1024 ISNet pass is small enough that CUDA barely beats
CPU (overhead dominates). `auto` (CUDA when present, else CPU) remains the
default; `WPML_PROVIDER=cpu` exists for deterministic, GPU-independent
timing/tests.

**Fallback chain** (each step verified live 2026-09-19):
1. ISNet subject centroid (`subject_crop: true`) — primary.
2. `WPML_SUBJECT_CROP=0`, missing model file, or no confident subject →
   OpenCV edge+saturation saliency crop (`saliency: true`).
3. No OpenCV → ImageMagick Lanczos center crop (`saliency: false`).

All paths emit exact monitor-resolution output.

## e621 smart pick

- **Lookup:** file MD5 → `https://e621.net/posts.json?tags=md5:<hash>`.
- **User-Agent:** `quickshell-ii-wallpaper-picker/1.0 (https://github.com/toxicwind/Pens-scripts-end4)`
  (e621 requires a descriptive UA).
- **Rate:** ≥1100 ms between requests; 15 s abort per request.
- **Cache:** `<pool-dir>/.wallpaper-ml-cache.json` — per file: `mtime`,
  `size`, `md5`, dims, native `tags` (+ `tag_string`), `species`,
  `post_id`, `rating`, `source` (`e621`|`filename`|`error`), `cached_at`.
  Stale entries (mtime/size/md5 mismatch) are re-looked-up; `error` entries
  retry after 1 h. Old WD-tagger cache entries (object `tags`) are treated as
  stale and migrated automatically.
- **Ranking:** `-3.0 × furry × male + 1.5 × watermark + 0.25 × aspect-match
  + 2.0 × (below target resolution)`. Furry = `anthro`|`feral`|any species
  tag; male = 1 (male only) / 0.5 (male+female) / 0; watermark = 1 (watermark)
  / 0.6 (text/logo/signature). No md5 match → filename-token heuristics only.
- **QML contract:** prints `{"path": …}` (exit 0) or `{"error": …}` (exit 3);
  on error the QML falls back to a random pick from the folder.

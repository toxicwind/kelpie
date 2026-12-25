#!/usr/bin/env python3
"""render-oriented.py — batched saliency/subject-crop render helper.

Extracted VERBATIM from the former set-wallpaper-oriented.sh's embedded
RENDER_PY (.sh removed 2026-09-19); the CV math is intentionally not
rewritten in TypeScript.
Called ONCE by set-wallpaper-oriented.ts with every monitor's job so the
cv2 import is amortized (the .sh did the same inside one python process):

    render-oriented.py <magick-bin> <image> <w> <h> <out-png> [<image> <w> <h> <out-png> ...]

Env: WPML_DIR (locates subject-center.py), WPML_SUBJECT_CROP=1 (default on).

Renders each <image> to exactly <w>x<h> at <out-png>:
  - cv2 path: ISNet subject centroid crop when a subject is found
    (WPML_SUBJECT_CROP=1), else OpenCV edge+saturation saliency crop,
    Lanczos4 resample.
  - fallback: ImageMagick Lanczos resize + center extent.

Prints one JSON line: [{"saliency": bool, "subject_crop": bool}, ...]
in job order.
"""
import json
import os
import subprocess
import sys

try:
    import cv2
    import numpy as np
    HAS_CV2 = True
except ImportError:
    HAS_CV2 = False


def saliency_focus(img_path, target_aspect):
    """Horizontal focus fraction of the most salient window (fast, ~400px)."""
    img = cv2.imread(img_path)
    if img is None: return 0.5
    h, w, _ = img.shape
    s = 400.0 / w
    small = cv2.resize(img, (400, max(1, int(h * s))))
    sh, sw, _ = small.shape
    gray = cv2.cvtColor(small, cv2.COLOR_BGR2GRAY)
    edges = cv2.Canny(gray, 50, 150)
    hsv = cv2.cvtColor(small, cv2.COLOR_BGR2HSV)
    sat = hsv[:, :, 1].astype(np.float32)
    sal = edges.astype(np.float32) + sat
    proj = np.sum(sal, axis=0)
    ws = max(1, int(sw * 0.05))
    proj = np.convolve(proj, np.ones(ws) / ws, mode="same")
    tw = int(sh * target_aspect)
    if tw >= sw: return 0.5
    sums = np.convolve(proj, np.ones(tw), mode="valid")
    bx = int(np.argmax(sums))
    return (bx + tw / 2.0) / sw


def subject_center(img_path):
    """ISNet (anime-seg) subject centroid as (cx, cy) fractions, or None.
    Gated by WPML_SUBJECT_CROP=1 (default on)."""
    try:
        if os.environ.get("WPML_SUBJECT_CROP", "1") == "1":
            sp = os.path.join(os.environ.get("WPML_DIR", ""), "subject-center.py")
            if os.path.isfile(sp):
                o = subprocess.run([sys.executable, sp, img_path],
                                   capture_output=True, text=True, timeout=90)
                d = json.loads(o.stdout or "{}")
                if d.get("cx") is not None:
                    return (float(d["cx"]), float(d["cy"]))
    except Exception:
        pass
    return None


def render_one(img_path, w, h, out, magick):
    ta = w / h
    if HAS_CV2:
        full = cv2.imread(img_path)
        fh, fw, _ = full.shape
        if fw / fh > ta:
            cw, ch = int(fh * ta), fh
        else:
            cw, ch = fw, int(fw / ta)
        sc = subject_center(img_path)
        if sc:
            cx = min(max(0, int(sc[0] * fw - cw / 2)), fw - cw)
            cy = min(max(0, int(sc[1] * fh - ch / 2)), fh - ch)
            subj = True
        else:
            fx = saliency_focus(img_path, ta)
            cx = min(max(0, int(fx * (fw - cw))), fw - cw)
            cy = (fh - ch) // 2
            subj = False
        crop = full[cy:cy + ch, cx:cx + cw]
        cv2.imwrite(out, cv2.resize(crop, (w, h), interpolation=cv2.INTER_LANCZOS4))
        return {"saliency": True, "subject_crop": subj}
    subprocess.run([magick, img_path, "-filter", "Lanczos", "-resize", f"{w}x{h}^",
                    "-gravity", "center", "-extent", f"{w}x{h}", out], check=True)
    return {"saliency": False, "subject_crop": False}


def main():
    magick = sys.argv[1]
    rest = sys.argv[2:]
    if len(rest) % 4 != 0 or not rest:
        print(json.dumps({"error": "need <magick> (<image> <w> <h> <out>)..."}))
        sys.exit(2)
    out = []
    for i in range(0, len(rest), 4):
        out.append(render_one(rest[i], int(rest[i + 1]), int(rest[i + 2]), rest[i + 3], magick))
    print(json.dumps(out))


if __name__ == "__main__":
    main()

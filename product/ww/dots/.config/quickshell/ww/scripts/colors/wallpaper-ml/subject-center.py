#!/usr/bin/env python3
"""subject-center.py — ISNet (anime-seg) subject centroid for smart cropping.

Usage: subject-center.py <image>
Prints JSON: {"cx": 0.62, "cy": 0.45, "bbox": [x0,y0,x1,y1], "coverage": 0.31,
               "ms": 123, "provider": "CUDAExecutionProvider"}
fractions are relative to the ORIGINAL image size. Prints {} when no
confident subject is found (caller falls back to saliency/center crop).

Env: WPML_SEG_MODEL (default ~/.cache/quickshell/wallpaper-ml/isnetis.onnx)
     WPML_SEG_MIN_COVERAGE (default 0.02) — ignore tiny detections
     WPML_PROVIDER (default "auto"): "cpu" forces CPUExecutionProvider,
       "cuda" forces CUDAExecutionProvider when available, "auto" picks CUDA
       if present else CPU. Set WPML_PROVIDER=cpu for deterministic,
       GPU-independent timing.
"""
import json
import os
import sys
import time


def main():
    t0 = time.time()
    if len(sys.argv) < 2:
        print(json.dumps({"error": "need <image>"}))
        return 2
    path = sys.argv[1]
    model = os.environ.get(
        "WPML_SEG_MODEL",
        os.path.join(os.path.expanduser("~"), ".cache", "quickshell",
                     "wallpaper-ml", "isnetis.onnx"))
    if not os.path.isfile(model):
        print(json.dumps({}))
        return 0
    import numpy as np
    from PIL import Image
    import onnxruntime as ort

    img = Image.open(path).convert("RGB")
    W, H = img.size
    small = img.resize((1024, 1024), Image.BICUBIC)
    # Export expects plain 0-1 RGB, no ImageNet normalization (verified live).
    arr = np.asarray(small, dtype=np.float32) / 255.0
    inp = arr.transpose(2, 0, 1)[None, ...]

    opts = ort.SessionOptions()
    opts.log_severity_level = 3
    avail = ort.get_available_providers()
    want = os.environ.get("WPML_PROVIDER", "auto").lower()
    if want == "cpu":
        provs = ["CPUExecutionProvider"]
    elif want == "cuda":
        provs = ["CUDAExecutionProvider"] if "CUDAExecutionProvider" in avail else ["CPUExecutionProvider"]
    else:  # auto: CUDA when present, else CPU
        provs = [p for p in ("CUDAExecutionProvider", "CPUExecutionProvider")
                 if p in avail] or ["CPUExecutionProvider"]
    sess = ort.InferenceSession(model, sess_options=opts, providers=provs)
    mask = sess.run([sess.get_outputs()[0].name],
                    {sess.get_inputs()[0].name: inp})[0][0, 0]
    # Export emits a probability map in [0,1] directly (verified live:
    # raw max ~0.97 on a portrait). Threshold it as-is.
    prob = np.clip(mask, 0, 1)
    fg = prob > 0.5
    coverage = float(fg.mean())
    min_cov = float(os.environ.get("WPML_SEG_MIN_COVERAGE", "0.02"))
    if coverage < min_cov or coverage > 0.98:
        print(json.dumps({}))
        return 0
    ys, xs = np.nonzero(fg)
    # centroid of foreground, in original-image fractions
    cx = float(xs.mean() / 1024)
    cy = float(ys.mean() / 1024)
    out = {
        "cx": round(cx, 4), "cy": round(cy, 4),
        "bbox": [round(float(xs.min()) / 1024, 4),
                 round(float(ys.min()) / 1024, 4),
                 round(float(xs.max()) / 1024, 4),
                 round(float(ys.max()) / 1024, 4)],
        "coverage": round(coverage, 4),
        "ms": int((time.time() - t0) * 1000),
        "provider": provs[0],
    }
    print(json.dumps(out))
    return 0


if __name__ == "__main__":
    sys.exit(main())

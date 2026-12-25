#!/usr/bin/env bash
# shot-lane.sh — per-output screenshots (the audit-grade route).
#
# Why: `grim` without -o composites ALL outputs; with a portrait (transform:1)
# monitor the composite is garbage (rotated half renders white/black).
# ALWAYS audit per-output. Full-wayland proof = one shot per monitor.
#
# Usage:
#   shot-lane.sh              # DP-1 + DP-2 → /tmp/shot-dp1.png, /tmp/shot-dp2.png
#   shot-lane.sh DP-2         # one output
#   shot-lane.sh all /tmp/x   # composite too (for wall proofs only)
set -u
OUTDIR="${2:-/tmp}"
monitors=$(hyprctl monitors | grep -oE "^Monitor [A-Za-z0-9-]+" | awk '{print $2}')
if [ "${1:-all}" = "all" ]; then
  for m in $monitors; do
    grim -o "$m" -t png "$OUTDIR/shot-${m}.png" && echo "saved: $OUTDIR/shot-${m}.png"
  done
else
  grim -o "$1" -t png "$OUTDIR/shot-$1.png" && echo "saved: $OUTDIR/shot-$1.png"
fi
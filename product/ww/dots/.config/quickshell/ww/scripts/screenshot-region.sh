#!/usr/bin/env bash
# =============================================================================
# Pens-scripts Robust Screen Snip & Capture Engine (screenshot-region.sh)
# Crash-proof, non-blocking grim + slurp pipeline for Hyprland & Quickshell
# =============================================================================
set -euo pipefail

XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export XDG_RUNTIME_DIR WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-1}"

TMP="/tmp/quickshell/media/screenshot"
mkdir -p "$TMP"

PICTURES_DIR="$(xdg-user-dir PICTURES 2>/dev/null || echo "$HOME/Pictures")/Screenshots"
mkdir -p "$PICTURES_DIR"

ACTION="${1:-auto}"
TIMESTAMP="$(date '+%Y-%m-%d_%H.%M.%S')"
OUT_FILE="$PICTURES_DIR/Screenshot_${TIMESTAMP}.png"

notify() {
    notify-send -a screenshot -t 3000 "$@" 2>/dev/null || true
}

# 1. Check if slurp is already running (prevent duplicate processes)
if pidof slurp >/dev/null 2>&1; then
    exit 0
fi

# 2. Select region via slurp
REGION="$(slurp -d -b '#00000040' -c '#5895e6c0' -s '#5895e620' -w 2 2>/dev/null || true)"

# Exit cleanly if user cancelled selection (pressed Escape or clicked outside)
if [ -z "$REGION" ]; then
    exit 0
fi

# 3. Capture region via grim
if ! grim -g "$REGION" "$OUT_FILE" 2>/dev/null; then
    notify -u critical "Screenshot Failed" "Could not capture selected geometry"
    exit 1
fi

# 4. Copy to clipboard
wl-copy < "$OUT_FILE" 2>/dev/null || true

# 5. Handle action
case "$ACTION" in
    copy|auto)
        notify -i "$OUT_FILE" "Region Snip Copied" "Saved to $(basename "$OUT_FILE") and copied to clipboard"
        ;;
    edit)
        if command -v swappy >/dev/null 2>&1; then
            swappy -f "$OUT_FILE" &
        else
            notify -i "$OUT_FILE" "Region Snip Saved" "Saved to $(basename "$OUT_FILE")"
        fi
        ;;
    ocr)
        if command -v tesseract >/dev/null 2>&1; then
            OCR_TEXT="$(tesseract "$OUT_FILE" stdout 2>/dev/null || true)"
            if [ -n "$OCR_TEXT" ]; then
                echo -n "$OCR_TEXT" | wl-copy
                notify "OCR Extracted" "Text copied to clipboard"
            fi
        fi
        ;;
    *)
        notify -i "$OUT_FILE" "Screenshot Saved" "$(basename "$OUT_FILE")"
        ;;
esac

exit 0

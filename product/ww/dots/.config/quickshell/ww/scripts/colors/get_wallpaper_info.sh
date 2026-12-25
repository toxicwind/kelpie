#!/usr/bin/env bash
path="$1"
aspect="$2"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Get dimensions using identify and awk
dimensions=$(identify -format "%w %h" "$path" 2>/dev/null)
width=$(echo "$dimensions" | awk '{print $1}')
height=$(echo "$dimensions" | awk '{print $2}')

# Run find_focus.py using the correct python path or system python
focus=$(python3 "$SCRIPT_DIR/find_focus.py" "$path" "$aspect" 2>/dev/null)
if [ -z "$focus" ]; then
    focus="0.5"
fi

echo "$width $height $focus"

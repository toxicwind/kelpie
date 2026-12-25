#!/usr/bin/env bash

QUICKSHELL_CONFIG_NAME="ii"
XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
CONFIG_DIR="$XDG_CONFIG_HOME/quickshell/$QUICKSHELL_CONFIG_NAME"
CACHE_DIR="$XDG_CACHE_HOME/quickshell"
STATE_DIR="$XDG_STATE_HOME/quickshell"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

term_alpha=100 #Set this to < 100 make all your terminals transparent
# sleep 0 # idk i wanted some delay or colors dont get applied properly
if [ ! -d "$STATE_DIR"/user/generated ]; then
  mkdir -p "$STATE_DIR"/user/generated
fi
cd "$CONFIG_DIR" || exit

colornames=''
colorstrings=''
colorlist=()
colorvalues=()

colornames=$(cat $STATE_DIR/user/generated/material_colors.scss | cut -d: -f1)
colorstrings=$(cat $STATE_DIR/user/generated/material_colors.scss | cut -d: -f2 | cut -d ' ' -f2 | cut -d ";" -f1)
IFS=$'\n'
colorlist=($colornames)     # Array of color names
colorvalues=($colorstrings) # Array of color values

# ── fail closed: never emit placeholder garbage ─────────────────────────
# If the color table is empty (e.g. material_colors.scss is 0 bytes because
# color generation failed), the substitution loop below would no-op and the
# generated files would keep literal #$termN placeholders — invalid OSC that
# used to get sprayed into every live pty. Refuse instead.
if [ "${#colorlist[@]}" -eq 0 ]; then
  echo "applycolor: refusing to run: empty color table ($STATE_DIR/user/generated/material_colors.scss)" >&2
  [ "${1:-}" = "--check" ] && echo "CHECK: FAIL"
  exit 1
fi

# ── pty spray is opt-in (default OFF) ───────────────────────────────────
# The generated files are always written; nothing is written to live ptys
# unless II_COLOR_PTY_SPRAY=1. Even then, only ptys whose processes advertise
# a TERM_PROGRAM in II_COLOR_PTY_ALLOW receive the palette.
: "${II_COLOR_PTY_SPRAY:=0}"
: "${II_COLOR_PTY_ALLOW:=WezTerm kitty}"

# Substitute #$name placeholders in $1 using colorlist/colorvalues.
# Echoes "<substitutions> <remaining_placeholders>".
_substitute_colors() {
  local file="$1" subs=0 remaining=0 i n
  for i in "${!colorlist[@]}"; do
    n=$(grep -o -F "#${colorlist[$i]} #" "$file" 2>/dev/null | wc -l)
    subs=$((subs + n))
    sed -i "s/${colorlist[$i]} #/${colorvalues[$i]#\#}/g" "$file"
  done
  remaining=$(grep -o -E '#\$[A-Za-z0-9_]+' "$file" 2>/dev/null | wc -l)
  printf '%s %s\n' "$subs" "$remaining"
}

# Write the palette file to opted-in ptys only. Default: spray nothing.
_emit_to_ptys() {
  local src="$1"
  if [ "${II_COLOR_PTY_SPRAY:-0}" != "1" ]; then
    echo "applycolor: pty spray disabled (II_COLOR_PTY_SPRAY != 1); wrote $src only"
    return 0
  fi
  echo "applycolor: pty spray enabled (II_COLOR_PTY_SPRAY=1, allow=$II_COLOR_PTY_ALLOW)"
  local file tty pid term_prog allowed
  for file in /dev/pts/*; do
    [[ $file =~ ^/dev/pts/[0-9]+$ ]] || continue
    tty="${file#/dev/}"
    allowed=0
    for pid in $(ps -o pid= -t "$tty" 2>/dev/null); do
      [ -r "/proc/$pid/environ" ] || continue
      term_prog=$(tr '\0' '\n' <"/proc/$pid/environ" 2>/dev/null | grep -a '^TERM_PROGRAM=' | cut -d= -f2-)
      [ -n "$term_prog" ] || continue
      case " $II_COLOR_PTY_ALLOW " in
        *" $term_prog "*) allowed=1; break ;;
      esac
    done
    if [ "$allowed" -eq 1 ]; then
      { cat "$src" >"$file"; } & disown || true
    else
      echo "applycolor: skipping $file (no allowlisted TERM_PROGRAM)" >&2
    fi
  done
}

# --check: dry-run validation. Substitutes into temp copies and reports
# PASS/FAIL without writing generated files or touching ptys.
if [ "${1:-}" = "--check" ]; then
  _check_one() { # $1 = template path, $2 = label
    local tmp subs remaining
    tmp=$(mktemp) || return 1
    cp "$1" "$tmp"
    IFS=' ' read -r subs remaining < <(_substitute_colors "$tmp")
    if [ "$2" = "sequences.txt" ]; then
      sed -i "s/\$alpha/$term_alpha/g" "$tmp"
      remaining=$(grep -o -E '#\$[A-Za-z0-9_]+|\$alpha' "$tmp" 2>/dev/null | wc -l)
    fi
    rm -f "$tmp"
    printf '%s: substitutions=%s remaining_placeholders=%s\n' "$2" "$subs" "$remaining"
    [ "$subs" -gt 0 ] && [ "$remaining" -eq 0 ]
  }
  _ok=1
  _check_one "$SCRIPT_DIR/terminal/sequences.txt" "sequences.txt" || _ok=0
  _check_one "$SCRIPT_DIR/terminal/kitty-theme.conf" "kitty-theme.conf" || _ok=0
  if [ "$_ok" -eq 1 ]; then echo "CHECK: PASS"; else echo "CHECK: FAIL"; fi
  exit $((1 - _ok))
fi

apply_kitty() {
  # Check if terminal escape sequence template exists
  if [ ! -f "$SCRIPT_DIR/terminal/kitty-theme.conf" ]; then
    echo "Template file not found for Kitty theme. Skipping that."
    return
  fi
  # Copy template
  mkdir -p "$STATE_DIR"/user/generated/terminal
  local out="$STATE_DIR"/user/generated/terminal/kitty-theme.conf
  cp "$SCRIPT_DIR/terminal/kitty-theme.conf" "$out"
  # Apply colors (fail closed: never install a half-substituted theme)
  local subs remaining
  IFS=' ' read -r subs remaining < <(_substitute_colors "$out")
  if [ "$subs" -eq 0 ] || [ "$remaining" -ne 0 ]; then
    echo "applycolor: kitty theme substitution failed (subs=$subs remaining=$remaining); not reloading" >&2
    return 1
  fi

  # Reload (only if kitty actually runs)
  local kitty_pids
  kitty_pids=$(pidof kitty 2>/dev/null) || return 0
  kill -SIGUSR1 $kitty_pids
}

apply_anyterm() {
  # Check if terminal escape sequence template exists
  if [ ! -f "$SCRIPT_DIR/terminal/sequences.txt" ]; then
    echo "Template file not found for Terminal. Skipping that."
    return
  fi
  # Copy template
  mkdir -p "$STATE_DIR"/user/generated/terminal
  local out="$STATE_DIR"/user/generated/terminal/sequences.txt
  cp "$SCRIPT_DIR/terminal/sequences.txt" "$out"
  # Apply colors (fail closed: never emit placeholder garbage to ptys)
  local subs remaining
  IFS=' ' read -r subs remaining < <(_substitute_colors "$out")
  sed -i "s/\$alpha/$term_alpha/g" "$out"
  if [ "$subs" -eq 0 ] || [ "$remaining" -ne 0 ]; then
    echo "applycolor: sequences.txt substitution failed (subs=$subs remaining=$remaining); NOT writing to ptys" >&2
    return 1
  fi

  # Palette emission is opt-in (II_COLOR_PTY_SPRAY=1 + TERM_PROGRAM allowlist)
  _emit_to_ptys "$out"
}

apply_term() {
  apply_anyterm &
  apply_kitty &
}

# Check if terminal theming is enabled in config
CONFIG_FILE="$XDG_CONFIG_HOME/illogical-impulse/config.json"
if [ -f "$CONFIG_FILE" ]; then
  enable_terminal=$(jq -r '.appearance.wallpaperTheming.enableTerminal' "$CONFIG_FILE")
  if [ "$enable_terminal" = "true" ]; then
    apply_term &
  fi
else
  echo "Config file not found at $CONFIG_FILE. Applying terminal theming by default."
  apply_term &
fi

# apply_qt & # Qt theming is already handled by kde-material-colors

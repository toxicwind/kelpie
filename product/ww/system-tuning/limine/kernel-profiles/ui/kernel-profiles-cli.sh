#!/usr/bin/env bash
# kernel-profiles-cli.sh — working CLI for limine kernel profile management.
#
#   list            list profiles in boot-menu order
#   status          booted profile + drift + on-disk config state
#   monitor         live monitor (machine-readable key=value on stdout)
#   switch <slug>   set DEFAULT_ENTRY to <slug>, validate, stage for install
#   cycle           switch to next profile in boot-menu order
#   edit <slug>     open profile in $EDITOR
#   audit snapshot [name]   benchmark + config snapshot -> baselines/<name>.json
#   audit compare <a> <b>   side-by-side config + benchmark deltas
#
# Read-only commands (list/status/monitor) are safe any time.
# switch/cycle only edit global.conf under the kernel-profiles tree and
# validate with render.sh --check; the actual /boot install still goes
# through `sudo render.sh --install` (needs root + re-enrolls the checksum).
set -euo pipefail

# KP root: env override wins, else derived from this file's location (ui/ -> ..)
KP_ROOT="${KERNEL_PROFILES_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
PROFILES_DIR="$KP_ROOT/profiles"
ORDER_FILE="$KP_ROOT/order.txt"
GLOBAL_CONF="$KP_ROOT/global.conf"
BASE_CMDLINE="$KP_ROOT/base.cmdline"
RENDER_SCRIPT="$KP_ROOT/render.sh"
MONITOR_SCRIPT="$KP_ROOT/ui/kernel-profiles-monitor.sh"
AUDIT_SCRIPT="$KP_ROOT/audit.py"

die() { echo "[kernel-profiles] ERROR: $*" >&2; exit 1; }

# slug -> "DIR|ENTRY_NAME"
profile_meta() {
    local slug="$1" p="$PROFILES_DIR/$slug.profile"
    [ -f "$p" ] || die "profile '$slug' not found"
    local dir="" name=""
    dir="$(bash -c 'source "$1"; printf %s "$DIR"' _ "$p")"
    name="$(bash -c 'source "$1"; printf %s "$ENTRY_NAME"' _ "$p")"
    [ -n "$name" ] || die "profile '$slug' has empty ENTRY_NAME"
    printf '%s|%s' "$dir" "$name"
}

# limine default_entry path for a slug: DIR/ENTRY_NAME, or /ENTRY_NAME if top-level
entry_path() {
    local meta dir name
    meta="$(profile_meta "$1")"
    dir="${meta%%|*}"; name="${meta#*|}"
    if [ -n "$dir" ]; then printf '%s/%s' "$dir" "$name"; else printf '/%s' "$name"; fi
}

cmd_list() {
    grep -v '^\s*$' "$ORDER_FILE"
}

cmd_status() {
    [ -x "$MONITOR_SCRIPT" ] || die "monitor script missing: $MONITOR_SCRIPT"
    local out
    out="$("$MONITOR_SCRIPT" 2>/dev/null)"
    local bp="" pct="" bs="" cd_="" rk="" de=""
    bp="$(grep '^booted_profile=' <<<"$out" | cut -d= -f2)"
    pct="$(grep '^match_pct=' <<<"$out" | cut -d= -f2)"
    bs="$(grep '^boot_state=' <<<"$out" | cut -d= -f2)"
    cd_="$(grep '^config_drift=' <<<"$out" | cut -d= -f2)"
    rk="$(grep '^running_kernel=' <<<"$out" | cut -d= -f2)"
    de="$(grep '^drift_explained=' <<<"$out" | cut -d= -f2)"
    echo "booted profile : $bp (${pct}% token match, $rk)"
    if [ "$bs" = "DRIFT" ]; then
        echo "boot drift     : YES — running kernel differs from '$bp'"
    elif [ "$bs" = "DRIFT_EXPLAINED" ]; then
        echo "boot drift     : explained — $de"
    else
        echo "boot drift     : no"
    fi
    echo "on-disk config : $cd_"
    echo "default entry  : $(grep -oP '^DEFAULT_ENTRY=\K.*' "$GLOBAL_CONF" | tr -d '"')"
}

cmd_monitor() {
    [ -x "$MONITOR_SCRIPT" ] || die "monitor script missing: $MONITOR_SCRIPT"
    exec "$MONITOR_SCRIPT" "$@"
}

cmd_switch() {
    local slug="${1:-}" ; [ -n "$slug" ] || die "usage: switch <profile>"
    local epath
    epath="$(entry_path "$slug")"  # dies if slug invalid
    # Update DEFAULT_ENTRY preserving the file's quoting style
    if grep -q '^DEFAULT_ENTRY=' "$GLOBAL_CONF"; then
        sed -i "s|^DEFAULT_ENTRY=.*|DEFAULT_ENTRY=\"$epath\"|" "$GLOBAL_CONF"
    else
        echo "DEFAULT_ENTRY=\"$epath\"" >> "$GLOBAL_CONF"
    fi
    echo "[kernel-profiles] default entry -> $epath"
    echo "[kernel-profiles] validating rendered config..."
    "$RENDER_SCRIPT" --check || die "rendered config failed validation — global.conf updated but NOT installed"
    echo "[kernel-profiles] valid. Install with: sudo $RENDER_SCRIPT --install"
    echo "[kernel-profiles] NOTE: takes effect on next boot."
}

cmd_cycle() {
    local cur
    cur="$("$MONITOR_SCRIPT" 2>/dev/null | grep '^booted_profile=' | cut -d= -f2)"
    [ -n "$cur" ] && [ "$cur" != "unknown" ] || die "cannot determine current profile"
    local slugs=() next="" found=0
    mapfile -t slugs < <(cmd_list)
    for s in "${slugs[@]}"; do
        if [ "$found" -eq 1 ]; then next="$s"; break; fi
        [ "$s" = "$cur" ] && found=1
    done
    [ -z "$next" ] && next="${slugs[0]}"  # wrap
    [ "$next" = "$cur" ] && die "only one profile available"
    echo "[kernel-profiles] cycling: $cur -> $next"
    cmd_switch "$next"
}

cmd_edit() {
    local slug="${1:-}" ; [ -n "$slug" ] || die "usage: edit <profile>"
    local p="$PROFILES_DIR/$slug.profile"
    [ -f "$p" ] || die "profile '$slug' not found"
    "${EDITOR:-nano}" "$p"
}

cmd_audit() {
    [ -f "$AUDIT_SCRIPT" ] || die "audit script missing: $AUDIT_SCRIPT"
    exec "$AUDIT_SCRIPT" "$@"
}

case "${1:-help}" in
    list)    cmd_list ;;
    status)  cmd_status ;;
    monitor)  shift; cmd_monitor "$@" ;;
    switch)  shift; cmd_switch "$@" ;;
    cycle)   cmd_cycle ;;
    edit)    shift; cmd_edit "$@" ;;
    audit)   shift; cmd_audit "$@" ;;
    help|--help|-h)
        sed -n '2,16p' "${BASH_SOURCE[0]}" | sed 's/^# \?//'
        echo; echo "profiles:"; cmd_list | sed 's/^/  /'
        ;;
    *) die "unknown command '$1' (try: list status monitor switch cycle edit audit)" ;;
esac

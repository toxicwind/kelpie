#!/usr/bin/env bash
# kernel-profiles/render.sh — render /boot/limine.conf from first-class kernel profiles.
# Usage: render.sh [--check] [--install]
#   (default)  print rendered config to stdout
#   --check    validate structure + require byte-identical match with live /boot/limine.conf
#   --install  validate, backup live config, install atomically, re-enroll config checksum (needs root)
#
# Structural guarantees:
#   - exactly one `cmdline:` line per linux entry BY CONSTRUCTION (single printf);
#     any newline inside a profile field is a hard error (injection guard).
#   - validate() refuses configs with missing/duplicate cmdline|kernel_path,
#     missing module_path, or kernel/ucode/initramfs files absent from BOOT_DIR.
#   - --install writes via same-filesystem rename (atomic) and re-runs
#     limine-enroll-config, because ENABLE_ENROLL_LIMINE_CONFIG=yes means an
#     un-enrolled edit will not boot.
set -euo pipefail
KP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BOOT_DIR="${BOOT_DIR:-/boot}"
BASE="$(cat "$KP_DIR/base.cmdline")"
# shellcheck disable=SC1090
source "$KP_DIR/global.conf"

render_entry() {  # $1=profile path, $2=indent (""/"  ")
    local ENTRY_NAME="" DIR="" COMMENT="" KERNEL_IMAGE="" UCODE_IMAGE=""
    local INITRAMFS_IMAGE="" CMDLINE_EXTRA="" CMDLINE_FULL=""
    source "$1"
    # Injection guard: a duplicate cmdline block can only be smuggled in via
    # an embedded newline in a profile field. Refuse it outright.
    local _f _v
    for _f in ENTRY_NAME DIR COMMENT KERNEL_IMAGE UCODE_IMAGE INITRAMFS_IMAGE CMDLINE_EXTRA CMDLINE_FULL; do
        _v="${!_f}"
        case "$_v" in *$'\n'*)
            echo "ERROR: newline in $_f of $1 — refusing to render" >&2
            return 1 ;;
        esac
    done
    [ -n "$ENTRY_NAME" ]    || { echo "ERROR: empty ENTRY_NAME in $1" >&2; return 1; }
    [ -n "$KERNEL_IMAGE" ]  || { echo "ERROR: empty KERNEL_IMAGE in $1" >&2; return 1; }
    [ -n "$UCODE_IMAGE" ]   || { echo "ERROR: empty UCODE_IMAGE in $1" >&2; return 1; }
    [ -n "$INITRAMFS_IMAGE" ] || { echo "ERROR: empty INITRAMFS_IMAGE in $1" >&2; return 1; }
    local cmdline="$BASE ${CMDLINE_EXTRA:-}"
    [ -n "$CMDLINE_FULL" ] && cmdline="$CMDLINE_FULL"
    [ -n "$cmdline" ] || { echo "ERROR: empty cmdline in $1" >&2; return 1; }
    printf '%s/%s\n' "$2" "$ENTRY_NAME"
    [ -n "$COMMENT" ] && printf '%s  comment: %s\n' "$2" "$COMMENT"
    printf '%s  protocol: linux\n' "$2"
    printf '%s  kernel_path: boot():/%s\n' "$2" "$KERNEL_IMAGE"
    printf '%s  cmdline: %s\n' "$2" "$cmdline"
    printf '%s  module_path: boot():/%s\n' "$2" "$UCODE_IMAGE"
    printf '%s  module_path: boot():/%s\n' "$2" "$INITRAMFS_IMAGE"
    printf '\n'
}

render_all() {
    printf 'default_entry: %s\ntimeout: %s\n\n' "$DEFAULT_ENTRY" "$TIMEOUT"
    printf '/+%s\n' "$DIR_NAME"
    printf '  comment: machine-id=%s\n\n' "$MACHINE_ID"
    while read -r slug; do
        [ -n "$slug" ] || continue
        p="$KP_DIR/profiles/${slug}.profile"
        dirval="$(bash -c 'source "$1"; printf %s "$DIR"' _ "$p")"
        if [ "$dirval" = "$DIR_NAME" ]; then
            render_entry "$p" "  "
        fi
    done < "$KP_DIR/order.txt"
    printf '/EFI fallback\nprotocol: efi\npath: boot():/EFI/BOOT/BOOTX64.EFI\n\n'
    while read -r slug; do
        [ -n "$slug" ] || continue
        p="$KP_DIR/profiles/${slug}.profile"
        dirval="$(bash -c 'source "$1"; printf %s "$DIR"' _ "$p")"
        if [ -z "$dirval" ]; then
            render_entry "$p" ""
        fi
    done < "$KP_DIR/order.txt"
}

validate() {  # $1 = file : structural checks + referenced files must exist in BOOT_DIR
    BOOT_DIR="$BOOT_DIR" python3 - "$1" << 'EOF'
import os, sys
boot = os.environ.get('BOOT_DIR', '/boot')
entries, cur = [], None
for l in open(sys.argv[1]).read().split('\n'):
    s = l.strip()
    if s.startswith('/') and not s.startswith('boot():'):
        if cur: entries.append(cur)
        cur = {'name': s, 'kv': []}
    elif cur and s and ':' in s:
        k, v = s.split(':', 1)
        cur['kv'].append((k.strip(), v.strip()))
if cur: entries.append(cur)
bad = 0
for e in entries:
    ks = [k for k, _ in e['kv']]
    if 'kernel_path' in ks:  # linux entry
        ok = ks.count('cmdline') == 1 and ks.count('kernel_path') == 1 and ks.count('module_path') >= 1
        if not ok:
            print(f"BROKEN STRUCTURE: {e['name']} keys={ks}")
            bad += 1
        for k, v in e['kv']:
            if k in ('kernel_path', 'module_path'):
                p = v.replace('boot():/', '')
                if not os.path.isfile(os.path.join(boot, p)):
                    print(f"MISSING FILE: {e['name']}: {k} -> {p} not in {boot}")
                    bad += 1
if not entries:
    print("BROKEN STRUCTURE: no entries parsed at all")
    bad += 1
sys.exit(1 if bad else 0)
EOF
}

case "${1:-}" in
    --check)
        tmp="$(mktemp)"
        render_all > "$tmp"
        validate "$tmp" || { echo "ABORT: rendered config failed validation"; rm -f "$tmp"; exit 1; }
        echo "rendered config structurally valid"
        if cmp -s /boot/limine.conf "$tmp"; then
            echo "IDENTICAL to live /boot/limine.conf (byte-for-byte)"
        else
            echo "DIFFERS from live /boot/limine.conf:"
            diff -u /boot/limine.conf "$tmp" || true
            rm -f "$tmp"
            exit 1
        fi
        rm -f "$tmp"
        ;;
    --install)
        [ "$(id -u)" -eq 0 ] || { echo "ABORT: --install needs root (writes /boot, re-enrolls config)" >&2; exit 1; }
        tmp="$(mktemp /boot/.limine.conf.render.XXXXXX)"
        render_all > "$tmp"
        validate "$tmp" || { echo "ABORT: rendered config failed validation — live config untouched"; rm -f "$tmp"; exit 1; }
        bak="/boot/limine.conf.bak-$(date +%Y%m%d-%H%M%S)"
        cp -a /boot/limine.conf "$bak" && echo "backup: $bak"
        chmod --reference=/boot/limine.conf "$tmp"
        mv -f "$tmp" /boot/limine.conf && echo "installed /boot/limine.conf (atomic rename)"
        # ENABLE_ENROLL_LIMINE_CONFIG=yes: the bootloader embeds a checksum of
        # this file; an un-enrolled edit will not boot. Re-enroll unconditionally.
        if command -v limine-enroll-config >/dev/null 2>&1; then
            limine-enroll-config && echo "re-enrolled config checksum"
        else
            echo "WARN: limine-enroll-config not found — checksum NOT re-enrolled" >&2
        fi
        ;;
    *)
        render_all
        ;;
esac

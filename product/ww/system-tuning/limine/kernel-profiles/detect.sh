#!/usr/bin/env bash
# kernel-profiles/detect.sh — auto-detect installed kernels, map profiles to them.
# No writes. Safe to run any time.
set -u
KP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BOOT_DIR="${BOOT_DIR:-/boot}"

echo "=== kernel auto-detect ==="
echo "running kernel : $(uname -r)"
echo "boot dir       : $BOOT_DIR"
echo
echo "--- installed kernel images ---"
found=0
for vmlinuz in "$BOOT_DIR"/vmlinuz-*; do
    [ -e "$vmlinuz" ] || continue
    found=1
    img="${vmlinuz##*/}"                # vmlinuz-linux-cachyos-bore
    flavor="${img#vmlinuz-linux-}"      # cachyos-bore
    initramfs="$BOOT_DIR/initramfs-linux-${flavor}.img"
    moddir="$(ls -d /lib/modules/*-"${flavor}" 2>/dev/null | tr '\n' ' ')"
    [ -f "$initramfs" ] && ir="ok" || ir="MISSING"
    [ -n "$moddir" ] && md="ok" || md="MISSING"
    run=""
    case "$(uname -r)" in *-"${flavor}") run="  <-- RUNNING";; esac
    printf '  %-32s initramfs=%-7s modules=%-7s%s\n' "$img" "$ir" "$md" "$run"
done
[ "$found" -eq 1 ] || echo "  (none found)"
echo
echo "--- profile -> kernel mapping ---"
for profile in "$KP_DIR"/profiles/*.profile; do
    # shellcheck disable=SC1090
    ENTRY_NAME=""; KERNEL_IMAGE=""; UCODE_IMAGE=""; INITRAMFS_IMAGE=""
    source "$profile"
    slug="$(basename "$profile" .profile)"
    status="OK"
    [ -f "$BOOT_DIR/$KERNEL_IMAGE" ]    || status="MISSING kernel $KERNEL_IMAGE"
    [ -f "$BOOT_DIR/$UCODE_IMAGE" ]     || status="MISSING ucode $UCODE_IMAGE"
    [ -f "$BOOT_DIR/$INITRAMFS_IMAGE" ]  || status="MISSING initramfs $INITRAMFS_IMAGE"
    printf '  %-14s -> %-30s [%s]\n' "$slug" "$KERNEL_IMAGE" "$status"
done

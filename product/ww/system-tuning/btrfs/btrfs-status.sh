#!/usr/bin/env bash
# system-tuning/btrfs/btrfs-status.sh — btrfs health report + guarded actions.
#
# Read-only by default. Reports:
#   df, btrfs filesystem usage (Data/Metadata/System allocation),
#   device-unallocated headroom, quota rescan state, qgroups by exclusive
#   bytes, subvolume/snapshot counts, balance status, device error counters.
#
# Destructive actions are GUARDED: they require --force AND an interactive
# confirmation (or BTRFS_STATUS_ASSUME_YES=1). Balance additionally enforces
# POLICY.md rule 2: refused when device-unallocated < 1 GiB.
#
# Usage:
#   btrfs-status.sh [--mount /]            # human-readable report (default)
#   btrfs-status.sh delete-snapshot <num> --force
#   btrfs-status.sh balance [--force] [--dusage 30] [--musage 30]
#
# Needs root for btrfs ioctls; uses sudo (passwordless on yote by design).
set -u

MNT="/"
FORCE=0
ASSUME_YES="${BTRFS_STATUS_ASSUME_YES:-0}"
DUSAGE=30
MUSAGE=30
ACTION="report"
SNAP_NUM=""

usage() {
    sed -n '2,20p' "$0" | sed 's/^# //; s/^#//'
    exit "${1:-0}"
}

while [ $# -gt 0 ]; do
    case "$1" in
        --mount) MNT="$2"; shift 2 ;;
        --force) FORCE=1; shift ;;
        --dusage) DUSAGE="$2"; shift 2 ;;
        --musage) MUSAGE="$2"; shift 2 ;;
        delete-snapshot) ACTION="delete-snapshot"; SNAP_NUM="${2:-}"; shift 2 ;;
        balance) ACTION="balance"; shift ;;
        -h|--help) usage 0 ;;
        *) echo "unknown arg: $1" >&2; usage 1 ;;
    esac
done

if [ ! -d "$MNT" ]; then
    echo "ERROR: mount point $MNT does not exist" >&2; exit 1
fi

confirm() { # prompt -> 0 if confirmed
    if [ "$FORCE" -ne 1 ]; then
        echo "refusing: destructive action needs --force" >&2
        return 1
    fi
    if [ "$ASSUME_YES" = "1" ]; then
        return 0
    fi
    local ans
    read -rp "$1 [type YES to confirm]: " ans
    [ "$ans" = "YES" ]
}

unallocated_bytes() {
    # "Device unallocated:" (Overall section) carries the bytes on one line;
    # the per-device "Unallocated:" section lists values on following lines.
    sudo btrfs filesystem usage -b "$MNT" 2>/dev/null \
        | grep -m1 'Device unallocated:' | grep -o '[0-9][0-9,]*' | tr -d ',' | head -1
}

human() { # bytes -> human
    local b="${1:-0}"
    if [ "$b" -ge 1099511627776 ] 2>/dev/null; then
        awk "BEGIN{printf \"%.1f TiB\", $b/1099511627776}"
    elif [ "$b" -ge 1073741824 ]; then
        awk "BEGIN{printf \"%.1f GiB\", $b/1073741824}"
    elif [ "$b" -ge 1048576 ]; then
        awk "BEGIN{printf \"%.1f MiB\", $b/1048576}"
    else
        echo "${b} B"
    fi
}

do_report() {
    echo "=== btrfs status: $MNT ==="
    echo
    echo "--- df ---"
    df -h "$MNT" | head -2
    echo
    echo "--- filesystem usage (allocation) ---"
    sudo btrfs filesystem usage -h "$MNT" 2>&1 | sed -n '1,40p'
    echo
    local unalloc
    unalloc="$(unallocated_bytes)"
    echo "--- headroom ---"
    echo "device-unallocated: $(human "$unalloc")"
    if [ -n "$unalloc" ] && [ "$unalloc" -lt 1073741824 ] 2>/dev/null; then
        echo "WARNING: unallocated < 1 GiB — balance is refused by policy (POLICY.md rule 2)"
    fi
    echo
    echo "--- quota rescan state ---"
    sudo btrfs quota rescan -s "$MNT" 2>&1 | head -3
    echo
    echo "--- qgroups by exclusive bytes (top 8, needs quotas) ---"
    if sudo btrfs quota rescan -s "$MNT" 2>/dev/null | grep -qi "no rescan"; then
        sudo btrfs qgroup show -pcre --raw "$MNT" 2>/dev/null \
            | tail -n +3 | sort -k3 -n | tail -8 \
            | awk '{printf "  %-12s rfer=%-14s excl=%s\n", $1, $2, $3}'
    else
        echo "  (rescan in progress or quotas off — qgroup numbers not trustworthy)"
    fi
    echo
    echo "--- subvolumes / snapshots ---"
    local nsub
    nsub="$(sudo btrfs subvolume list "$MNT" 2>/dev/null | wc -l)"
    echo "subvolumes (btrfs list): $nsub"
    if sudo test -d "$MNT/.snapshots" 2>/dev/null; then
        echo "snapper snapshots in $MNT/.snapshots: $(sudo ls "$MNT/.snapshots" 2>/dev/null | wc -l)"
        # snapperd can wedge (2026-09-21: `snapper -c root list` hung >120s);
        # never let its listing hang the report.
        timeout 15 sudo snapper -c root list 2>/dev/null | tail -n +3 | head -15 \
            || echo "(snapper list unavailable/timed out — snapperd may be wedged)"
    else
        echo "(no .snapshots dir on $MNT)"
    fi
    echo
    echo "--- balance status ---"
    sudo btrfs balance status "$MNT" 2>&1 | head -5
    echo
    echo "--- device error counters (non-zero only) ---"
    sudo btrfs device stats "$MNT" 2>/dev/null \
        | grep -v '\. 0$' | grep -v ' 0$' | head -20 || true
    echo
    echo "=== end ==="
}

do_delete_snapshot() {
    [ -n "$SNAP_NUM" ] || { echo "ERROR: delete-snapshot needs a number" >&2; exit 1; }
    echo "about to run: snapper -c root delete $SNAP_NUM"
    confirm "delete snapper snapshot $SNAP_NUM on $MNT?" \
        || { echo "aborted." >&2; exit 1; }
    sudo snapper -c root delete "$SNAP_NUM"
    echo "deleted snapshot $SNAP_NUM; re-run without args to confirm space."
}

do_balance() {
    local unalloc
    unalloc="$(unallocated_bytes)"
    echo "device-unallocated: $(human "$unalloc")"
    if [ -z "$unalloc" ]; then
        echo "ERROR: could not read unallocated bytes; refusing." >&2; exit 1
    fi
    # POLICY.md rule 2: no balance while device-unallocated < 1 GiB
    if [ "$unalloc" -lt 1073741824 ]; then
        echo "REFUSED: device-unallocated < 1 GiB — a -dusage balance must" >&2
        echo "allocate target chunks and cannot start. Delete first, verify" >&2
        echo "unallocated grew, then balance. (POLICY.md rule 2)" >&2
        exit 1
    fi
    echo "about to run: btrfs balance start -dusage=$DUSAGE -musage=$MUSAGE $MNT"
    confirm "balance $MNT (-dusage=$DUSAGE -musage=$MUSAGE)?" \
        || { echo "aborted." >&2; exit 1; }
    sudo btrfs balance start "-dusage=$DUSAGE" "-musage=$MUSAGE" "$MNT"
}

case "$ACTION" in
    report) do_report ;;
    delete-snapshot) do_delete_snapshot ;;
    balance) do_balance ;;
esac

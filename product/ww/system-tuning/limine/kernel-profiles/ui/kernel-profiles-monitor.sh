#!/usr/bin/env bash
# kernel-profiles/ui/kernel-profiles-monitor.sh — live kernel profile monitor.
#
# Answers: which profile did the RUNNING kernel actually boot from, what is
# configured to boot next, and has anything drifted? Read-only. Safe any time.
#
# Detection: token-set comparison of /proc/cmdline against each profile's
# effective cmdline (base.cmdline + CMDLINE_EXTRA, or CMDLINE_FULL), with
# quote normalization and a kernel-image tiebreaker from uname -r.
#
# Drift classification: tokens listed in removed-params.txt were deliberately
# removed from profiles. A running kernel booted BEFORE the removal still
# carries them — drift consisting ONLY of those tokens is DRIFT_EXPLAINED
# (resolves on next reboot), not unexplained DRIFT.
#
# Output: machine-readable key=value on stdout (bar widgets), human summary
# on stderr. Exit 0 always — drift is reported in fields, not the exit code.
set -u
KP_DIR="${KERNEL_PROFILES_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
BASE="$(cat "$KP_DIR/base.cmdline")"
BOOTED_RAW="$(cat /proc/cmdline)"
RUNNING_KERNEL="$(uname -r)"

norm() { tr -d '"' <<<"$1"; }

BOOTED_NORM="$(norm "$BOOTED_RAW")"
echo "$BOOTED_NORM" | tr ' ' '\n' | grep -v '^$' | sort -u > /tmp/kpm-booted.tok
booted_count=$(wc -l < /tmp/kpm-booted.tok)

# Kernel-image tiebreaker: vmlinuz-linux-cachyos-bore boots *-cachyos-bore,
# vmlinuz-linux-cachyos boots the rest. Disambiguates near-identical cmdlines
# (bore vs main-nvreg).
if [[ "$RUNNING_KERNEL" == *-cachyos-bore ]]; then
    BOOTED_IMAGE="vmlinuz-linux-cachyos-bore"
else
    BOOTED_IMAGE="vmlinuz-linux-cachyos"
fi

best_slug="unknown"
best_overlap=0
best_image_match=0
best_extra=""
best_missing=""

for p in "$KP_DIR"/profiles/*.profile; do
    ENTRY_NAME=""; CMDLINE_EXTRA=""; CMDLINE_FULL=""; KERNEL_IMAGE=""
    # shellcheck disable=SC1090
    source "$p"
    slug="$(basename "$p" .profile)"
    if [ -n "${CMDLINE_FULL:-}" ]; then
        eff="$CMDLINE_FULL"
    else
        eff="$BASE ${CMDLINE_EXTRA:-}"
    fi
    norm "$eff" | tr ' ' '\n' | grep -v '^$' | sort -u > /tmp/kpm-prof.tok
    overlap=$(comm -12 /tmp/kpm-booted.tok /tmp/kpm-prof.tok | wc -l)
    image_match=0
    [ "${KERNEL_IMAGE:-}" = "$BOOTED_IMAGE" ] && image_match=1
    if [ "$overlap" -gt "$best_overlap" ] || \
       { [ "$overlap" -eq "$best_overlap" ] && [ "$image_match" -gt "$best_image_match" ]; }; then
        best_overlap=$overlap
        best_image_match=$image_match
        best_slug=$slug
        best_extra="$(comm -23 /tmp/kpm-booted.tok /tmp/kpm-prof.tok | tr '\n' ' ')"
        best_missing="$(comm -13 /tmp/kpm-booted.tok /tmp/kpm-prof.tok | tr '\n' ' ')"
    fi
done

if [ "$booted_count" -gt 0 ]; then
    match_pct=$(( best_overlap * 100 / booted_count ))
else
    match_pct=0
fi

# Config drift: on-disk /boot/limine.conf vs profiles (byte-exact via render.sh).
config_drift="unknown"
if "$KP_DIR/render.sh" --check >/dev/null 2>&1; then
    config_drift="clean"
else
    config_drift="DIRTY"
fi

# Drift classification: is every drift token a known-removed one?
boot_state="exact"
drift_explained=""
if [ "$match_pct" -lt 100 ]; then
    boot_state="DRIFT"
    # Build the known-harmless set from removed-params.txt
    if [ -f "$KP_DIR/removed-params.txt" ]; then
        grep -v '^\s*#' "$KP_DIR/removed-params.txt" | grep -v '^\s*$' | sort -u > /tmp/kpm-removed.tok
        # All drift tokens (booted_only + profile_only) must be in the removed set
        echo "${best_extra% } ${best_missing% }" | tr ' ' '\n' | grep -v '^$' | sort -u > /tmp/kpm-drift.tok
        unexplained=$(comm -23 /tmp/kpm-drift.tok /tmp/kpm-removed.tok | wc -l)
        if [ "$unexplained" -eq 0 ] && [ -s /tmp/kpm-drift.tok ]; then
            boot_state="DRIFT_EXPLAINED"
            drift_explained="removed parameter(s), resolves on next reboot"
        fi
    fi
fi

# Configured default: what WILL boot next (limine default_entry path).
# Distinct from booted_profile (what DID boot). Both matter.
default_entry="$(grep -oP '^DEFAULT_ENTRY=\s*"\K[^"]+' "$KP_DIR/global.conf" 2>/dev/null || echo unknown)"
default_slug="unknown"
for p in "$KP_DIR"/profiles/*.profile; do
    ENTRY_NAME=""; DIR=""
    # shellcheck disable=SC1090
    source "$p" 2>/dev/null || continue
    slug="$(basename "$p" .profile)"
    if [ -n "$DIR" ]; then epath="$DIR/$ENTRY_NAME"; else epath="/$ENTRY_NAME"; fi
    if [ "$epath" = "$default_entry" ]; then default_slug="$slug"; break; fi
done

# ---- machine-readable stdout ----
echo "booted_profile=$best_slug"
echo "match_pct=$match_pct"
echo "boot_state=$boot_state"
echo "booted_only=${best_extra% }"
echo "profile_only=${best_missing% }"
echo "drift_explained=$drift_explained"
echo "default_entry=$default_entry"
echo "default_slug=$default_slug"
echo "config_drift=$config_drift"
echo "running_kernel=$RUNNING_KERNEL"

# ---- human summary stderr ----
{
    echo "[kernel-profiles] running $RUNNING_KERNEL"
    echo "[kernel-profiles] booted profile: $best_slug (${match_pct}% token match)"
    if [ "$boot_state" = "DRIFT" ]; then
        echo "[kernel-profiles] BOOT DRIFT: running kernel differs from profile '$best_slug'"
        [ -n "${best_extra% }" ] && echo "[kernel-profiles]   booted-only : ${best_extra% }"
        [ -n "${best_missing% }" ] && echo "[kernel-profiles]   profile-only: ${best_missing% }"
    elif [ "$boot_state" = "DRIFT_EXPLAINED" ]; then
        echo "[kernel-profiles] BOOT DRIFT (explained): $drift_explained"
        [ -n "${best_extra% }" ] && echo "[kernel-profiles]   booted-only : ${best_extra% }"
    fi
    echo "[kernel-profiles] default next boot: $default_slug"
    echo "[kernel-profiles] on-disk config vs profiles: $config_drift"
} >&2

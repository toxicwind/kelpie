#!/usr/bin/env bash
# Pens-scripts-hypr // ww — Working Wuff
# System Tuning & Bootloader Sync Script
# Applies audited Limine, sysctl, and udev tuning to the system safely
#
# STAGING_ROOT: when set (non-empty), every install lands under
# $STAGING_ROOT instead of / and all live-system mutations
# (sysctl --system, udevadm reload/trigger, modprobe, daemon-reload,
# service enable/restart) are skipped with a log line. Used by
# system-tuning/tests/installer-staging-test.sh to prove copy fidelity
# (including zero-byte masks) and idempotency without touching the box.

set -e
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STAGING_ROOT="${STAGING_ROOT:-}"

if [ -n "$STAGING_ROOT" ]; then
    echo "!!! STAGING MODE: installing under $STAGING_ROOT, no live mutation !!!"
fi

# live_only: run "$@" on the live system; in staging, log and skip.
live_only() {
    if [ -n "$STAGING_ROOT" ]; then
        echo "   [staging] skip: $*"
    else
        "$@"
    fi
}

# install_file: byte-faithful copy with a deterministic 644 mode.
# (plain cp inherits source-mode & umask, which once produced a 640
# drop-in unreadable by non-root; install -m pins the mode.)
install_file() { # src destdir
    sudo install -m 644 "$1" "$2"
}

echo "=== Pens-scripts-hypr System Tuning Synchronizer ==="

# 1. Sysctl configurations
echo "-> Applying sysctl configurations..."
if [ -d "$SCRIPT_DIR/sysctl" ]; then
    for f in "$SCRIPT_DIR"/sysctl/*.conf; do
        if [ -f "$f" ]; then
            echo "   Installing $(basename "$f") -> ${STAGING_ROOT}/etc/sysctl.d/"
            sudo mkdir -p "${STAGING_ROOT}/etc/sysctl.d"
            install_file "$f" "${STAGING_ROOT}/etc/sysctl.d/"
        fi
    done
    if [ -n "$STAGING_ROOT" ]; then
        echo "   [staging] skip: sudo sysctl --system"
    else
        sudo sysctl --system >/dev/null 2>&1 || true
    fi
    echo "   [OK] Sysctl settings reloaded."
fi

# 2. Udev rules
echo "-> Applying udev permissions rules..."
if [ -d "$SCRIPT_DIR/udev" ]; then
    for f in "$SCRIPT_DIR"/udev/*.rules; do
        if [ -f "$f" ]; then
            echo "   Installing $(basename "$f") -> ${STAGING_ROOT}/etc/udev/rules.d/"
            sudo mkdir -p "${STAGING_ROOT}/etc/udev/rules.d"
            # byte-faithful, including zero-byte masks (see udev/README.md)
            install_file "$f" "${STAGING_ROOT}/etc/udev/rules.d/"
        fi
    done
    live_only sudo udevadm control --reload-rules || true
    live_only sudo udevadm trigger || true
    echo "   [OK] Udev rules reloaded."
fi

# 3. Kernel module autoloading
echo "-> Ensuring kernel modules (i2c-dev, uinput)..."
sudo mkdir -p "${STAGING_ROOT}/etc/modules-load.d"
echo "i2c-dev" | sudo tee "${STAGING_ROOT}/etc/modules-load.d/i2c-dev.conf" >/dev/null
echo "uinput" | sudo tee "${STAGING_ROOT}/etc/modules-load.d/uinput.conf" >/dev/null
sudo chmod 644 "${STAGING_ROOT}/etc/modules-load.d/i2c-dev.conf" "${STAGING_ROOT}/etc/modules-load.d/uinput.conf"
live_only sudo modprobe i2c-dev 2>/dev/null || true
live_only sudo modprobe uinput 2>/dev/null || true
echo "   [OK] Kernel modules configured."

# 4. Limine default configuration
echo "-> Verifying Limine bootloader defaults..."
if [ -f "$SCRIPT_DIR/limine/default-limine" ]; then
    echo "   Template available at $SCRIPT_DIR/limine/default-limine"
    if [ ! -f "${STAGING_ROOT}/etc/default/limine" ]; then
        echo "   Installing default Limine config to ${STAGING_ROOT}/etc/default/limine..."
        sudo mkdir -p "${STAGING_ROOT}/etc/default"
        install_file "$SCRIPT_DIR/limine/default-limine" "${STAGING_ROOT}/etc/default"
    fi
    echo "   [OK] Limine defaults verified."
fi

# 5. Systemd drop-ins (2026-09-21: nvidia-persistenced self-healing)
echo "-> Applying systemd drop-ins..."
if [ -d "$SCRIPT_DIR/systemd" ]; then
    for d in "$SCRIPT_DIR"/systemd/*; do
        if [ -d "$d" ]; then
            name="$(basename "$d")"
            echo "   Installing $name -> ${STAGING_ROOT}/etc/systemd/system/$name/"
            sudo mkdir -p "${STAGING_ROOT}/etc/systemd/system/$name"
            for f in "$d"/*; do
                if [ -f "$f" ]; then
                    install_file "$f" "${STAGING_ROOT}/etc/systemd/system/$name/"
                fi
            done
        fi
    done
    live_only sudo systemctl daemon-reload || true
    echo "   [OK] Systemd drop-ins installed, daemon reloaded."
fi

# 6. Reconcile services whose drop-ins changed (2026-09-21 corrective:
#    a drop-in does nothing until its service restarts).
#    <unit>.d -> unit; restart if active, else enable --now.
echo "-> Reconciling services with new drop-ins..."
if [ -d "$SCRIPT_DIR/systemd" ]; then
    for d in "$SCRIPT_DIR"/systemd/*; do
        if [ -d "$d" ]; then
            unit="$(basename "$d")"
            unit="${unit%.d}"
            if [ -n "$STAGING_ROOT" ]; then
                echo "   [staging] skip: reconcile $unit (restart-if-active else enable --now)"
            elif systemctl is-active --quiet "$unit" 2>/dev/null; then
                echo "   Restarting $unit to apply drop-in..."
                sudo systemctl restart "$unit" || true
            else
                echo "   Enabling + starting $unit..."
                sudo systemctl enable --now "$unit" || true
            fi
        fi
    done
    echo "   [OK] Services reconciled."
fi

echo "=== All system tuning applied successfully! ==="

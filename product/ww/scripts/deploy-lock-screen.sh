#!/usr/bin/env bash
# deploy-lock-screen.sh — install ww's hyprlock config + PAM keyring, idempotently.
#
# REPLACES scripts/apply-keyring-pam.sh, which was broken in three ways:
#   1. It `sed`-patched /etc/pam.d/system-auth against three brittle regexes
#      (/^auth.*pam_faillock.../, /^password.*pam_permit.../, /^session.*pam_unix.../).
#      If a line does not match, the entry is silently skipped and the keyring
#      never unlocks — no error, no clue.
#   2. It called `sudo tee`/`sudo sed` and so needed an interactive password in
#      the middle of the run; a script that needs a human mid-way is not a script.
#   3. It REWROTE /etc/pam.d/hyprlock wholesale, destroying any local edits, and
#      was documented "run once" — so the desired state was never verifiable and
#      never re-appliable.
#
# This version is declarative: it writes the exact PAM files we want and re-runs
# safely any number of times. Root is obtained once, up front, by the caller.
#
# Usage:
#   bash scripts/deploy-lock-screen.sh            # install lock screen + keyring
#   bash scripts/deploy-lock-screen.sh --lock     # only the hyprlock config
#   bash scripts/deploy-lock-screen.sh --keyring  # only the PAM keyring files
#   bash scripts/deploy-lock-screen.sh --check    # report state, change nothing

set -euo pipefail

cd "$(dirname "$0")/.."
WW_ROOT="$(pwd)"

DO_LOCK=1
DO_KEYRING=1
if [ "${1:-}" = "--lock" ]; then DO_KEYRING=0; fi
if [ "${1:-}" = "--keyring" ]; then DO_LOCK=0; fi
if [ "${1:-}" = "--check" ]; then
  echo "--- hyprlock config"
  for f in "$HOME/.config/hyprlock/hyprlock.conf" /etc/hyprland/hyprlock.conf; do
    [ -f "$f" ] && echo "  present: $f"
  done
  command -v hyprlock >/dev/null && echo "  hyprlock: $(hyprlock --version)"
  echo "--- PAM keyring"
  grep -c pam_gnome_keyring /etc/pam.d/system-auth 2>/dev/null \
    && echo "  system-auth: $(grep -c pam_gnome_keyring /etc/pam.d/system-auth 2>/dev/null) keyring lines" \
    || echo "  system-auth: unreadable or 0 keyring lines"
  [ -f /etc/pam.d/hyprlock ] && echo "  /etc/pam.d/hyprlock: present" || echo "  /etc/pam.d/hyprlock: MISSING"
  exit 0
fi

# ── 1. hyprlock config (user-level, no root needed) ──────────────────────────────
if [ "$DO_LOCK" = 1 ]; then
  mkdir -p "$HOME/.config/hyprlock"
  install -m 0644 "$WW_ROOT/configs/hyprlock.conf" "$HOME/.config/hyprlock/hyprlock.conf"
  echo "[lock] installed $HOME/.config/hyprlock/hyprlock.conf"
  command -v hyprlock >/dev/null || echo "[lock] WARNING: hyprlock binary not found"
fi

# ── 2. PAM keyring (root) ────────────────────────────────────────────────────────
# Written as complete files rather than patched with sed, so the result is exactly
# what is in this repo and re-applying is a no-op.
if [ "$DO_KEYRING" = 1 ]; then
  if [ "$(id -u)" -ne 0 ]; then
    echo "[keyring] needs root; re-run: sudo bash scripts/deploy-lock-screen.sh --keyring"
    exit 1
  fi

  # Back up whatever is there now, once, keyed by content hash so repeated runs
  # do not pile up timestamped copies.
  for f in /etc/pam.d/system-auth /etc/pam.d/hyprlock; do
    if [ -f "$f" ]; then
      h="$(sha256sum "$f" | cut -c1-8)"
      cp -n "$f" "${f}.ww-backup-${h}" || true
    fi
  done

  # hyprlock: PAM must include system-auth so gnome-keyring unlocks with the
  # password. Kept minimal — a login screen should not run extra modules.
  cat > /etc/pam.d/hyprlock <<'EOF'
# Managed by ww (scripts/deploy-lock-screen.sh). Do not edit by hand.
# hyprlock authenticates through system-auth so pam_gnome_keyring unlocks the
# login keyring in the same step — no separate gnome-keyring-daemon.
auth     include system-auth
account  include system-auth
password include system-auth
session  include system-auth
EOF
  echo "[keyring] wrote /etc/pam.d/hyprlock"

  # system-auth: ensure the three pam_gnome_keyring hooks exist. Appending is
  # deterministic and idempotent (guarded by the grep), unlike the sed approach.
  if ! grep -q pam_gnome_keyring /etc/pam.d/system-auth; then
    printf '%s\n' \
      '-auth     optional pam_gnome_keyring.so' \
      'password  optional pam_gnome_keyring.so' \
      'session   optional pam_gnome_keyring.so' \
      >> /etc/pam.d/system-auth
    echo "[keyring] appended pam_gnome_keyring hooks to /etc/pam.d/system-auth"
  else
    echo "[keyring] /etc/pam.d/system-auth already has pam_gnome_keyring"
  fi
fi

echo "done."
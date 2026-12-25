#!/usr/bin/env bash
# system-tuning/tests/installer-staging-test.sh
#
# Isolated test for apply-system-tuning.sh. Proves, without touching the
# live box (STAGING_ROOT mode):
#   1. zero-byte udev masks are copied byte-faithfully (cp, no transform)
#   2. systemd drop-ins land at the right paths with the right content
#   3. the installer is idempotent (two runs -> identical file tree)
#   4. every live-system mutation is skipped in staging mode
#   5. the installer exits 0 on both runs
#
# Run from anywhere: ./installer-staging-test.sh
set -e
TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TUNING="$(cd "$TEST_DIR/.." && pwd)"
INSTALLER="$TUNING/apply-system-tuning.sh"
STAGE="$(mktemp -d /tmp/end4-installer-test.XXXXXX)"
# installed files may be root-owned (installer uses sudo); clean up accordingly
trap 'sudo rm -rf "$STAGE" 2>/dev/null || rm -rf "$STAGE" 2>/dev/null || true' EXIT

fail=0
check() { # description, then a test command...
    local desc="$1"; shift
    if "$@" >/dev/null 2>&1; then
        echo "PASS: $desc"
    else
        echo "FAIL: $desc"
        fail=1
    fi
}

snapshot_tree() { # -> sorted sha256 list of installed files
    ( cd "$STAGE" && find etc -type f -exec sha256sum {} + 2>/dev/null | sort )
}

echo "== run 1 =="
STAGING_ROOT="$STAGE" bash "$INSTALLER" >"$STAGE/run1.log" 2>&1
rc1=$?
snapshot_tree >"$STAGE/.snap1"

echo "== run 2 =="
STAGING_ROOT="$STAGE" bash "$INSTALLER" >"$STAGE/run2.log" 2>&1
rc2=$?
snapshot_tree >"$STAGE/.snap2"

check "run 1 exits 0" test "$rc1" -eq 0
check "run 2 exits 0" test "$rc2" -eq 0

# 1. zero-byte mask fidelity
MASK="$STAGE/etc/udev/rules.d/30-zram.rules"
check "mask installed at etc/udev/rules.d/30-zram.rules" test -f "$MASK"
check "mask is zero bytes (stat)" test "$(stat -c%s "$MASK")" = "0"
check "mask is zero bytes (test -s)" test ! -s "$MASK"
check "mask installed world-readable (644)" test "$(stat -c%a "$MASK")" = "644"

# 2. systemd drop-in placement + content
DROP="$STAGE/etc/systemd/system/nvidia-persistenced.service.d/restart.conf"
check "drop-in installed" test -f "$DROP"
check "drop-in sets Restart=on-failure" grep -q '^Restart=on-failure' "$DROP"
check "drop-in sets RestartSec=15" grep -q '^RestartSec=15' "$DROP"
check "drop-in matches repo source" cmp -s "$DROP" "$TUNING/systemd/nvidia-persistenced.service.d/restart.conf"

# 3. idempotency: identical file tree across runs
check "idempotent across two runs" diff -q "$STAGE/.snap1" "$STAGE/.snap2"

# 4. every live mutation skipped in staging (run 1 log)
for mutation in "sysctl --system" "udevadm control --reload-rules" \
                "udevadm trigger" "modprobe i2c-dev" "modprobe uinput" \
                "systemctl daemon-reload" "reconcile nvidia-persistenced.service"; do
    check "staging skips: $mutation" grep -q "staging.*$mutation" "$STAGE/run1.log"
done

# 5. nothing leaked outside STAGING_ROOT: no /etc write happened.
#    (functional proxy: the repo's /etc paths only ever appear prefixed
#    by STAGING_ROOT in a non-comment, non-echo installer line)
leak="$(grep -n '/etc/' "$INSTALLER" | grep -vE '^[0-9]+:#' \
        | grep -v 'STAGING_ROOT' | grep -v 'echo' || true)"
check "no unprefixed /etc write path in installer" test -z "$leak"
if [ -n "$leak" ]; then echo "$leak"; fi

echo "== summary =="
if [ "$fail" -eq 0 ]; then
    echo "ALL INSTALLER STAGING TESTS PASSED"
else
    echo "INSTALLER STAGING TESTS FAILED"
fi
exit "$fail"

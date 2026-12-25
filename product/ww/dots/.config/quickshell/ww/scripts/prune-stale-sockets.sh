#!/usr/bin/env bash
# prune-stale-sockets.sh — remove quickshell IPC dirs left by crashed instances.
# Called at shell startup (Component.onCompleted in shell.qml) so the next
# `ipc call` connects to the live instance instead of spawning a duplicate bar.
#
# Liveness rule: a by-id/<instanceId> dir is kept iff a LIVE by-pid/<pid>
# symlink points at it. Instance IDs are base36(pid)+base36(launchTime) —
# never equal to a pid — so the check must resolve each symlink's target
# (readlink), not compare the id against the pid list. The previous version
# compared names and grepped symlink contents, which matched nothing, so it
# deleted the CURRENT instance's own by-id dir ~1s after every launch and
# broke `qs -c ii ipc ...` until the next restart. (2026-09-19)
set -u
XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
QS="$XDG_RUNTIME_DIR/quickshell"
BP="$QS/by-pid"; BI="$QS/by-id"
[ -d "$BP" ] || exit 0

# Drop by-pid symlinks whose pid is dead. Dangling links included:
# test -L, not -e (-e is false for a dangling symlink, which is exactly
# what a crashed instance leaves behind).
for l in "$BP"/*; do
  [ -L "$l" ] || continue
  pid="$(basename "$l")"
  kill -0 "$pid" 2>/dev/null || rm -f "$l"
done

# Remove by-id dirs not referenced by any live by-pid symlink.
[ -d "$BI" ] || exit 0
for d in "$BI"/*; do
  [ -d "$d" ] || continue
  id="$(basename "$d")"
  keep=0
  for l in "$BP"/*; do
    [ -L "$l" ] || continue
    pid="$(basename "$l")"
    kill -0 "$pid" 2>/dev/null || continue
    [ "$(basename "$(readlink "$l")")" = "$id" ] && { keep=1; break; }
  done
  [ "$keep" -eq 1 ] || rm -rf "$d"
done
exit 0

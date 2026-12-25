#!/usr/bin/env bash
# monitor-role.sh — resolve role names → real outputs (the universal contract).
#
# THE THREE ROLES (Pens-wide doctrine, see dots/.config/hypr/monitors.lua):
#   leftHorizontalMonitor — landscape working screen
#   rightVerticalMonitor  — portrait agent-lane surface
#   agentMonitor          — the agent's own virtual desktop (Xvnc :99 today)
#
# Usage:
#   monitor-role.sh leftHorizontalMonitor   # → DP-1
#   monitor-role.sh rightVerticalMonitor    # → DP-2
#   monitor-role.sh agentMonitor            # → :99
#   monitor-role.sh roles                   # list all mappings
#
# Resolution order: env override (ROLE_<NAME>) → ~/.config/hypr/roles.env →
# hardcoded Today-mapping (kept in sync with monitors.lua).
set -u

ROLES_ENV="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/roles.env"

get_role() {
  local role="$1"
  # 1. env override: LEFTHORIZONTALMONITOR=DP-2 etc (uppercased, non-alnum stripped)
  local envvar
  envvar=$(echo "$role" | tr '[:lower:]' '[:upper:]' | tr -cd 'A-Z')
  local v="ROLE_${envvar}"
  if [ -n "${!v:-}" ]; then echo "${!v}"; return 0; fi
  # 2. roles.env (KEY=VALUE, key = uppercased role)
  if [ -f "$ROLES_ENV" ]; then
    local val
    val=$(grep -E "^${envvar}=" "$ROLES_ENV" | cut -d= -f2-)
    [ -n "$val" ] && { echo "$val"; return 0; }
  fi
  # 3. Today-mapping (fallback; keep synced with monitors.lua)
  case "$role" in
    leftHorizontalMonitor) echo "DP-1" ;;
    rightVerticalMonitor)  echo "DP-2" ;;
    agentMonitor)          echo ":99" ;;
    *) echo "unknown role: $role (known: leftHorizontalMonitor rightVerticalMonitor agentMonitor)" >&2; return 2 ;;
  esac
}

case "${1:-}" in
  roles|list|"")
    echo "leftHorizontalMonitor=$(get_role leftHorizontalMonitor)"
    echo "rightVerticalMonitor=$(get_role rightVerticalMonitor)"
    echo "agentMonitor=$(get_role agentMonitor)"
    ;;
  *)
    get_role "$1"
    ;;
esac
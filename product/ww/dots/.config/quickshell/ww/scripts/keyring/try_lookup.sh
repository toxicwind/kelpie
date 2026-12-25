#!/usr/bin/env bash

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if ! "${SCRIPT_DIR}/is_unlocked.sh" >/dev/null 2>&1; then
    echo 'locked'
    exit 2
fi

data=$(secret-tool lookup 'application' 'illogical-impulse' 2>/dev/null)
if [[ -z "$data" ]]; then
    echo 'not found'
    exit 1
fi
echo "$data"

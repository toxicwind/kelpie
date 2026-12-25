#!/bin/bash
# Contract test for the find→grimoire shim.
set -u
SHIM=${SHIM:-/home/toxic/.local/bin/find}
ROOT=$(mktemp -d); trap "rm -rf $ROOT" EXIT
cd "$ROOT" || exit 2
mkdir -p sub/deep other
: > a.ts; : > b.txt; : > sub/c.ts; : > sub/deep/d.md; : > other/e.txt
pass=0; fail=0
chk(){ local n=$1 want=$2; shift 2; local got; got=$("$@" 2>/dev/null); if [ "$got" = "$want" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $n"; echo "  want: $want"; echo "  got : $got"; fi; }
chk name-glob "./a.ts"            "$SHIM" . -name a.ts
chk name-deep "./sub/c.ts"      "$SHIM" . -name c.ts
chk type-f "1"                  bash -c "$SHIM . -name *.ts -type f | wc -l"
chk maxdepth "1"                bash -c "$SHIM . -name *.ts -maxdepth 1 | wc -l"
chk print-ignored "./a.ts"      "$SHIM" . -name a.ts -print
chk no-path "./a.ts"            bash -c "cd $ROOT && $SHIM -name a.ts"
chk exec-refused "2"            bash -c "$SHIM . -name *.ts -exec echo {} \; >/dev/null 2>&1; echo \$?"
echo "pass=$pass fail=$fail"; [ "$fail" = 0 ]

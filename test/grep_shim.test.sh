#!/bin/bash
# Contract test for the grep→ugrep shim.
#
# Goal is NOT GNU byte-parity. The goal is: the shim behaves the way an agent
# reading `grep --help` expects, first try, no surprises — and is stricter than
# GNU about noise (no stderr warnings on real searches).
#
# Oracle: GNU grep with -a (so NUL-bearing fixtures stay text), normalised
# (`./a` == `a`, order-insensitive). The shim must match that and keep stderr
# empty. Anything the shim cannot match is a shim bug, not an exemption.
set -u
SHIM=${SHIM:-/home/toxic/.local/bin/grep}
REAL=${REAL:-/usr/bin/grep}
ROOT=$(mktemp -d)
trap 'rm -rf "$ROOT"' EXIT
cd "$ROOT" || exit 2

mkdir -p "dir with space" sub/deep node_modules/pkg .hidden
printf 'alpha beta\nsecond line\n' > a.ts
printf 'alpha only\n' > b.txt
printf 'alpha\nno trailing newline' > c.ts
printf 'alpha\r\ncrlf line\r\n' > crlf.ts
printf 'alpha\0binary\n' > bin.ts
printf 'alpha hidden\n' > .hidden/h.ts
printf 'alpha space\n' > "dir with space/d e.ts"
printf 'alpha deep\n' > sub/deep/f.ts
printf 'alpha nm\n' > node_modules/pkg/g.ts
printf 'alpha md\n' > d.md
printf -- '-dash alpha\n' > ./-dash.ts
ln -s a.ts link.ts
: > empty.ts

pass=0; fail=0
norm() { tr -d '\000' | sed -e 's|^\./||' | LC_ALL=C sort; }

# run <name> [args...] — oracle is GNU grep, shim must agree, stderr empty
run() {
  local name=$1; shift
  printf 'RUN %-18s %s\n' "$name" "$*" >&2
  "$REAL" -a "$@" >/tmp/ro 2>/tmp/re; local rc=$?
  GREP_SHIM_STRICT=1 "$SHIM" -a "$@" >/tmp/so 2>/tmp/se; local sc=$?
  norm </tmp/ro >/tmp/ron; norm </tmp/so >/tmp/son
  local err; err=$(cat /tmp/se)
  if [ "$rc" != "$sc" ]; then fail=$((fail+1)); echo "FAIL $name exit want=$rc got=$sc"; return; fi
  if [ -n "$err" ]; then fail=$((fail+1)); echo "FAIL $name stderr: $err"; return; fi
  if ! cmp -s /tmp/ron /tmp/son; then
    fail=$((fail+1)); echo "FAIL $name stdout"; diff /tmp/ron /tmp/son | head -6 | sed 's/^/    /'; return
  fi
  pass=$((pass+1))
}

# runshim <name> <want-exit> <expected-stdout> [args...] — shim-only contract,
# for cases where the shim is deliberately better than GNU (directory operand).
runshim() {
  local name=$1 want=$2 out=$3; shift 3
  printf 'RUN %-18s %s\n' "$name" "$*" >&2
  "$SHIM" "$@" >/tmp/o 2>/tmp/e; local rc=$?
  local err; err=$(cat /tmp/e)
  norm </tmp/o >/tmp/os; norm <"$out" >/tmp/es
  [ "$rc" != "$want" ] && { fail=$((fail+1)); echo "FAIL $name exit want=$want got=$rc"; return; }
  [ -n "$err" ] && { fail=$((fail+1)); echo "FAIL $name stderr: $err"; return; }
  cmp -s /tmp/os /tmp/es || { fail=$((fail+1)); echo "FAIL $name stdout"; diff /tmp/es /tmp/os | head -6 | sed 's/^/    /'; return; }
  pass=$((pass+1))
}

run recursive -rl alpha .
run recursive-dot -rl alpha ./
run include-ts -rl --include='*.ts' alpha .
run include-space -rl --include '*.ts' alpha .
run include-md -rl --include='*.md' alpha .
run include-two -rl --include='*.ts' --include='*.md' alpha .
run include-star -rl --include='*' alpha .
run include-doublestar -rl --include='**' alpha .
run include-question -rl --include='?.ts' alpha .
run include-class -rl --include='[ab].ts' alpha .
run exclude-ts -rl --exclude='*.ts' alpha .
run exclude-space -rl --exclude '*.ts' alpha .
run exclude-dir-eq -rl --exclude-dir=node_modules alpha .
run exclude-dir-space -rl --exclude-dir node_modules alpha .
run include-exclude-star -rl --include='*.ts' --exclude='*' alpha .
printf '.hidden/h.ts\n' > /tmp/exp_hidden
runshim hidden-explicit 0 /tmp/exp_hidden -l alpha .hidden
run symlink -rl alpha link.ts
run line-number -n alpha a.ts
run no-filename -l alpha a.ts
run with-filename -H alpha a.ts
run count -c alpha a.ts
run files-without-match -L alpha a.ts
run only-matching -o alpha a.ts
run invert -v alpha a.ts
run ignore-case -i ALPHA a.ts
run word -w alpha a.ts
run max-count -m1 alpha a.ts
run after -A1 alpha a.ts
run before -B1 alpha a.ts
run context -C1 alpha a.ts
run color-never --color=never alpha a.ts
run null -Z alpha a.ts
run text-binary -a alpha bin.ts
run directories-skip -d skip alpha .
run directories-recurse -d recurse alpha .
run bre -n 'alpha\|second' a.ts
run ere -nE 'alpha|second' a.ts
run fixed -nF alpha a.ts
run perl -nP '\alpha' a.ts
run basic -nG 'alpha\|second' a.ts
run dashdash -- -dash ./-dash.ts
run e-dash -e '-dash' ./-dash.ts
run e-repeat -n -e alpha -e second a.ts
run empty-pattern -m1 '' a.ts
run two-files -n alpha a.ts b.txt
run no-match alpha empty.ts
run quiet -q alpha a.ts

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
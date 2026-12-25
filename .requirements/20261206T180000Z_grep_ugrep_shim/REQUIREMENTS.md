# REQUIREMENTS — grep→ugrep shim (kelpie)

## As Is

`/home/toxic/.local/bin/grep` is a 2878-byte POSIX sh shim that execs `ugrep`
with three GNU defaults: `--grep` (compat parsing/messages), `-G` (BRE, grep's
default) unless the caller passed `-E/-F/-P/-G`, and `--hidden` for recursive
searches. No arg rewriting: globs reach ugrep verbatim. `GREP_SHIM_UGREP`,
`GREP_SHIM_NO_COMPAT`, `GREP_SHIM_STRICT` are honoured; no ugrep → falls back to
`/usr/bin/grep`. Source lives only in `~/.local/bin`; no tests exist.

Known-good behaviours observed by hand: `--include='*.ts'`, `--exclude-dir=`,
space patterns, `--` operands, `-e '-dash'`.

## To Be

The shim is a drop-in for GNU grep 3.x on this host for the option surface
scripts actually use, verified by a differential test against `/usr/bin/grep`
(GNU grep 3.12). Where ugrep's output ordering is unspecified, the test sorts
before comparing; where GNU writes binary-file notices to stderr, the test
passes `-a` so both sides emit text. Divergences that are ugrep's documented
behaviour and not grep's are bugs to fix in the shim, not test exemptions.

## Requirements

1. Recursive search: `-r`, `-R`, `--recursive`, `--dereference-recursive` search
   a directory tree, include dotfiles, and print `path:line:text` with the
   operand's own spelling (`./` kept when the operand is `.`).
3. Include/exclude: `--include=G`, `--exclude=G`, `--exclude-dir=G` (both `=`
   and space forms) filter by glob; `**`, `*`, `?`, `[...]` work; excludes win
   over includes.
4. Matchers: default BRE; `-E`, `-F`, `-P`, `-G` select ERE, fixed, PCRE, BRE.
5. Patterns: `-e P` repeatable, `--` ends options, a pattern starting with `-`
   is taken literally after `-e`.
3. Output modes: `-n`, `-H`, `-h`, `-b`, `-c`, `-l`, `-L`, `-o`, `-q`, `-s`,
   `-v`, `-i`, `-w`, `-x`, `-m N`, `-A N`, `-B N`, `-C N`, `--color=never`.
4. Exit status: 0 match, 1 no match, 2 error; `-q` exits 0 on match.
5. Env: `GREP_SHIM_NO_COMPAT=1` forwards without `--grep`; no ugrep on PATH →
   exec `/usr/bin/grep`.

## Acceptance Criteria

- Every case in `test/grep_shim.test.sh` passes (shim output == GNU output after
  the documented sort/`-a` normalisation, exit codes equal).
- The suite runs in < 10 s on a 12-file fixture.
- `GREP_SHIM_NO_COMPAT=1 grep --version` still prints ugrep's version (no
  `--grep`), and with ugrep hidden from PATH the shim prints GNU grep's version.

## Testing Plan

Differential, fixture-based, one assertion per behaviour:
fixture: `a.ts`, `b.txt`, `c.ts` (no trailing NL), `crlf.ts`, `bin.ts` (NUL),
`.hidden/h.ts`, `dir with space/d e.ts`, `sub/deep/f.ts`,
`node_modules/pkg/g.ts`, `d.md`, `-dash.ts`, `link.ts`→`a.ts`, `empty.ts`.
Cases: the 40 option combinations (recursive, include/exclude, matchers,
output modes, context, exit codes). Compare sorted stdout + exit code.

## Implementation Plan

1. `test/grep_shim.test.sh` with all cases → run → record failures (TDD red).
2. Patch the shim only where a case fails and the cause is the shim's
   translation, re-run that case (green), continue.
3. Full suite green, then `bin/grep` source copy committed beside the test.
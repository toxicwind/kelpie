# REQUIREMENTS — fuzzy matcher matrix

## As Is
The find/grep shims fall back to grimoire `--fuzzy`, but the matcher behind it is
unverified: many fuzzy families exist (edit distance, Damerau, Jaro-Winkler,
dice/bigram, trigram, Soundex) and they disagree on typos.

## To Be
A test that runs each family against the real failure case and records which
families match, so the shim's fallback is chosen by evidence.

## Case
query `verb` must match the typo `VEBS` (and `VERBS`), must not match `verbose`.

## Acceptance
- `kelpie/test/fuzzy_matcher.test.ts` prints a pass/fail matrix and exits 0 only
  when at least one family passes.
- Each family is implemented in the test, not imported.
- The family the shim uses (grimoire `--fuzzy`) is identified in the output.
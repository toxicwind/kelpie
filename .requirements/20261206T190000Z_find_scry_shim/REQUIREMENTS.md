# REQUIREMENTS — find→grimoire shim (kelpie)

## As Is
`find` is GNU find. `grimoire find <needle>` is a name-substring/fuzzy search with
`--root`, `--limit`, `--format json`, `--scope`, `--fuzzy`, `--no-index`. No shim exists.

## To Be
`find` behaves like the find scripts expect for the common subset: a starting path,
`-name GLOB`, `-type f|d`, `-maxdepth N`, `-print`, and no-op `-o` grouping is out of
scope and says so. Unsupported flags fail loudly with the reason, never silently wrong.

## Requirements
1. `find <path> -name GLOB` → matching paths under path, one per line.
2. `find <path> -type f|d` filters by file type.
3. `-maxdepth N` limits depth; deeper matches are dropped.
4. `-print` is accepted and ignored (default action).
5. No path → current directory.
6. Unsupported flag → exit 2 with the flag named.
7. `-exec`/`-delete` are refused (destructive) with exit 2.

## Acceptance
- Each requirement has a test in test/find_shim.test.sh that passes.
- No stderr noise on success.

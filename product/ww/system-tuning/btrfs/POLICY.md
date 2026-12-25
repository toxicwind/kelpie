# Btrfs space policy — yote (/@ on /dev/nvme1n1p2, 928G)

Derived from the 2026-09-21 anomaly hunt (98% -> 68%, 24G -> 295G free).
This is policy, not a runbook: destructive steps need the Architect's explicit
word each time; the rules below are what "normal" looks like.

## Standing rules

1. **Quotas stay enabled.** `btrfs quota enable /` (done 2026-09-21).
   Per-snapshot exclusive bytes are the only honest way to size a
   snapshot delete. `btrfs qgroup show -pcre /` before any big delete.
2. **No balance while device-unallocated < 1 GiB.** A `-dusage` balance
   must allocate target chunks; with ~1 MiB unallocated it cannot start.
   Correct order: delete -> verify unallocated grew -> then balance
   (`-dusage=30 -musage=30`). Never balance at ~1 MiB unallocated.
3. **Snapshot hygiene.** snapper `NUMBER_LIMIT=50` prunes pacman pairs
   automatically. Ancient one-off snapshots (like 911, 2026-07-05,
   pre-firewalld-tailscale) pin COW-diverged extents — review any snapshot
   older than ~30 days with `btrfs qgroup show -pcre /` exclusive bytes
   and delete with approval. 2026-09-21 correction: quotas were enabled
   only AFTER the big deletes, so 911's exclusive bytes were never
   measured with qgroup accounting. The old "~263 GiB pinned" figure was
   an aggregate `df` delta between two observation points, not
   snapshot-exclusive accounting — do not cite it as 911's size. (Its
   referenced-bytes upper bound from `du -x -s` was 455.7 GiB, which
   includes extents shared with the live fs and is equally not the
   exclusive size.)
4. **Pacman cache is snapshot-pinned.** /var/cache lives inside @, so
   every snapper snapshot of root pins the cache as it was. `paccache`
   only frees device space once the pinning snapshots are gone.
   Cadence: `paccache -r -k1` after big upgrades; `-k0` only with approval.
5. **df is not the whole truth.** `df` Avail counts free space inside
   allocated chunks; device-unallocated is the real headroom for new
   chunks. Watch `btrfs filesystem usage /` (Data/Metadata/Unallocated),
   not just `df`.
6. **Metadata DUP pool.** 26 GiB metadata pool; bulk snapshot deletes
   burn metadata — space big deletes apart so the cleaner can reclaim.

## What was done 2026-09-21 (all approved, all verified)

Observed `df` transitions. These are aggregate filesystem-level numbers,
NOT per-snapshot qgroup accounting — quotas were enabled only after the
deletes, so no snapshot's exclusive bytes were ever measured:

- Start: 928G total, ~894G used, 24G available, 98%.
- `paccache -r -k0`: 2504 packages removed; paccache reported 25.96 GiB
  removed from the live filesystem. Device space was NOT freed at this
  point — /var/cache lives inside @ and the snapper snapshots pinned the
  deleted extents.
- Snapshot 911 (2026-07-05) disappeared after a timed-out delete:
  df then showed 631G used / 276G available / 70%.
- `snapper delete 1325 1326 1327 1328` (2026-09-20 pacman pairs):
  df then showed 608G used / 295G available / 68%.
- `btrfs quota enable /` + rescan completed afterwards for ongoing
  measurement.

The ~263 GiB delta between the 894G and 631G observations bundles
paccache's 25.96 GiB (released only when the pinning extents died) with
911's exclusive extents; the split is unknown. Likewise the 631G -> 608G
delta bundles the 1325-1328 deletes with delayed cleaner work from 911.
Cite the transitions, not per-snapshot sizes.

## Never without evidence + approval

Deleting snapshots beyond the hygiene rule, deleting repos/WIP/backups/
models, or any balance. Ownership/provenance must be verified first.

# Kernel anomaly hunt — 2026-09-21 (coordinator: warden)

Ground facts (parent agent, verified live on yote 2026-09-21):
- Kernel 7.2.6-1-cachyos-bore, BORE scheduler, Ryzen 7 8700F 16T, 62GB RAM, NVIDIA 615.71.09, RTX 3090
- vm.swappiness = 150 at runtime; configs: 99-znver4-llm.conf=10, 99-zswap-vm.conf=60, 70-cachyos-settings.conf=100
- vm.dirty_ratio = 10 at runtime; 99-znver4-llm.conf says 15
- zswap.enabled=1 on cmdline, /sys/module/zswap/parameters/enabled = N; zram0 62.4GB (19.9GB used), nvme0n1p4 138.3GB swap unused
- nvidia-persistenced.service failed since 2026-09-20 21:39:11 MDT
- / btrfs ~98.7% full (891.4 GiB used / 24.3 avail); device alloc 927.42 GiB, unallocated 1.05 MiB; /home/toxic = 742 GB
- 2026-09-21 11:21:54 MDT: ffs page allocation failure order:0, GFP_KERNEL|__GFP_HIGH|__GFP_ZERO|__GFP_COMP|__GFP_NOMEMALLOC, cgroup user@1000.service
- /proc/vmstat: pswpout 11714700, pswpin 3975747 (~47GB out / 16GB in at 4KiB)

## Lane reports

## LANE 1 — swappiness provenance (swapfox 🦊)

**VERDICT: writer found — one udev rule explains BOTH anomalies.** 🎯

**The writer:** `/usr/lib/udev/rules.d/30-zram.rules`, owned by package `cachyos-settings 1:1.4.0-1` (`pacman -Qo` verified), file mtime Aug 9 15:48.

**Exact rule text** (line 13):
```
ACTION=="change", KERNEL=="zram0", ATTR{initstate}=="1", SYSCTL{vm.swappiness}="150", \
    RUN+="/bin/sh -c 'echo N > /sys/module/zswap/parameters/enabled'"
```
with the header comment explaining the distro's intent:
```
# When used with ZRAM, it is better to prefer page out only anonymous pages,
# because it ensures that they do not go out of memory, but will be just
# compressed. ... This is the reason why it is recommended to use high values from 100 to keep
# the page cache as hermetic as possible...
#
# Also it's better to disable Zswap, as this may prevent ZRAM from working
# properly or keeping a proper count of compressed pages via zramctl.
```

**Timeline on the current boot (2026-09-20):**
- 21:39:02 MDT — boot (kernel cutover).
- boot — systemd-sysctl applies sysctl.d: `sysctl --system --dry-run` confirms lexical order ends with 99-zswap-vm.conf → **swappiness=60, dirty_ratio=10** (see correction below).
- 21:39:09 MDT — `systemd-zram-setup@zram0.service` active (exited); zram0 initialized, `USEC_INITIALIZED=7574626` (~7.5s after boot).
- udev processes the zram0 "change" event with `ATTR{initstate}=="1"` → fires the rule → **SYSCTL writes 150 to /proc/sys/vm/swappiness** and **RUN+ writes N to /sys/module/zswap/parameters/enabled**.
- Live now: `cat /proc/sys/vm/swappiness` → **150**; `cat /sys/module/zswap/parameters/enabled` → **N** (despite `zswap.enabled=1` on cmdline + CONFIG_ZSWAP_DEFAULT_ON=y).

Proof the rule fired this boot: /proc sysctls reset at every boot, and config application yields 60 (dry-run verified), so 150 present now can only be a post-boot write; the only writer found system-wide is this rule, and zram0 (initstate=1, /dev/zram0 live, swap active) provides its trigger.

**Correction — dirty_ratio=10 is NOT anomalous (warden lead, verified):**
"99-zswap-vm.conf" sorts lexically AFTER "99-znver4-llm.conf" ('s'=0x73 > 'n'=0x6e at position 4 of "zn"/"zs"). So the winner is:
- 99-znver4-llm.conf (2026-07-26, hand-rolled): swappiness=10, dirty_ratio=15, dirty_background_ratio=5
- 99-zswap-vm.conf (2026-07-27, hand-rolled, "zswap optimization for NVMe + 62GB RAM + Zen 4"): swappiness=60, dirty_ratio=10, dirty_background_ratio=5 ← wins
- /usr/lib/sysctl.d/70-cachyos-settings.conf: swappiness=100 (loses to /etc)
Expected post-boot: swappiness=60, dirty_ratio=10. Live dirty_ratio=10 ✓ matches. Only swappiness=150 is unexplained → explained by the udev rule.

**Also verified explained (not anomalous):** dirty_background_ratio=5 — present in both /etc files. The 'swappiness|zswap' hits in /usr/local/bin/prometheus are embedded binary strings (cgroup memory metric names), not writers. No writers in /etc/systemd/system, user units, /etc/udev/rules.d, /usr/local/bin, cron, or /home/toxic.

**Root conflict:** distro default (cachyos-settings) assumes "zram XOR zswap" and silently overrides the Architect's deliberate hand-rolled dual setup (zswap via 99-zswap-vm.conf + zram swap device both active).

**Proposed durable fix (NOT applied — proposing only):**
- Mask the vendor rule with an override in /etc/udev/rules.d (e.g. `/etc/udev/rules.d/30-zram.rules` empty file, or a later-sorting rule re-asserting the tuned values). /etc/udev/rules.d takes precedence over /usr/lib/udev/rules.d, survives package upgrades (unlike editing the /usr file, which cachyos-settings updates will clobber).
- Override should re-assert `SYSCTL{vm.swappiness}="60"` and, if zswap dual-mode is wanted, `RUN+="/bin/sh -c 'echo Y > /sys/module/zswap/parameters/enabled'"` — though note zswap init post-boot is less clean than cmdline-on; the cleaner fix is killing the N-write and letting zswap stay on from cmdline.
- Caveat for the oracle: swappiness=150-with-zram is a defensible design (the rule's comment is technically sound for pure-zram setups); the bug is that it silently tramples the Architect's explicit zswap+60 tuning. Fix direction (mask rule vs. adopt 150) is a judgment call — recommend debate-decision if the Architect wants both designs weighed.

## WARDEN — code-level research (torvalds/linux master vs running kernel)

Exact running-kernel source provenance:
- Running kernel 7.2.6-1-cachyos-bore is the official CachyOS binary package (pacman-installed; local /home/toxic/cachyos-kernel PKGBUILD clone is at 7.1.5, 23 commits behind origin/master).
- Exact source: https://github.com/CachyOS/linux/releases/download/cachyos-7.2.6-1/cachyos-7.2.6-1.tar.gz (release tag `cachyos-7.2.6-1`, 265,778,671 bytes, signed .asc present). NOT yet downloaded/diffed — yote disk is 98.7% full, cell download is 265MB; queued as next experiment.
- Exact build config captured: /proc/config.gz on yote shows CONFIG_SCHED_BORE=y, CONFIG_ZSWAP=y (built-in, not module), CONFIG_ZSWAP_DEFAULT_ON=y, CONFIG_ZSWAP_SHRINKER_DEFAULT_ON=y, CONFIG_LRU_GEN=y, CONFIG_LRU_GEN_ENABLED=y, CONFIG_LRU_GEN_WALKS_MMU=y.
- BTF present at /sys/kernel/btf/vmlinux; bpftrace + bpftool installed on yote — live tracing of reclaim paths is possible (bounded experiments only).

swappiness=150 semantics, from actual upstream mm/vmscan.c + mm/internal.h (torvalds/master, fetched 2026-09-21):
- mm/internal.h: `#define MIN_SWAPPINESS 0`, `#define MAX_SWAPPINESS 200`, `#define SWAPPINESS_ANON_ONLY (MAX_SWAPPINESS + 1)` (=201, proactive-reclaim only).
- Sysctl registration (vmscan.c vmscan_sysctl_table): proc_dointvec_minmax, extra1=SYSCTL_ZERO, extra2=SYSCTL_TWO_HUNDRED → 150 is a LEGAL value, range 0..200.
- Classic path get_scan_count() → calculate_pressure_balance(): comment "With swappiness at 100, anon and file have equal IO cost." At 150: ap = 150*(total_cost+1)/(anon_cost+1), fp = (200-150)=50*(total_cost+1)/(file_cost+1) → anon scan pressure weighted 3:1 over file at equal refault costs. Meaning: kernel strongly prefers swapping anon pages out over dropping file cache.
- MGLRU path (this kernel has LRU_GEN enabled): get_type_to_scan() — swappiness>=200 → anon only; <=1 → file only; at 150 → read_ctrl_pos(anon, weight 150) vs read_ctrl_pos(file, weight 200-150=50), PID-controller comparison → anon strongly favored.
- Coherence check with live counters: pswpout 11,714,741 pages (~44.7 GiB at 4KiB) → zram0 62.4GB device, 19.9GB used. A 150 swappiness + zram setup is a coherent "swap anon to compressed zram, keep file cache hot" tuning for an LLM workstation. This does NOT identify the writer — only that the value is deliberate-looking, not random.

CORRECTION to earlier ground facts: vm.dirty_ratio=10 is EXPLAINED BY CONFIG, not anomalous. /etc/sysctl.d/99-zswap-vm.conf (2026-07-27) sets vm.dirty_ratio=10 and sorts lexically after 99-znver4-llm.conf ('s' > 'n' at position 4). Expected post-boot values: swappiness=60, dirty_ratio=10. Only swappiness=150 (live) vs 60 (expected) remains unexplained. Same-writer hypothesis for zswap: CONFIG_ZSWAP_DEFAULT_ON=y + cmdline zswap.enabled=1 both say Y, live reads N → second post-boot write with no config source; may share a writer with swappiness=150. Both handed to swapfox lane.

Live MGLRU/reclaim state (yote, 2026-09-21): /sys/kernel/mm/lru_gen/enabled=0x0007, min_ttl_ms=100; pgscan_kswapd=308,042,829 pgsteal_kswapd=303,153,395 (heavy kswapd history); pgscan_anon=18,308,606 vs pgscan_file=295,635,210 (file-dominated scan counts over uptime — predates or coexists with the 150 setting; needs per-era attribution, unresolved); pgscan_direct=5,900,585 (direct reclaim present but small vs kswapd).

## LANE 3 — page allocation failure (oomlet 🧊)

**VERDICT: genuine global exhaustion, not memcg, not fragmentation. ffs was the trigger, not the cause. swappiness=150 is contributory via the swap path. Single occurrence, non-fatal by design.**

### The event (journal, verbatim, zero truncation)
`2026-09-21T11:21:54-06:00`:
```
ffs: page allocation failure: order:0, mode:0xc0de0(GFP_KERNEL|__GFP_HIGH|__GFP_ZERO|__GFP_COMP|__GFP_NOMEMALLOC), nodemask=(null),cpuset=user@1000.service,mems_allowed=0
CPU: 3 UID: 1000 PID: 1529519 Comm: ffs Tainted: G O 7.2.6-1-cachyos-bore #1 PREEMPT(full)
```
Full stack (read bottom-up — the allocator is at the top):
```
filemap_read → filemap_get_pages → folio_alloc_noprof            (ffs's page-cache folio, order-0)
 → __alloc_pages_slowpath            [OUTER: Normal zone exhausted]
 → try_to_free_pages → do_try_to_free_pages → shrink_node → shrink_one
 → try_to_shrink_lruvec → evict_folios → shrink_folio_list       (evicting anon → needs swap slot)
 → folio_alloc_swap → cluster_alloc_swap_entry → isolate_lock_cluster
                                                     (per-CPU cluster dry → fresh free cluster pulled)
 → swap_cluster_alloc_table.part.0 → folio_alloc_noprof          (order-0 swap slot table)
 → __alloc_frozen_pages_noprof → __alloc_pages_slowpath [INNER] → warn_alloc
```
Userspace state at the moment: ffs blocked in `sys_read` — ORIG_RAX=0, RDI=8 (fd), RDX=0x200 (512-byte read). Ordinary file-scanning reads.

### What actually failed to allocate
Per torvalds/linux master `mm/swapfile.c` (fetched 2026-09-21, flags match exactly):
```c
/* swap_cluster_alloc_table(): "Allocate swap table for one cluster.
 * Attempt an atomic allocation first, then fallback to sleeping allocation." */
table = swap_table_alloc(__GFP_HIGH | __GFP_NOMEMALLOC | __GFP_NOWARN);  /* silent attempt */
...
table = swap_table_alloc(GFP_KERNEL | __GFP_HIGH | __GFP_NOMEMALLOC);    /* sleep fallback, WARNS */
```
```c
static struct swap_table *swap_table_alloc(gfp_t gfp) {
    ...
    folio = folio_alloc(gfp | __GFP_ZERO, 0);   /* SWP_TABLE_USE_PAGE path */
```
Observed mode `GFP_KERNEL|__GFP_HIGH|__GFP_ZERO|__GFP_COMP|__GFP_NOMEMALLOC` = sleep fallback + `__GFP_ZERO` (from swap_table_alloc) + `__GFP_COMP` (folio wrapper). So: **a single zeroed page holding the 512-slot allocation bitmap for a freshly isolated free swap cluster**, allocated while reclaim was trying to swap out an anon folio. The atomic attempt failed silently (`__GFP_NOWARN`); only the sleep fallback warned.

### Why it failed — the numbers
- **Not fragmentation**: order-0. Normal zone buddy lists were literally all zero: `0*4kB 0*8kB … 0*4096kB = 0kB`.
- **Below watermark**: Normal `free:17048kB < min:64812kB` (low 127528kB, high 190244kB). Total free ~272MB on a 62GB box.
- Box composition at warn time: inactive_file 33.1GB, active_anon 6.6GB, inactive_anon 6.4GB, shmem 5.2GB, slab ~6.4GB, zswap 6.8GB.
- `__GFP_NOMEMALLOC` = may not dip into emergency reserves — and reserves were all Normal had left.
- **Reclaim recursion**: the inner allocation ran inside the outer direct-reclaim (PF_MEMALLOC context), so the recursion guard denied it its own reclaim pass — one shot at the freelist, no reserves, no retry.
- **Non-fatal by design**: table==NULL → cluster returned to the free list → slot alloc fails → that folio simply isn't evicted → reclaim continues with other folios. No OOM: global `oom_kill 0`, no oom-killer invocation in the journal.

### memcg hypothesis: KILLED with numbers
`/sys/fs/cgroup/user.slice/user-1000.slice/`: `memory.max=max`, `memory.current=30972395520` (30.9GB), `memory.peak=54806880256` (54.8GB — the session's high-water mark), `memory.events`: `low 0 high 0 max 0 oom 0 oom_kill 0`. user.slice also `max`. `cpuset=user@1000.service` is task placement, not a limit. The failure was global zone pressure, full stop.

### Recurrence
Exactly **1** occurrence of "page allocation failure" in the journal (single boot since 2026-09-20 21:46 MDT). No repeats. (Caveat: `warn_alloc` is ratelimited; no "callbacks suppressed" lines seen, so no evidence of hidden repeats.) Direct-reclaim stalls are recurrent though: `allocstall_normal=2985`, `compact_fail=17490` vs `compact_success=10838`.

### Connection to swappiness=150: contributory, mechanism-level
- 150 is legal (0..200); lane 1 traced the writer to `30-zram.rules` (cachyos-settings) at zram0 init. At 150 the kernel weights anon scanning ~3:1 over file (classic) / PID-favors anon (MGLRU).
- Live swap churn: `pswpout 11,714,741` pages (~44.7GB) → zram0 (62.4GB dev, 19.9GB used); `pgscan_anon 18,308,606`; session `memory.swap.current` 19.7GB.
- The failure happened **inside the swap allocator** (slot-table alloc during `folio_alloc_swap`). The 150 setting didn't create the exhaustion (33GB file cache + 13GB anon + 54.8GB session peak did), but it routed the pressure through the swap subsystem at maximum volume — the exact machinery that failed. A swappiness=60 box under identical load would more likely have failed (or warned) on a file-reclaim path instead.

### ffs's role
Not the memory hog — the unlucky allocator. 512-byte reads on fd 8 = normal tree-scanning. Its page-cache folio hit the exhausted slowpath and tipped into reclaim. No ffs logs exist (static PIE, 40MB, v0.1.30, stripped; no log files on disk). Which file fd 8 was is unrecoverable post-hoc (PID 1529519 long gone).

### Unresolved (with next experiments)
1. **Micro-cause of the final freelist miss.** At warn time DMA32 still showed ~240MB free (all ≤1MB blocks — fragmented but order-0-plentiful), and Normal's `free:17048kB` vs all-zero buddy lists leaves pcp-accounting questions. Post-hoc snapshot can't resolve the losing race (16 CPUs in concurrent direct reclaim). Next: reproduce pressure and trace live — BTF present at `/sys/kernel/btf/vmlinux`, bpftrace+bpftool installed; probe `mm_page_alloc`/`warn_alloc` + `__rmqueue` return paths during a synthetic pressure run (bounded, no reboot).
2. **Exact sleep-fallback gfp line in the running 7.2.6 build.** Master matches the observed flags; CachyOS source tarball (cachyos-7.2.6-1, 265MB) not yet downloaded — warden queued it; yote disk 98.7% full blocks local fetch, cell fetch possible.
3. **zspages 6.8GB at event time vs zswap `enabled=N`** (same udev rule disabled it at 21:39:09 on 09-20): pre-disable residue or a disable race — lane 2's (zswap/persistenced) question, noted for cross-lane join.

— oomlet 🧊 global exhaustion, swap path, single non-fatal warn

## LANE 4 — btrfs space audit

All commands run read-only on yote via `yote-conn exec` (as toxic, `sudo -n`). Nothing modified, moved, or deleted.

### Live fs numbers (`sudo btrfs fi usage /` / `fi df /` / `balance status /`, 2026-09-21 ~17:45 UTC)
- Device size 927.42 GiB; device allocated **927.42 GiB**; device **unallocated: 1.05 MiB**.
- Used 891.67 GiB; Free (estimated) 23.66 GiB (min 23.66 GiB); df agrees (23.66 GiB).
- Data,single: total 875.40 GiB, used **851.74 GiB (97.3%)**.
- Metadata,DUP: total 26.00 GiB, used **19.96 GiB (76.8%)**.
- System,DUP: total 8 MiB, used 128 KiB.
- Global reserve 512 MiB, used 0. Data ratio 1.00, Metadata ratio 2.00. No balance running.

### Snapshot inventory (`sudo btrfs subvolume list /`, 63 entries)
- Top-level subvolumes: `@` (256), `@home` (257), `@root` (258), `@srv` (259), `@cache` (260), `@tmp` (261), `@log` (262), `var/lib/portables`, `var/lib/machines`, `.snapshots` (265).
- **53 snapshots** under `.snapshots/`: `.snapshots/911/snapshot` (ID 1176, gen 225384, created **2026-07-05 20:17:23 -0600**, per `btrfs subvolume show`) + **52 snapper pacman pre/post pairs** 1325–1376 (IDs 1590–1641, newest 1376 created 2026-09-21 11:29:41 -0600, `pacman -S prometheus-node-exporter` pair). All are snapshots of `@` (rootfs) — `@home` is NOT snapshotted by this config.
- qgroups: `btrfs qgroup show /` → "ERROR: can't list qgroups: quotas not enabled". So per-snapshot **exclusive** bytes cannot be measured today.
- Ancient snapshot 911 referenced bytes (upper bound, includes extents shared with live `@`): `sudo du -x -s /.snapshots/911/snapshot` = **477,830,400 KiB ≈ 455.7 GiB** — i.e. `@` referenced ~456 GiB back on 2026-07-05 vs ~156 GiB of `@` (excl. home) today (`du -x -d1 /` → /var 71.7 GiB + /usr 44.7 GiB + /opt 19.6 GiB + /.cache 14.6 GiB + /root 2.6 GiB). Most of that 456 GiB is shared with the live fs; the *exclusive* (pinned-by-deletion) portion is unknown without quotas.
- snapper retention (`snapper -c root get-config`): NUMBER_LIMIT=50, NUMBER_CLEANUP=yes, FREE_LIMIT=0.2, SPACE_LIMIT=0.5, NUMBER_MIN_AGE=1800. `snapper -c root list` shows 54 rows (53 on-disk subvolume entries) — cleanup timer (enabled) will prune ~4 oldest number-type snapshots on its next run. `snapper-timeline.timer` is disabled: no hourly/daily snapshots, pacman pairs only.

### Largest contributors (live `du -x`, KiB, 1-block=1KiB)
`/home/toxic` (779,021,580 KiB ≈ 743 GiB, `@home`): projects 191,287,600 (182.4 GiB) · pens-scripts 139,816,528 (133.3 GiB) · models 128,668,548 (122.7 GiB) · .cache 78,208,160 (74.6 GiB) · .rustup 26,268,416 (25.1 GiB) · scratch 21,508,860 (20.5 GiB) · .git.bak-20260913 17,316,740 (16.5 GiB) · .local 12,588,228 (12.0 GiB) · cachyos-kernel 10,525,208 (10.0 GiB) · wt-zed-qed 8,519,716 (8.1 GiB) · android-sdk 7,377,468 (7.0 GiB).
`@` rootfs side (~156 GiB excl. home subvols): /var/lib/containerd 27,881,284 (26.6 GiB) · /var/cache/pacman/pkg 27,229,948 (26.0 GiB) · /.cache/huggingface 14,887,048 (14.2 GiB) · /var/lib/docker 8,621,336 (8.2 GiB) · /opt/android-sdk 6,311,484 (6.0 GiB) · /opt/cuda 5,455,296 (5.2 GiB) · /opt/intel 2,886,820 (2.8 GiB) · /var/lib/flatpak 2,805,684 (2.7 GiB) · /var/lib/waydroid 2,316,764 (2.2 GiB) · /var/lib/plocate 2,155,208 (2.1 GiB) · /var/lib/systemd 1,515,208 (1.4 GiB).

### ENOSPC risk assessment
- **Not yet failing**: `journalctl -k --since 2026-09-19 | grep -iE 'enospc|no space left'` → zero hits. Writes are currently succeeding.
- **Data side is the cliff**: device unallocated = **1.05 MiB** → no new data chunk can be allocated. The 23.66 GiB "free" lives entirely *inside already-allocated data chunks* and is genuinely writable (97.3% of 875.40 GiB used). Once data chunks fill to ~100%, writes fail ENOSPC even though `df` would read 0 B — the classic btrfs "df lies" shape. At recent burn (free drifted 24.3→23.7 GiB over the day's snapshot/pacman activity), the fuse is short but not lit.
- **Metadata side**: 6.04 GiB free of 26 GiB (76.8%), DUP profile, no unallocated to grow the chunk pool — headroom is fine for normal churn (snapshot create/delete, file writes) but every *snapshot delete of a huge pinned tree* (e.g. 911) burns metadata in bulk; deleting 911 while metadata is 76.8% full is OK, but batch-deleting dozens of snapshots back-to-back should be spaced so metadata can reclaim.
- **Balance feasibility (analysis only, never run)**: `btrfs balance` needs to allocate target chunks — with unallocated at 1.05 MiB, any `-dusage` data balance **cannot start** until deletions return whole chunks to unallocated. Correct order: (1) delete junk + prune snapshots, (2) enable qgroups to measure reclaimed chunks, (3) *then* balance (e.g. `-dusage=30 -musage=30`) to compact partially-used chunks. Metadata DUP 26 GiB pool: a metadata-only rebalance is feasible today but pointless without data headroom.
- **What the snapshots pin**: all 53 are `@`-side. Deleting `/home/toxic` junk does NOT touch snapshot-pinned bytes; conversely the 52 pacman pairs pin churn in `/usr`, `/var`, `/opt` (pacman cache, containerd/docker layers, huggingface cache).

### Proposed cleanup/balance plan — FOR APPROVAL, not executed
1. `paccache -r -k1` (or `pacman -Sc`): /var/cache/pacman/pkg 26.0 GiB → reclaim ~25 GiB. (Snapshot pairs will keep the pre-transaction copies for the newest pair only — fine.)
2. Delete the ancient `.snapshots/911` (2026-07-05, ~2.5 months old, pre-dates all current WIP): frees its *exclusive* pinned bytes — unknown exact size (quotas off); referenced-bytes upper bound 456 GiB. the Architect's call.
3. Optionally prune `/var/lib/containerd` (26.6 GiB) and `/var/lib/docker` (8.2 GiB) if unused (the Architect's call — check `docker images`/`crictl` first), `/var/lib/plocate` DB (2.1 GiB, regenerable), `/var/lib/systemd` coredumps (1.4 GiB, `coredumpctl` cleanup).
4. `/home/toxic` junk (the Architect's call, none urgent for ENOSPC since @home isn't snapshotted): `.git.bak-20260913` 16.5 GiB, `scratch` 20.5 GiB (review), `.cache` 74.6 GiB (mostly regenerable), `cachyos-kernel` 10.0 GiB.
5. Enable quotas read-path measurement *before* big snapshot deletes: `btrfs quota enable /` (metadata write, one-time), then `btrfs qgroup show -pcre /` to size 911's exclusive bytes — makes step 2 a quantified decision. (Enabling is itself a metadata write; safe at 76.8%.)
6. After deletions: `btrfs balance start -dusage=30 -musage=30 /` (read-only feasibility confirmed by re-running `fi usage` — only valid once unallocated > 1 GiB). Never balance at 1.05 MiB unallocated.
7. Consider long-term: `/.cache/huggingface` (14.2 GiB, root's) and `.snapshots` retention NUMBER_LIMIT 50→30 to slow pacman-pair accumulation.

### Unresolved (with next experiment)
1. **Exclusive pinned bytes per snapshot** (esp. 911) — unknown because quotas are off. Next: `sudo btrfs quota enable /` then `btrfs qgroup show -pcre /` (read-only once enabled; enabling itself is a metadata write → needs the same approval as the cleanup plan).
2. **snapper list (54) vs on-disk (53)**: one config entry without a subvolume, or the grep counted a non-snapshot row. Next: `sudo snapper -c root list` full output diffed against `btrfs subvolume list /` paths.

— btrfseye 👁️ free 23.66 GiB · unallocated 1.05 MiB · 53 snapshots · no ENOSPC yet · data side is the cliff

## ADDENDUM 2026-09-21 — swappiness=150 exact-7.2.6 semantics (parent agent, exa/source lane)

Upgrades the master-based section above to the EXACT running source. Fetched via GitHub API (github skill, custom.github) from gregkh/linux stable mirror at tag v7.2.6 — the same 7.2.6 the CachyOS bore package builds from.

**Exact bounds (include/linux/swap.h @ v7.2.6):**
```c
#define MIN_SWAPPINESS 0
#define MAX_SWAPPINESS 200
/* Just reclaim from anon folios in proactive memory reclaim */
#define SWAPPINESS_ANON_ONLY (MAX_SWAPPINESS + 1)   /* = 201 */
```

**Sysctl registration (mm/vmscan.c @ v7.2.6, vmscan_sysctl_table):** `.proc_handler = proc_dointvec_minmax`, `.extra1 = SYSCTL_ZERO`, `.extra2 = SYSCTL_TWO_HUNDRED` → legal range 0..200.

**Empirical proof on the running 7.2.6-1-cachyos-bore kernel (2026-09-21, via yote-conn + sudo):**
- `sysctl -w vm.swappiness=200` → accepted, `/proc/sys/vm/swappiness` reads 200
- `sysctl -w vm.swappiness=201` → `Invalid argument` (EINVAL), value stays 200
- restored to 150 afterwards. So 150 is mid-range legal, 201 is the first illegal value. SWAPPINESS_ANON_ONLY=201 is therefore UNREACHABLE via the sysctl — it exists only for the proactive memory.reclaim path (memory.reclaim swappiness argument).

**Exact pressure formula (mm/vmscan.c @ v7.2.6, calculate_pressure_balance, called from get_scan_count):**
```c
total_cost = sc->anon_cost + sc->file_cost;
anon_cost = total_cost + sc->anon_cost;
file_cost = total_cost + sc->file_cost;
total_cost = anon_cost + file_cost;

ap = swappiness * (total_cost + 1);
ap /= anon_cost + 1;

fp = (MAX_SWAPPINESS - swappiness) * (total_cost + 1);
fp /= file_cost + 1;

fraction[WORKINGSET_ANON] = ap;
fraction[WORKINGSET_FILE] = fp;
*denominator = ap + fp;
```
In-word: each side's weight = swappiness-share × total, DIVIDED by its own recent refault cost (+1). So at 150 with equal refault costs: anon weight 150, file weight 50 → **75% of scan pressure on anon, 25% on file (3:1)**. At 100: 50/50 ("With swappiness at 100, anon and file have equal IO cost" — source comment). At 60 (the Architect's config intent): 30/70 file-favoring. The refault-cost division means a hot anon working set self-protects: high anon_cost shrinks ap.

get_scan_count then applies `scan = scan * fraction[file] / denominator` per LRU (SCAN_FRACT), with hard overrides: SCAN_FILE when no swap, SCAN_ANON when file_is_tiny, SCAN_EQUAL near-OOM (priority 0), SCAN_FILE in cache_trim_mode.

**MGLRU path (this kernel: CONFIG_LRU_GEN=y, /sys/kernel/mm/lru_gen/enabled=0x0007), get_type_to_scan @ v7.2.6:**
```c
if (swappiness <= MIN_SWAPPINESS + 1)   /* <= 1 */  return LRU_GEN_FILE;
if (swappiness >= MAX_SWAPPINESS)       /* >= 200 */ return LRU_GEN_ANON;
read_ctrl_pos(lruvec, LRU_GEN_ANON, MAX_NR_TIERS, swappiness, &sp);
read_ctrl_pos(lruvec, LRU_GEN_FILE, MAX_NR_TIERS, MAX_SWAPPINESS - swappiness, &pv);
return positive_ctrl_err(&sp, &pv);
```
At 150: anon PID weight 150 vs file weight 50 → anon strongly favored, both still evictable (`for (type = min_type(swappiness); type <= max_type(swappiness); type++)` covers anon+file at 150). kallsyms on the running kernel confirms `get_swappiness` (static), `shrink_lruvec`, `shrink_node`, `do_try_to_free_pages`, `evict_folios` all present — the 7.2.6 layout matches this source.

**CachyOS patch audit (7.2 series, via GitHub API):** 7.2/{misc,sched} only. misc = acpi-call, aufs, handheld, hardened, rt-i915, dkms-clang, nvidia — NO mm/vmscan.c or swap patches. sched = BORE/Cachy scheduler only. → The running kernel's reclaim path is vanilla upstream 7.2.6; the analysis above is exact for it, not approximate.

**Global applicability:** no `*swappiness*` file exists under /sys/fs/cgroup (cgroup v2, MEMCG_V1 disabled) → no per-cgroup override possible; the udev-written 150 governs every cgroup on the box.

**What 150 does on THIS box (mechanism, not just value):** with zram0 (62.4GB, 19.9GB used) as the only active swap, every kswapd/direct-reclaim pass scans anon:file at 3:1 pressure, pushing anonymous pages into compressed zram while shielding the 33GB file cache. Lifetime counters: pswpout 11,772,705 pages (~44.9 GiB), pgscan_anon 18.4M (67% steal efficiency) vs pgscan_file 302.7M. The udev rule's design intent ("prefer page out only anonymous pages... keep the page cache as hermetic as possible") is faithfully implemented by the formula — the anomaly is the SILENT OVERRIDE of the Architect's explicit swappiness=60 + zswap dual-setup tuning, not the value's legality or its mechanics.

## WARDEN — code-level research (torvalds/linux master vs running kernel)

Exact running-kernel source provenance:
- Running kernel 7.2.6-1-cachyos-bore is the official CachyOS binary package (pacman-installed; local /home/toxic/cachyos-kernel PKGBUILD clone is at 7.1.5, 23 commits behind origin/master).
- Exact source: https://github.com/CachyOS/linux/releases/download/cachyos-7.2.6-1/cachyos-7.2.6-1.tar.gz (release tag `cachyos-7.2.6-1`, 265,778,671 bytes, signed .asc present). NOT yet downloaded/diffed — yote disk is 98.7% full, cell download is 265MB; queued as next experiment.
- Exact build config captured: /proc/config.gz on yote shows CONFIG_SCHED_BORE=y, CONFIG_ZSWAP=y (built-in, not module), CONFIG_ZSWAP_DEFAULT_ON=y, CONFIG_ZSWAP_SHRINKER_DEFAULT_ON=y, CONFIG_LRU_GEN=y, CONFIG_LRU_GEN_ENABLED=y, CONFIG_LRU_GEN_WALKS_MMU=y.
- BTF present at /sys/kernel/btf/vmlinux; bpftrace + bpftool installed on yote — live tracing of reclaim paths is possible (bounded experiments only).

swappiness=150 semantics, from actual upstream mm/vmscan.c + mm/internal.h (torvalds/master, fetched 2026-09-21):
- mm/internal.h: `#define MIN_SWAPPINESS 0`, `#define MAX_SWAPPINESS 200`, `#define SWAPPINESS_ANON_ONLY (MAX_SWAPPINESS + 1)` (=201, proactive-reclaim only).
- Sysctl registration (vmscan.c vmscan_sysctl_table): proc_dointvec_minmax, extra1=SYSCTL_ZERO, extra2=SYSCTL_TWO_HUNDRED → 150 is a LEGAL value, range 0..200.
- Classic path get_scan_count() → calculate_pressure_balance(): comment "With swappiness at 100, anon and file have equal IO cost." At 150: ap = 150*(total_cost+1)/(anon_cost+1), fp = (200-150)=50*(total_cost+1)/(file_cost+1) → anon scan pressure weighted 3:1 over file at equal refault costs. Meaning: kernel strongly prefers swapping anon pages out over dropping file cache.
- MGLRU path (this kernel has LRU_GEN enabled): get_type_to_scan() — swappiness>=200 → anon only; <=1 → file only; at 150 → read_ctrl_pos(anon, weight 150) vs read_ctrl_pos(file, weight 200-150=50), PID-controller comparison → anon strongly favored.
- Coherence check with live counters: pswpout 11,714,741 pages (~44.7 GiB at 4KiB) → zram0 62.4GB device, 19.9GB used. A 150 swappiness + zram setup is a coherent "swap anon to compressed zram, keep file cache hot" tuning for an LLM workstation. This does NOT identify the writer — only that the value is deliberate-looking, not random.

CORRECTION to earlier ground facts: vm.dirty_ratio=10 is EXPLAINED BY CONFIG, not anomalous. /etc/sysctl.d/99-zswap-vm.conf (2026-07-27) sets vm.dirty_ratio=10 and sorts lexically after 99-znver4-llm.conf ('s' > 'n' at position 4). Expected post-boot values: swappiness=60, dirty_ratio=10. Only swappiness=150 (live) vs 60 (expected) remains unexplained. Same-writer hypothesis for zswap: CONFIG_ZSWAP_DEFAULT_ON=y + cmdline zswap.enabled=1 both say Y, live reads N → second post-boot write with no config source; may share a writer with swappiness=150. Both handed to swapfox lane.

Live MGLRU/reclaim state (yote, 2026-09-21): /sys/kernel/mm/lru_gen/enabled=0x0007, min_ttl_ms=100; pgscan_kswapd=308,042,829 pgsteal_kswapd=303,153,395 (heavy kswapd history); pgscan_anon=18,308,606 vs pgscan_file=295,635,210 (file-dominated scan counts over uptime — predates or coexists with the 150 setting; needs per-era attribution, unresolved); pgscan_direct=5,900,585 (direct reclaim present but small vs kswapd).

## LANE 2 — zswap / nvidia-persistenced / hardware health (volt ⚡, 2026-09-21)

### (a) zswap: cmdline `zswap.enabled=1` vs live `N` — ROOT CAUSE FOUND

**Verdict: intentional distro policy, not a bug.** CachyOS disables zswap via udev every time zram0 initializes.

Evidence chain (all commands via `~/workspace/bin/yote-conn exec` on yote):

1. Boot config says ON:
   - `$ cat /proc/cmdline` → contains `zswap.enabled=1 zswap.compressor=zstd zswap.max_pool_percent=25 zswap.shrinker_enabled=1 zswap.accept_threshold_percent=90`
   - `$ zcat /proc/config.gz | grep -i zswap` → `CONFIG_ZSWAP=y` (built-in), `CONFIG_ZSWAP_DEFAULT_ON=y`
2. Live state says OFF: `$ cat /sys/module/zswap/parameters/enabled` → `N`; other params (compressor=zstd, max_pool_percent=25, shrinker_enabled=Y, accept_threshold_percent=90) all reflect cmdline — only `enabled` diverges.
3. **zswap was ON at boot** (rules out boot failure): `$ ps -o pid,lstart,cmd -p 255` → `[kworker/R-zswap-shrink]` started `Sun Sep 20 21:39:04` (boot). The shrink workqueue is created only inside `zswap_setup()` (mm/zswap.c), which runs only if `zswap_enabled` is true at the initcall. Therefore a userspace write flipped Y→N after 21:39:04.
4. Kernel source audit (7.1.5 tree at /home/toxic/cachyos-kernel, same lineage): the only in-kernel writers of `zswap_enabled=false` are boot-time failure paths (`zswap_setup()` pool/cache creation failure, both `pr_err`), plus the sysfs store. No runtime auto-disable path exists. modprobe.d clean (`/etc/modprobe.d`, `/usr/lib/modprobe.d` — no zswap options). No script on disk writes the sysfs file (filesystem-wide grep found only kernel selftests).
5. **The writer** (cross-confirmed with swapfox lane 1):
   - `$ cat /usr/lib/udev/rules.d/30-zram.rules` (owned by `cachyos-settings 1:1.4.0-1` per `pacman -Qo`):
     ```
     ACTION=="change", KERNEL=="zram0", ATTR{initstate}=="1", SYSCTL{vm.swappiness}="150", \
         RUN+="/bin/sh -c 'echo N > /sys/module/zswap/parameters/enabled'"
     ```
   - Comment in the rule: "it's better to disable Zswap, as this may prevent ZRAM from working properly or keeping a proper count of compressed pages via zramctl."
   - This single rule explains BOTH anomalies: `vm.swappiness=150` (udev SYSCTL assignment) and zswap `N` (RUN). Fires on every zram0 init via systemd-zram-setup@zram0.service.
   - No override in /etc/udev/rules.d/ (only 51-android-unisoc.rules, 99-toxic-dri-permissions.rules).
6. Live toggle test (diagnostic, state restored): `echo Y | sudo tee /sys/module/zswap/parameters/enabled` → accepted, read back `Y`; restored to `N` afterwards. debugfs counters confirm zero usage this boot (`stored_pages=0`, `pool_total_size=0`).

**Consequence:** `zswap.enabled=1` on the kernel cmdline is dead config — the distro's zram-only policy wins on every boot. Active swap: `/dev/zram0` 62.4G (19.4G used, prio 100), `/dev/nvme0n1p4` 138.3G (0 used, prio 10).

**Proposed durable fix (not applied):** either (1) accept CachyOS policy and remove `zswap.enabled=1` (+ friends) from the kernel cmdline to kill the confusing mismatch, or (2) if the Architect wants zswap alongside zram, mask the rule durably with an empty `/etc/udev/rules.d/30-zram.rules` (takes precedence over /usr/lib; survives package upgrades, unlike editing /usr/lib directly). Note: re-enabling zswap live is reverted to N on the next zram0 re-init.

### (b) nvidia-persistenced.service FAILED since 2026-09-20 21:39:11 MDT — ROOT CAUSE FOUND

**Verdict: boot-order race during the bore-kernel console repair — the service started 7 minutes before the NVIDIA driver created /dev/nvidia*. Daemon and driver are healthy.**

Evidence chain:

1. `$ systemctl status nvidia-persistenced` → `Active: failed (Result: exit-code) since Sun 2026-09-20 21:39:11 MDT`. `$ journalctl -u nvidia-persistenced` → no entries (journal rotated; earliest surviving entries are Sep 21).
2. Unit is NVIDIA's stock sample: `Type=forking`, `ExecStart=/usr/bin/nvidia-persistenced --user nvidia-persistenced`, `ExecStopPost=/bin/rm -rf /var/run/nvidia-persistenced`. No drop-ins. No `After=` ordering — only `Wants=syslog.target`.
3. Reproduced the verbose failure as non-root (toxic): `nvidia-persistenced failed to initialize. Check syslog for more details.` strace shows the exact fatal sequence:
   ```
   [pid 1613218] mkdir("/var/run/nvidia-persistenced", 0755) = -1 EACCES (Permission denied)
   [pid 1613218] access("/var/run/nvidia-persistenced", R_OK|W_OK) = -1 ENOENT
   ```
   syslog: `Failed to create directory /var/run/nvidia-persistenced: Permission denied` → `Unable to access ...: No such file or directory` → `Shutdown`. (This EACCES path is correct per the man page — the rundir must be created as root before `--user` drops privileges; my first run as toxic was an invalid repro, corrected by re-running as root.)
4. **As root the daemon works fine** (proves binary + driver healthy): `sudo /usr/bin/nvidia-persistenced --verbose` → pid 1615810 running, `/run/nvidia-persistenced` created. Killed afterwards; rundir removed; state restored to pre-diagnosis (service still failed, no daemon running, no rundir).
5. **The smoking gun — device nodes postdate the service start:**
   - `$ ls -la /dev/nvidia*` → `/dev/nvidia0`, `/dev/nvidiactl`, `/dev/nvidia-uvm` dated **Sep 20 21:46**, `/dev/nvidia-modeset` 21:47.
   - Service failed at **21:39:11** — 7 minutes before any NVIDIA device node existed.
   - Binary strings: `Failed to query NVIDIA devices. Please ensure that the NVIDIA device files (/dev/nvidia*) exist...` and it enumerates `/dev/nvidia%d` — without devices it cannot initialize → fatal.
6. **Why were devices 7 minutes late?** Timeline reconstruction:
   - 16:04 MDT: `nvidia-utils` upgraded 610.43.03 → 615.71.09 (pacman.log).
   - ~21:38: boot into `linux-cachyos-bore` 7.2.6 — but the bore nvidia driver (`linux-cachyos-bore-nvidia-open`) was not yet installed → no nvidia module → no /dev/nvidia*.
   - 21:39–21:46: the Architect at tty1 fighting the black-screen console (matches `last` output).
   - 21:46:34: `/boot/initramfs-linux-cachyos-bore.img` **rebuilt** (mtime) with the newly installed bore nvidia driver (14 nvidia hits in `lsinitcpio` now).
   - 21:46–21:47: module loaded (manual modprobe per the console-fix record) → /dev/nvidia* created → sddm recovered.
   - So the persistenced failure is collateral damage of that repair boot, not a daemon regression. (nvidia-utils 615.71.09 itself is fine — the daemon runs cleanly as root now.)
7. Driver health: `$ nvidia-smi` → 615.71.09, RTX 3090, 34°C, 47.88W/300W, Persistence-M **Off**, 10434MiB/24576MiB used, 38% util.

**Proposed durable fix (not applied):**
1. Immediate: `systemctl start nvidia-persistenced` (driver is properly installed now; devices exist; daemon verified working as root). Persistence-M is currently Off — the 3090 does LLM work, so the daemon is worth having.
2. Robustness (drop-in `/etc/systemd/system/nvidia-persistenced.service.d/override.conf`): the stock unit has zero ordering. Add `[Service] Restart=on-failure` + `RestartSec=15` (with StartLimitBurst) so a future early-start races self-heal instead of staying failed until someone notices. Optionally `After=`/`Wants=` on the nvidia device, but Restart covers it more simply.

### (c) Hardware health — numbers

**NVMe `/dev/nvme0n1`** (`sudo nvme smart-log`):
- critical_warning: **0** | temperature: **30°C** | available_spare: **100%** (threshold 10%) | percentage_used: **11%**
- data_units_read: 226,108,791 (**115.77 TB**) | data_units_written: 402,253,480 (**205.95 TB**)
- power_on_hours: **15561** (~1.78 yr) | power_cycles: 304 | unsafe_shutdowns: **198** | media_errors: **0** | num_err_log_entries: **0**
- Verdict: healthy; 11% wear at 206 TBW is normal for the age. 198 unsafe shutdowns is elevated but zero media errors.

**sensors:**
- k10temp Tctl (CPU): **66.6°C** (loadavg ~2.5 — warm, fine)
- nvme-pci-0200: Composite **36.9°C**, Sensor 2 **64.8°C** (NAND temp, fine)
- nvme-pci-1000: Composite **29.9°C**
- DIMM (spd5118): **39.5°C / 39.8°C** (high=55°C — fine)
- mt7921 (wifi): 36.0°C | r8169 (eth): 46.5°C

**Thermal zones:** `/sys/class/thermal/thermal_zone*` — absent on this box (AMD desktop, no thermal_zone entries).

**GPU** (`nvidia-smi --query-gpu=temperature.gpu,power.draw,power.limit,clocks.gr,clocks.mem`):
- **34°C, 47.88W / 300.00W, 600 MHz gr, 810 MHz mem** (idle-ish P-state; nvidia-smi full output showed 34C/47W/P5 earlier — consistent)

### Unresolved / next experiments
- (a) Writer fully identified — nothing unresolved. Optional: confirm the udev rule fires by watching `udevadm monitor` across a `swapoff/swapon` of zram0 (would re-trigger the rule; harmless).
- (b) Exact boot-time error string unrecoverable (journal rotated past 21:39:11). Next: after the service is restarted (parent's call), observe one clean reboot to confirm it starts without the drop-in; if a race recurs on normal boots, apply the Restart=on-failure drop-in.
- (c) Nothing unresolved. Optional follow-up: `nvme error-log` was empty (0 entries); unsafe_shutdowns=198 could be reduced by ensuring clean shutdowns, but no action needed.

— volt ⚡

## WARDEN SYNTHESIS — 2026-09-21 ~17:50 UTC (all four lanes closed)

### One-line verdicts
1. **swappiness=150 + zswap=N: SOLVED, one root cause.** `/usr/lib/udev/rules.d/30-zram.rules` (cachyos-settings 1:1.4.0-1) fires on every zram0 init and writes both. Distro zram-only policy silently trampling the Architect's hand-tuned 99-zswap-vm.conf (swappiness=60, zswap on). Verified independently by warden (rule text + `pacman -Qo` + zram0 initstate).
2. **nvidia-persistenced failed: SOLVED, boot-order race.** Service started 21:39:11 MDT 2026-09-20; /dev/nvidia* didn't exist until 21:46–21:47 because the bore nvidia driver was installed mid-repair-boot (initramfs rebuilt 21:46:34). Daemon verified healthy as root; driver healthy (615.71.09, RTX 3090 34°C). Needs `systemctl start` + optional Restart drop-in.
3. **ffs order-0 alloc failure 11:21:54 MDT: SOLVED, genuine exhaustion, non-fatal.** Normal zone buddy lists all zero (free 17MB < min 64MB); failed inside the swap-cluster allocator (`__GFP_NOMEMALLOC` sleep-fallback warn). Single occurrence, no OOM kill, memcg innocent. swappiness=150 contributory via swap path only.
4. **Btrfs: AUDITED, no ENOSPC, data side is the cliff.** 23.66 GiB free / 1.05 MiB unallocated / 53 snapshots / zero ENOSPC in journal. Cleanup plan drafted, NOT executed — needs approval.
5. **Hardware: HEALTHY.** NVMe 30°C, 11% used, 0 media errors; CPU 66.6°C under load; DIMMs 39.5/39.8°C; GPU 34°C 47.9W.

### The unified story (boot timeline, 2026-09-20)
- 21:39:02 — boot into linux-cachyos-bore 7.2.6 (console cutover).
- 21:39:04 — zswap enabled at boot (zswap_setup ran; [kworker/R-zswap-shrink] born). cmdline `zswap.enabled=1` honored.
- 21:39:09 — zram0 initialized → udev rule fires → swappiness 150 written, zswap flipped N. From here: zram-only swap regime, 150-governed reclaim for every cgroup on the box (no per-cgroup override possible; MEMCG_V1 disabled).
- 21:39:11 — nvidia-persistenced starts, finds no /dev/nvidia* (driver not yet installed), fails. Stays failed.
- 21:46–21:47 — bore nvidia driver installed, initramfs rebuilt 21:46:34, module modprobed, /dev/nvidia* appear, sddm recovers. persistenced never retried (no Restart=).
- 2026-09-21 11:21:54 — ffs read triggers direct reclaim on exhausted Normal zone; single non-fatal order-0 warn inside swap-cluster alloc.

### What was NOT anomalous (corrections to initial ground facts)
- vm.dirty_ratio=10: explained by 99-zswap-vm.conf (lexical win over 99-znver4-llm.conf). dirty_background_ratio=5: explained (both files).
- swappiness=150: legal (0..200; 201 EINVAL-tested), exact vanilla-7.2.6 semantics, defensible design for zram-only. The anomaly is the silent override, not the value.
- zswap=N: intentional distro policy, not a failure. cmdline `zswap.enabled=1` is dead config while the rule stands.

### Decisions needed (nothing applied — all lanes audit-only)
1. **zswap policy:** accept CachyOS zram-only (strip `zswap.enabled=1` + friends from cmdline to kill the confusing mismatch) OR mask the rule with empty `/etc/udev/rules.d/30-zram.rules` (survives upgrades) to restore zswap + swappiness=60. Both lanes recommend an oracle debate if the Architect wants the designs weighed.
2. **nvidia-persistenced:** `systemctl start nvidia-persistenced` now (Persistence-M currently Off; 3090 does LLM work) + drop-in `Restart=on-failure`/`RestartSec=15`.
3. **btrfs cleanup plan (approval-gated):** paccache (~25 GiB), delete ancient `.snapshots/911`, verify-then-trim containerd/docker, quota enable + qgroup before big deletes, balance only after unallocated > 1 GiB.

### Open threads / next experiments
- oomlet: 6.8GB zspages observed at event time vs zswap N — needs reconciliation (counter provenance unclear). Live bpftrace during reproduced pressure (BTF present); exact sleep-fallback gfp line in 7.2.6 build (CachyOS tarball not fetched — yote disk 98.7% full).
- btrfseye: per-snapshot exclusive bytes need `btrfs quota enable` (same approval as cleanup plan); snapper list 54 vs on-disk 53 nuance.
- Optional: watch `udevadm monitor` across a zram0 swapoff/swapon to confirm the rule re-fires (harmless).

— warden 🛡️ hunt complete: 4/4 lanes closed, evidence-cited, decisions packaged

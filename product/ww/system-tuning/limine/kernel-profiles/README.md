# kernel-profiles — first-class kernel profiles for limine

The ww shell used to carry a **static** `limine.conf` template that drifted
from the live `/boot/limine.conf`. Hand-editing the live file then broke real
boot entries (2026-09-17: `/CachyOS Main` lost its `cmdline` + initramfs, and a
stray duplicate `cmdline` block landed in the NVreg entry — both repaired).

Profiles fix this structurally: **edit data, not indentation.**

## Layout

- `base.cmdline` — cmdline params shared by every profile
- `profiles/<slug>.profile` — one file per boot entry (shell-sourcable):
  `ENTRY_NAME`, `DIR` (`CachyOS` = under `/+CachyOS`, empty = top level),
  `COMMENT`, `KERNEL_IMAGE`, `UCODE_IMAGE`, `INITRAMFS_IMAGE`,
  `CMDLINE_EXTRA` (appended to base) or `CMDLINE_FULL` (override)
- `order.txt` — boot-menu order
- `global.conf` — `default_entry`, `timeout`, dir name, machine-id
- `../default-limine` — template for `/etc/default/limine` (single
  authoritative `KERNEL_CMDLINE[default]`; see below)

## Workflow

```bash
./detect.sh            # auto-detect installed kernels, map profiles -> files, show running kernel
./render.sh            # print generated limine.conf to stdout
./render.sh --check    # validate structure + require byte-identical match with live /boot/limine.conf
sudo ./render.sh --install   # validate, backup, install atomically, re-enroll config checksum
```

Changing the boot config now means editing a `.profile` file and running
`render.sh --install` — the renderer validates every linux entry (exactly one
`cmdline`, one `kernel_path`, ≥1 `module_path`, and every referenced
kernel/ucode/initramfs file present in `/boot`) and refuses to install a
broken config. The malformed-edit class of bug that broke `/CachyOS Main`
cannot pass validation.

`--check` is strict: `cmp -s` byte-for-byte against `/boot/limine.conf`.
Any drift — even a blank line — fails loudly with a unified diff.

Duplicate `cmdline` blocks are structurally impossible: the renderer emits
exactly one `cmdline:` line per entry via a single `printf` (by
construction), and any newline smuggled inside a profile field is a hard
render error (injection guard). `validate()` additionally asserts
`cmdline`/`kernel_path` appear exactly once per linux entry.

## Config-checksum enrollment (do not skip)

`/etc/default/limine` sets `ENABLE_ENROLL_LIMINE_CONFIG=yes`: the Limine
binary embeds a BLAKE2 checksum of `limine.conf`, and **an edit that is not
re-enrolled will not boot**. `render.sh --install` therefore runs
`limine-enroll-config` after the atomic rename, every time. Never hand-edit
`/boot/limine.conf` without re-enrolling afterwards.

## /etc/default/limine — single authoritative cmdline

This file is **live**, not dormant: it is consumed by `limine-entry-tool`
(`KERNEL_CMDLINE[default]` is applied to kernel entries on every kernel
install/update) and by `limine-common-functions` (enrollment, ESP path).
On 2026-09-18 it carried **two** `KERNEL_CMDLINE[default]` assignments;
bash last-wins meant the effective one was the *short* stock cmdline, so the
next kernel update would have silently regenerated entries *without* the
NVreg/amd_pstate/zswap tuning. Resolved: exactly one assignment — the full
tuned cmdline (matching `../default-limine`, which is the template). The
short duplicate is gone.

## NVIDIA cmdline fixes (2026-09-18, verified live)

- **Removed `nvidia.NVreg_UsePageAttributeTable=1`** from the bore,
  bore-madvise, main-nvreg and backup-server profiles: kernel log
  (2026-09-18 14:51) reports `nvidia: unknown parameter
  'NVreg_UsePageAttributeTable' ignored` — the parameter does not exist in
  driver 610.43.03.
- **Unquoted `nvidia.NVreg_RegistryDwords`**: was
  `nvidia.NVreg_RegistryDwords="OverrideMaxPerf=0x1"`. The kernel cmdline
  does not strip quotes, so the driver received the value *with* literal
  quotes (`/proc/driver/nvidia/params` showed
  `RegistryDwords: "OverrideMaxPerf=0x1"`) and the dword silently never
  applied — `nvidia-smi -q -d CLOCK` read 210MHz / P8 at idle while the
  sibling dwords (`PreserveVideoMemoryAllocations=1`,
  `EnableStreamMemOPs=1`) applied fine. Now
  `nvidia.NVreg_RegistryDwords=OverrideMaxPerf=0x1` (no quotes; no spaces
  in the value, so none are needed).
- **`nvidia.NVreg_TemporaryFilePath=/var/tmp` is honored**: the quotes seen
  in `/proc/driver/nvidia/params` (`TemporaryFilePath: "/var/tmp"`) are the
  driver's display format — the value is `/var/tmp`, not the `/tmp`
  fallback. No change needed.

### Post-boot verification (after the Architect picks the entry at boot)

```bash
cat /proc/cmdline | tr ' ' '\n' | grep -E 'UsePageAttributeTable|RegistryDwords'
# expect: no UsePageAttributeTable line; RegistryDwords=OverrideMaxPerf=0x1 with NO quotes
grep -E 'RegistryDwords|TemporaryFilePath' /proc/driver/nvidia/params
# expect: RegistryDwords: OverrideMaxPerf=0x1 (unquoted); TemporaryFilePath: "/var/tmp"
dmesg | grep -i 'unknown parameter.*NVreg' || echo "no unknown nvidia params"
nvidia-smi -q -d CLOCK | grep -E 'Graphics|Performance State'
# expect: max clocks / P0 at idle — OverrideMaxPerf is now actually applied
```

> **Power caveat:** with `OverrideMaxPerf=0x1` actually applied, idle GPU
> power jumps from ~41W toward max. That is the intended behavior of the
> bore entries (benchmark/LLM tuning), not a regression — but do not copy
> the bore cmdline onto a daily-driver entry unless you want the power bill.

## limine-snapper-sync audit (2026-09-18)

`limine-snapper-sync` warns on every run:
`Your OS entry has no kernel in /boot/limine.conf`. Root cause: the tool
targets the OS entry by `TARGET_OS_NAME` (default: `PRETTY_NAME` =
`CachyOS` from `/etc/os-release`) and expects a top-level `/CachyOS`
entry; our entries live under the `/+CachyOS` *directory*, so the lookup
misses and no `/Snapshots` submenu is synced (none exists in the live
config). Separately it warns `51 Snapper snapshots exceed configured
MAX_SNAPSHOT_ENTRIES=8`. Snapshot boot entries are therefore currently
dormant — left as-is deliberately; wiring the OS-entry targeting back up
would create new boot-menu behavior, intentionally left untouched. Note the tool
self-manages enrollment (`COMMANDS_BEFORE_SAVE=limine-reset-enroll`,
`COMMANDS_AFTER_SAVE=limine-enroll-config`).

## Kernel audit: bore vs server comparison

`audit.py` (stdlib-only python3) snapshots the running kernel's config plus a
~60-90s benchmark suite, so a future boot into another profile can be
compared side-by-side. The tool only observes — it never reboots or edits
config.

```bash
./ui/kernel-profiles-cli.sh audit snapshot        # -> baselines/<uname -r>-<YYYYMMDD>.json
./ui/kernel-profiles-cli.sh audit snapshot bore   # named snapshot instead
./ui/kernel-profiles-cli.sh audit compare <a>.json <b>.json
```

Snapshot contents: `uname -r`, full cmdline, scheduler identity (BORE vs
stock EEVDF — layered: `kernel.sched_bore` sysctl, then dmesg, then the
release string), CPU model/threads, per-CPU governors, every
`/proc/sys/kernel/sched_*` and `/proc/sys/vm/*` tunable, meminfo, NVIDIA
driver version, loadavg, uptime. Benchmarks: socketpair context-switch
latency, fork+exec spawn latency (1000x /bin/true), memcpy bandwidth
(4x 256MB, best of), integer-loop throughput (20M iters), numpy matmul
(skipped gracefully when numpy is absent). `compare` prints config diffs
and benchmark deltas with a better/tie verdict per metric.

Baseline on file: `baselines/7.2.6-1-cachyos-bore-20260921.json` (bore,
2026-09-21). To complete the comparison: boot the server profile, run
`audit snapshot server`, then `audit compare` the two.

## 2026-09-21 anomaly hunt: three live fixes, now tracked (applied live, committed here)

Full evidence: `anomaly-hunt-2026-09-21.md` (4 lanes: swappiness/zswap
provenance, page-alloc failure, btrfs audit, hardware health).

1. **zram udev mask** — `system-tuning/udev/30-zram.rules` (empty file).
   `/usr/lib/udev/rules.d/30-zram.rules` (cachyos-settings) fires on every
   zram0 init and writes `vm.swappiness=150` + `zswap.enabled=N`, silently
   trampling `sysctl/99-zswap-vm.conf` (swappiness=60, zswap on). The
   /etc/ copy takes precedence and survives package upgrades. Installed
   live 2026-09-21 (verified swappiness=60, zswap=Y). Picked up by
   `apply-system-tuning.sh` (udev section).
2. **nvidia-persistenced self-healing** —
   `system-tuning/systemd/nvidia-persistenced.service.d/restart.conf`
   (`Restart=on-failure`, `RestartSec=15`). 2026-09-20 the stock unit
   started 7 min before /dev/nvidia* existed (bore-driver repair boot)
   and stayed failed. Installed live 2026-09-21 (verified active).
   Installed by `apply-system-tuning.sh` (new systemd section 5).
3. **btrfs policy** — `system-tuning/btrfs/POLICY.md` (+
   `btrfs-status.sh`: read-only health report with guarded
   delete/balance). 2026-09-21 the box hit 98% (24G free, 1.05 MiB
   unallocated): paccache -k0 (25.96 GiB removed from the live fs per
   paccache; device space held by snapshot pins), deleted snapshot 911
   (2026-07-05), deleted Sep-20 pacman pairs 1325-1328, quota enabled +
   rescan. Result: 68%, 295G free. Aggregate df went 894G -> 608G used;
   per-snapshot exclusive bytes were never measured (quotas came after
   the deletes), so no per-snapshot size is cited. Policy: quotas stay
   on, no balance under 1 GiB unallocated, snapshot hygiene, pacman cache
   is snapshot-pinned.

`audit.py` v3 snapshots now also cover: sysctl disk-vs-live winners
(lexical attribution), the post-boot writer probe (zram rule masked?),
zswap live-vs-cmdline-vs-config, zram stats, swap layout, MGLRU state,
/proc/vmstat reclaim/swap/compaction counters, buddyinfo fragmentation,
btrfs allocation/qgroup/rescan/balance detail, thermals (hwmon +
nvidia-smi), NVMe SMART (best effort), failed systemd units,
nvidia-persistenced state. Re-run baselines to pick up the new fields:
`./ui/kernel-profiles-cli.sh audit snapshot`. `snapshot --skip-benchmarks`
collects config only (schema/smoke tests).

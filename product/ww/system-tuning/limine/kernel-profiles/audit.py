#!/usr/bin/env python3
"""kernel-profiles/audit.py — snapshot and compare kernel profiles (bore vs server).

Part of the kernel-profiles tree (system-tuning/limine/kernel-profiles/).
The audit tool that makes a bore-vs-server comparison easy: snapshot the
currently-booted kernel now, boot the other profile later, snapshot again,
then `compare` the two JSONs. No reboots, no config edits — observe only.

v2 adds the 2026-09-21 anomaly-hunt collectors: sysctl disk-vs-live
provenance (lexical winner attribution), the post-boot writer probe
(zram udev rule), zswap live-vs-cmdline-vs-config state, zram stats,
swap layout, MGLRU state, btrfs pressure, NVMe SMART (best effort),
failed systemd units, nvidia-persistenced state.

v3 fills the gaps v2 left: /proc/vmstat reclaim/swap/compaction
counters, buddyinfo fragmentation, detailed btrfs
(allocation/qgroup/rescan/balance/device-errors), and thermals
(hwmon + nvidia-smi).

Subcommands:
  snapshot [--out PATH] [--skip-benchmarks] [name]
      capture config + run the benchmark suite (--skip-benchmarks
      collects config only; used for schema/smoke tests)
  compare <a.json> <b.json>      side-by-side table of config + benchmark deltas
  schema                         print the snapshot JSON schema (documentation)

Default snapshot path: baselines/<kernel-release>-<YYYYMMDD>.json
next to this script.

stdlib-only python3. numpy is optional (matmul benchmark is skipped if absent).
The benchmark suite is a one-shot ~60-90s load on the box — not a daemon.
"""
import argparse
import datetime
import gzip
import json
import math
import os
import platform
import re
import socket
import statistics
import subprocess
import sys
import time

TOOL = "kernel-audit"
VERSION = 3
KP_ROOT = os.path.dirname(os.path.abspath(__file__))


def _run(cmd, timeout=15):
    """Run cmd, return (rc, stdout_str). Never raises."""
    try:
        p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                           timeout=timeout, check=False)
        return p.returncode, p.stdout.decode("utf-8", "replace")
    except Exception:
        return -1, ""


def _read(path):
    """Read a file, return stripped str, or None."""
    try:
        with open(path) as f:
            return f.read().strip()
    except Exception:
        return None


def _read_lines(path):
    try:
        with open(path) as f:
            return [l.rstrip("\n") for l in f]
    except Exception:
        return []


# ---------------------------------------------------------------- config ---

def detect_scheduler():
    """BORE vs stock EEVDF/CFS, layered detection. Returns (name, evidence)."""
    rel = platform.uname().release
    # 1. BORE exposes kernel.sched_bore on CachyOS bore kernels
    v = _read("/proc/sys/kernel/sched_bore")
    if v is not None and v != "":
        return ("BORE", "kernel.sched_bore=%s" % v)
    # 2. dmesg boot lines
    rc, out = _run(["dmesg"], timeout=10)
    low = out.lower()
    if "bore" in low:
        for line in out.splitlines():
            if "bore" in line.lower():
                return ("BORE", line.strip()[:120])
    # 3. release string convention
    if "bore" in rel:
        return ("BORE?", "release string contains 'bore' but no sched_bore sysctl / dmesg line")
    return ("EEVDF", "no BORE markers; stock CachyOS scheduler assumed")


def cpu_info():
    model, cores, threads = None, 0, 0
    for line in _read_lines("/proc/cpuinfo"):
        if line.startswith("model name"):
            if model is None:
                model = line.split(":", 1)[1].strip()
        if line.startswith("processor"):
            threads += 1
    rc, out = _run(["lscpu"], timeout=10)
    for line in out.splitlines():
        if line.startswith("Core(s) per socket"):
            try:
                cores = int(line.split(":")[1])
            except Exception:
                pass
    return {"model": model, "threads": threads, "cores": cores or None}


def governors():
    g = {}
    base = "/sys/devices/system/cpu"
    try:
        cpus = [d for d in os.listdir(base) if d.startswith("cpu") and d[3:].isdigit()]
    except Exception:
        return g
    for c in sorted(cpus, key=lambda x: int(x[3:])):
        g[c] = _read(os.path.join(base, c, "cpufreq", "scaling_governor"))
    return g


def sysctl_dir(path, prefix_filter=None):
    """Read every readable scalar file directly under path."""
    out = {}
    try:
        names = os.listdir(path)
    except Exception:
        return out
    for n in sorted(names):
        if prefix_filter and not n.startswith(prefix_filter):
            continue
        p = os.path.join(path, n)
        if not os.path.isfile(p):
            continue
        v = _read(p)
        if v is not None and "\n" not in v and len(v) < 128:
            out[n] = v
    return out


def meminfo(keys=("MemTotal", "MemFree", "MemAvailable", "Buffers", "Cached",
                  "SwapTotal", "SwapFree", "HugePages_Total", "Hugepagesize",
                  "Shmem", "SReclaimable")):
    out = {}
    for line in _read_lines("/proc/meminfo"):
        parts = line.split(":")
        if len(parts) == 2 and parts[0] in keys:
            out[parts[0]] = parts[1].strip()
    return out


def nvidia_driver():
    rc, out = _run(["nvidia-smi", "--query-gpu=driver_version",
                    "--format=csv,noheader"], timeout=15)
    if rc == 0 and out.strip():
        return out.strip().splitlines()[0]
    return None


def booted_profile():
    """Best-effort profile slug from the kernel-profiles monitor script."""
    mon = os.path.join(KP_ROOT, "ui", "kernel-profiles-monitor.sh")
    if not os.access(mon, os.X_OK):
        return None
    rc, out = _run([mon], timeout=15)
    for line in out.splitlines():
        if line.startswith("booted_profile="):
            return line.split("=", 1)[1] or None
    return None


# ------------------------------------------- anomaly-hunt collectors (v2) ---

# systemd-sysctl(5) precedence: earlier dirs win; within a dir the
# lexicographically latest file wins. Iterate lowest-precedence first so
# later writes overwrite.
SYSCTL_DIRS_LOW_TO_HIGH = [
    "/lib/sysctl.d",
    "/usr/lib/sysctl.d",
    "/usr/local/lib/sysctl.d",
    "/run/sysctl.d",
    "/etc/sysctl.d",
]


def sysctl_disk_winners():
    """Lexical winner per sysctl key across sysctl.d dirs.

    Returns {key: {"value": v, "file": path}}. This is what
    `sysctl --system` would apply at boot, before any post-boot writer.
    """
    winners = {}
    for d in SYSCTL_DIRS_LOW_TO_HIGH:
        try:
            names = sorted(os.listdir(d))
        except Exception:
            continue
        for n in names:
            if not n.endswith(".conf"):
                continue
            for line in _read_lines(os.path.join(d, n)):
                line = line.strip()
                if not line or line.startswith(("#", ";")):
                    continue
                if "=" not in line:
                    continue
                k, v = line.split("=", 1)
                k, v = k.strip(), v.strip()
                if k:
                    winners[k] = {"value": v, "file": os.path.join(d, n)}
    return winners


def postboot_writer_probe():
    """Detect the known post-boot writer of vm.swappiness / zswap.enabled.

    2026-09-21: /usr/lib/udev/rules.d/30-zram.rules (cachyos-settings)
    fires on zram0 init and writes swappiness=150 + zswap N, trampling
    the sysctl.d winner. Masked by /etc/udev/rules.d/30-zram.rules.
    """
    vendor = "/usr/lib/udev/rules.d/30-zram.rules"
    mask = "/etc/udev/rules.d/30-zram.rules"
    text = _read(vendor) or ""
    m = re.search(r'SYSCTL\{vm\.swappiness\}="(\d+)"', text)
    return {
        "mask_present": os.path.exists(mask),
        "vendor_rule_writes_swappiness": m.group(1) if m else None,
        "vendor_rule_disables_zswap": ("zswap" in text and "echo N" in text),
    }


def zswap_state():
    """Live zswap enabled vs cmdline request vs kernel-config default."""
    live = _read("/sys/module/zswap/parameters/enabled")
    cmdline = _read("/proc/cmdline") or ""
    m = re.search(r"zswap\.enabled=(\S+)", cmdline)
    requested = m.group(1) if m else None
    default_on = None
    try:
        with gzip.open("/proc/config.gz", "rt") as f:
            for line in f:
                if line.startswith("CONFIG_ZSWAP_DEFAULT_ON="):
                    default_on = line.strip().endswith("=y")
                    break
    except Exception:
        pass
    on_vals = ("1", "Y", "y")
    off_vals = ("0", "N", "n")
    mismatch = False
    if live is not None and requested is not None:
        if requested in on_vals and live != "Y":
            mismatch = True
        elif requested in off_vals and live != "N":
            mismatch = True
    return {
        "live_enabled": live,
        "cmdline_requested": requested,
        "config_default_on": default_on,
        "mismatch": mismatch,
    }


def zram_stats():
    """Per-zram-device sizes and active compressor."""
    out = {}
    try:
        devs = [d for d in os.listdir("/sys/block") if d.startswith("zram")]
    except Exception:
        return out
    for d in sorted(devs):
        b = os.path.join("/sys/block", d)
        algo = _read(os.path.join(b, "comp_algorithm")) or ""
        m = re.search(r"\[([^\]]+)\]", algo)
        out[d] = {
            "disksize_bytes": _read(os.path.join(b, "disksize")),
            "comp_algorithm_active": m.group(1) if m else None,
            "mem_used_total_bytes": _read(os.path.join(b, "mem_used_total")),
            "orig_data_size_bytes": _read(os.path.join(b, "orig_data_size")),
            "compr_data_size_bytes": _read(os.path.join(b, "compr_data_size")),
        }
    return out


def swap_layout():
    """Parse /proc/swaps: device, type, size, used, priority."""
    out = []
    for line in _read_lines("/proc/swaps")[1:]:
        parts = line.split()
        if len(parts) >= 5:
            out.append({"device": parts[0], "type": parts[1],
                        "size_kb": parts[2], "used_kb": parts[3],
                        "priority": parts[4]})
    return out


def mglru_state():
    return {
        "enabled": _read("/sys/kernel/mm/lru_gen/enabled"),
        "min_ttl_ms": _read("/sys/kernel/mm/lru_gen/min_ttl_ms"),
    }


def btrfs_state():
    """Filesystem pressure without privileged ioctls (statvfs + snapshot dir)."""
    out = {}
    try:
        st = os.statvfs("/")
        total = st.f_blocks * st.f_frsize
        avail = st.f_bavail * st.f_frsize
        out["statvfs"] = {
            "total_bytes": total,
            "avail_bytes": avail,
            "used_pct": round(100.0 * (total - avail) / total, 1) if total else None,
        }
    except Exception:
        pass
    try:
        snaps = sorted(os.listdir("/.snapshots"))
        out["snapshots"] = {"count": len(snaps), "names": snaps[:80]}
    except Exception:
        out["snapshots"] = None
    return out


def smart_state():
    """Best-effort NVMe SMART via smartctl (needs root; degrades gracefully)."""
    out = {"available": False}
    rc, devs = _run(["sh", "-c", "ls /dev/nvme[0-9] 2>/dev/null"], timeout=10)
    for dev in devs.split():
        rc, txt = _run(["smartctl", "-a", dev], timeout=15)
        if rc != 0 or not txt:
            continue
        info = {"device": dev}
        for line in txt.splitlines():
            if "Temperature:" in line and "Celsius" in line:
                m = re.search(r"(\d+)\s*Celsius", line)
                if m:
                    info["temperature_c"] = int(m.group(1))
            elif "Percentage Used" in line:
                m = re.search(r"(\d+)\s*%", line)
                if m:
                    info["percentage_used"] = int(m.group(1))
            elif "Available Spare" in line:
                m = re.search(r"(\d+)\s*%", line)
                if m:
                    info["available_spare_pct"] = int(m.group(1))
            elif "Media and Data Integrity Errors" in line:
                m = re.search(r"(\d+)", line)
                if m:
                    info["media_errors"] = int(m.group(1))
        if len(info) > 1:
            out["available"] = True
            out.setdefault("devices", []).append(info)
    return out


def failed_services():
    """systemd units in failed state (read-only, works unprivileged)."""
    rc, txt = _run(["systemctl", "--failed", "--no-legend", "--no-pager"],
                   timeout=15)
    out = []
    for line in txt.splitlines():
        parts = line.split()
        if len(parts) >= 4:
            out.append({"unit": parts[0], "load": parts[1],
                        "active": parts[2], "sub": parts[3]})
    return out


def nvidia_persistenced_state():
    rc, txt = _run(["systemctl", "is-active", "nvidia-persistenced.service"],
                   timeout=10)
    return {
        "active": txt.strip() if txt.strip() else "unknown",
        "restart_dropin_present": os.path.exists(
            "/etc/systemd/system/nvidia-persistenced.service.d/restart.conf"),
    }


# ------------------------------------------- v3 collectors (2026-09-21) ---

# Curated /proc/vmstat keys: reclaim/swap counters, compaction, migration.
VMSTAT_KEYS = (
    # swap / reclaim
    "pswpin", "pswpout", "pgfault", "pgmajfault",
    "pgrefill", "pgsteal_kswapd", "pgsteal_direct",
    "pgscan_kswapd", "pgscan_direct",
    "workingset_refault_anon", "workingset_refault_file",
    "workingset_activate_anon", "workingset_activate_file",
    "workingset_nodereclaim",
    # compaction
    "compact_stall", "compact_fail", "compact_success",
    "compact_migrate_scanned", "compact_free_scanned", "compact_isolated",
    # migration / THP / stalls
    "pgmigrate_success", "pgmigrate_fail",
    "thp_fault_alloc", "thp_collapse_alloc",
    "allocstall_movable", "allocstall_normal", "allocstall_dma",
)


def vmstat_counters():
    """Reclaim/swap/compaction/fragmentation counters from /proc/vmstat."""
    out = {}
    for line in _read_lines("/proc/vmstat"):
        parts = line.split()
        if len(parts) == 2 and parts[0] in VMSTAT_KEYS:
            out[parts[0]] = parts[1]
    return out


def buddyinfo_summary():
    """Fragmentation overview: free pages per order (0..10) per zone."""
    out = {}
    for line in _read_lines("/proc/buddyinfo"):
        m = re.match(r"Node\s+(\d+),\s+zone\s+(\S+)\s+(.*)", line)
        if not m:
            continue
        counts = m.group(3).split()
        if len(counts) >= 11:
            try:
                out["node%s_%s" % (m.group(1), m.group(2))] = [
                    int(c) for c in counts[:11]]
            except ValueError:
                pass
    return out


def _sudo():
    """sudo that fails fast instead of prompting (non-interactive tool)."""
    return ["sudo", "-n"]


def btrfs_detail():
    """Btrfs allocation/qgroup/rescan/balance detail.

    Best effort: privileged ioctls use `sudo -n` and degrade to None
    without it. Mirrors system-tuning/btrfs/btrfs-status.sh (report mode).
    """
    out = {}
    # --- allocation (Data/Metadata/System + unallocated) ---
    rc, txt = _run(_sudo() + ["btrfs", "filesystem", "usage", "-b", "/"],
                   timeout=20)
    if rc == 0 and txt:
        out["usage_raw_lines"] = len(txt.splitlines())
        usage = {}
        section = None
        for line in txt.splitlines():
            m = re.match(r"^(Data|Metadata|System)(?:,([^:]+))?:\s*$", line)
            if m:
                section = m.group(1).lower()
                usage[section] = {"profile": (m.group(2) or "").strip() or None}
                continue
            if section:
                m2 = re.match(
                    r"^\s*(Device size|Device allocated|Device unallocated|"
                    r"Device missing|Used|Free \(estimated\)):\s*([\d,]+)",
                    line)
                if m2:
                    key = m2.group(1).lower().replace(" ", "_")
                    key = key.replace("(", "").replace(")", "")
                    usage[section][key] = int(m2.group(2).replace(",", ""))
                elif line.strip() and not line[0].isspace():
                    section = None
        if usage:
            out["usage"] = usage
        # "Device unallocated:" (Overall section) has the bytes on one line;
        # the per-device "Unallocated:" section lists them on following lines.
        m = re.search(r"^\s*Device unallocated:\s*([\d,]+)", txt, re.M)
        if m:
            out["unallocated_bytes"] = int(m.group(1).replace(",", ""))
    # --- quota rescan state ---
    rc, txt = _run(_sudo() + ["btrfs", "quota", "rescan", "-s", "/"],
                   timeout=20)
    out["rescan"] = txt.strip().splitlines()[0] if txt.strip() else None
    # --- qgroups, top 5 by exclusive bytes (needs quotas; --raw = bytes) ---
    qgroups = []
    rc, txt = _run(_sudo() + ["btrfs", "qgroup", "show", "-pcre", "--raw", "/"],
                   timeout=30)
    if rc == 0 and txt:
        for line in txt.splitlines()[2:]:
            parts = line.split()
            if len(parts) >= 3:
                try:
                    qgroups.append({"qgroupid": parts[0],
                                    "referenced_bytes": int(parts[1]),
                                    "exclusive_bytes": int(parts[2])})
                except ValueError:
                    pass
        qgroups.sort(key=lambda q: q["exclusive_bytes"], reverse=True)
        out["qgroups_top5_exclusive"] = qgroups[:5]
        out["qgroup_count"] = len(qgroups)
    else:
        out["qgroups_top5_exclusive"] = None
    # --- balance status ---
    rc, txt = _run(_sudo() + ["btrfs", "balance", "status", "/"], timeout=15)
    out["balance"] = txt.strip().splitlines()[0] if txt.strip() else None
    # --- device error counters (non-zero only) ---
    rc, txt = _run(_sudo() + ["btrfs", "device", "stats", "/"], timeout=15)
    errs = {}
    if rc == 0 and txt:
        for line in txt.splitlines():
            m = re.match(r"\[([^\]]+)\]\.(\w+)\s+(\d+)", line)
            if m and int(m.group(3)) != 0:
                errs.setdefault(m.group(1), {})[m.group(2)] = int(m.group(3))
    out["device_errors_nonzero"] = errs or None
    # --- snapshot count (unprivileged where possible) ---
    try:
        out["snapshot_dir_count"] = len(os.listdir("/.snapshots"))
    except Exception:
        out["snapshot_dir_count"] = None
    return out


def thermals():
    """Thermal sensors: hwmon tree + nvidia-smi (best effort)."""
    out = {}
    try:
        for hw in sorted(os.listdir("/sys/class/hwmon")):
            base = os.path.join("/sys/class/hwmon", hw)
            name = _read(os.path.join(base, "name")) or hw
            temps = {}
            try:
                files = sorted(os.listdir(base))
            except Exception:
                continue
            for f in files:
                m = re.match(r"temp(\d+)_input$", f)
                if not m:
                    continue
                idx = m.group(1)
                label = (_read(os.path.join(base, "temp%s_label" % idx))
                         or "temp" + idx)
                raw = _read(os.path.join(base, f))
                try:
                    temps[label] = round(int(raw) / 1000.0, 1)
                except (TypeError, ValueError):
                    pass
            if temps:
                out[name] = temps
    except Exception:
        pass
    rc, txt = _run(["nvidia-smi", "--query-gpu=temperature.gpu,power.draw",
                    "--format=csv,noheader,nounits"], timeout=15)
    if rc == 0 and txt.strip():
        parts = [p.strip() for p in txt.strip().split(",")]
        out["nvidia_gpu"] = {
            "temperature_c": parts[0] if parts else None,
            "power_draw_w": parts[1] if len(parts) > 1 else None,
        }
    return out


def collect_config():
    sched_name, sched_evidence = detect_scheduler()
    up = _read("/proc/uptime")
    uptime_s = None
    if up:
        try:
            uptime_s = float(up.split()[0])
        except Exception:
            pass
    cfg = {
        "kernel_release": platform.uname().release,
        "kernel_version": platform.uname().version,
        "machine": platform.uname().machine,
        "cmdline": _read("/proc/cmdline"),
        "profile": booted_profile(),
        "scheduler": {"name": sched_name, "evidence": sched_evidence},
        "cpu": cpu_info(),
        "governors": governors(),
        "sched_tunables": sysctl_dir("/proc/sys/kernel", "sched_"),
        "vm_tunables": sysctl_dir("/proc/sys/vm"),
        "meminfo": meminfo(),
        "nvidia_driver": nvidia_driver(),
        "loadavg": list(os.getloadavg()),
        "uptime_s": uptime_s,
        # v2: 2026-09-21 anomaly-hunt collectors
        "anomaly": {
            "sysctl_disk_winners": sysctl_disk_winners(),
            "postboot_writer_probe": postboot_writer_probe(),
            "zswap": zswap_state(),
            "zram": zram_stats(),
            "swap_layout": swap_layout(),
            "mglru": mglru_state(),
            "btrfs": btrfs_state(),
            "smart": smart_state(),
            "failed_services": failed_services(),
            "nvidia_persistenced": nvidia_persistenced_state(),
            # v3: reclaim/swap/compaction counters, fragmentation,
            # btrfs detail, thermals
            "vmstat": vmstat_counters(),
            "buddyinfo": buddyinfo_summary(),
            "btrfs_detail": btrfs_detail(),
            "thermals": thermals(),
        },
    }
    return cfg


# ------------------------------------------------------------ benchmarks ---

def bench_ctx_switch(iters=10000):
    """socketpair ping-pong across fork(): 2 ctx switches per round-trip."""
    a, b = socket.socketpair()
    pid = os.fork()
    if pid == 0:  # child: echo
        a.close()
        try:
            while True:
                data = b.recv(1)
                if not data:
                    break
                b.sendall(b"X")
        except Exception:
            pass
        os._exit(0)
    b.close()
    try:
        # warmup
        for _ in range(200):
            a.sendall(b"X")
            a.recv(1)
        t0 = time.perf_counter()
        for _ in range(iters):
            a.sendall(b"X")
            a.recv(1)
        dt = time.perf_counter() - t0
    finally:
        try:
            a.shutdown(socket.SHUT_RDWR)
        except Exception:
            pass
        a.close()
        os.waitpid(pid, 0)
    return {"us_per_switch": dt / iters / 2 * 1e6, "iters": iters}


def bench_fork_exec(iters=1000):
    """Wall time per fork+exec of /bin/true."""
    devnull = open(os.devnull, "w")
    try:
        t0 = time.perf_counter()
        for _ in range(iters):
            subprocess.run(["/bin/true"], stdout=devnull, stderr=devnull,
                           check=True)
        dt = time.perf_counter() - t0
    finally:
        devnull.close()
    return {"ms_per_spawn": dt / iters * 1e3, "iters": iters}


def bench_memcpy(mb=256, iters=4):
    """Single-threaded bytearray copy bandwidth, best of N."""
    n = mb * 1024 * 1024
    src = bytearray(n)
    dst = bytearray(n)
    for i in range(0, n, 4096):  # touch pages so we measure copy, not faults
        src[i] = i & 0xFF
    best = None
    for _ in range(iters):
        t0 = time.perf_counter()
        dst[:] = src
        dt = time.perf_counter() - t0
        if best is None or dt < best:
            best = dt
    return {"gb_per_s": n / best / 1e9, "mb": mb, "iters": iters,
            "best_of": True}


def bench_int_loop(iters=20_000_000):
    """Tight integer loop: ns per iteration (single thread, CPython)."""
    acc = 0
    t0 = time.perf_counter()
    for i in range(iters):
        acc += (i * 2654435761) & 0xFFFFFFFF
    dt = time.perf_counter() - t0
    return {"ns_per_iter": dt / iters * 1e9, "iters": iters,
            "checksum": acc & 0xFFFFFFFF}


def bench_matmul(n=1024, iters=5):
    """numpy matmul GFLOPS, best of N. None if numpy is absent."""
    try:
        import numpy as np
    except Exception:
        return None
    rng = np.random.default_rng(42)
    a = rng.random((n, n))
    b = rng.random((n, n))
    _ = a @ b  # warmup (BLAS thread-pool spin-up)
    best = None
    for _ in range(iters):
        t0 = time.perf_counter()
        c = a @ b
        dt = time.perf_counter() - t0
        if best is None or dt < best:
            best = dt
    flops = 2 * n ** 3
    return {"gflops": flops / best / 1e9, "n": n, "iters": iters,
            "best_of": True}


def bench_llm_mmap(size_mb=256):
    """Simulate GGUF model file mmap loading & page-fault latency."""
    import mmap, tempfile
    bytes_count = size_mb * 1024 * 1024
    with tempfile.NamedTemporaryFile(suffix=".gguf", delete=True) as f:
        f.truncate(bytes_count)
        f.flush()
        t0 = time.perf_counter()
        with mmap.mmap(f.fileno(), bytes_count, access=mmap.ACCESS_READ) as mm:
            # Touch page headers (every 4KB) to trigger page faults
            dummy = 0
            for i in range(0, bytes_count, 4096):
                dummy += mm[i]
        dt = time.perf_counter() - t0
    return {
        "mmap_gb_per_s": round(bytes_count / dt / 1e9, 3),
        "fault_us_per_mb": round((dt * 1e6) / size_mb, 2),
        "size_mb": size_mb,
    }


def bench_llm_simd_gemv(dim=2048, iters=50):
    """Simulate multi-threaded CPU GEMV (matrix-vector prompt prefill/generation)."""
    import concurrent.futures
    try:
        import numpy as np
        rng = np.random.default_rng(42)
        mat = rng.random((dim, dim), dtype=np.float32)
        vec = rng.random((dim,), dtype=np.float32)
        workers = min(os.cpu_count() or 4, 16)
        chunk_size = dim // workers

        def worker(start_idx):
            sub_mat = mat[start_idx:start_idx + chunk_size]
            res = 0
            for _ in range(iters):
                res += float(np.sum(sub_mat @ vec))
            return res

        t0 = time.perf_counter()
        with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as ex:
            futures = [ex.submit(worker, i * chunk_size) for i in range(workers)]
            _ = [f.result() for f in futures]
        dt = time.perf_counter() - t0
        flops = 2 * (dim ** 2) * iters
        return {
            "gemv_gflops": round(flops / dt / 1e9, 2),
            "threads": workers,
            "dim": dim,
            "iters": iters,
        }
    except Exception as e:
        return {"skipped": str(e)}


def run_benchmarks(progress=None):
    def say(msg):
        if progress:
            print(msg, flush=True)
    benches = {}
    say("[bench 1/7] context-switch latency (socketpair ping-pong)...")
    benches["ctx_switch"] = bench_ctx_switch()
    say("[bench 2/7] fork+exec spawn latency (1000x /bin/true)...")
    benches["fork_exec"] = bench_fork_exec()
    say("[bench 3/7] memory copy bandwidth (4x 256MB)...")
    benches["memcpy"] = bench_memcpy()
    say("[bench 4/7] integer-loop throughput (20M iters)...")
    benches["int_loop"] = bench_int_loop()
    say("[bench 5/7] numpy matmul (optional)...")
    mm = bench_matmul()
    benches["matmul"] = mm if mm is not None else {"skipped": "numpy not available"}
    say("[bench 6/7] LLM GGUF mmap load & page fault latency...")
    benches["llm_mmap"] = bench_llm_mmap()
    say("[bench 7/7] LLM multi-threaded GEMV matrix-vector stress...")
    benches["llm_gemv"] = bench_llm_simd_gemv()
    return benches

# --------------------------------------------------------------- snapshot ---

def default_snapshot_path(name=None):
    d = os.path.join(KP_ROOT, "baselines")
    if name:
        fname = name if name.endswith(".json") else name + ".json"
    else:
        rel = platform.uname().release
        day = datetime.date.today().strftime("%Y%m%d")
        fname = "%s-%s.json" % (rel, day)
    return os.path.join(d, fname)


def cmd_snapshot(args):
    out = args.out or default_snapshot_path(args.name)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    print("collecting config...", flush=True)
    snap = {
        "meta": {
            "tool": TOOL,
            "version": VERSION,
            "taken_at": datetime.datetime.now(
                datetime.timezone.utc).isoformat(),
        },
        "config": collect_config(),
    }
    if args.skip_benchmarks:
        print("skipping benchmarks (--skip-benchmarks)...", flush=True)
        snap["benchmarks"] = {"skipped": "--skip-benchmarks (config-only smoke test)"}
    else:
        print("running benchmarks (~60-90s)...", flush=True)
        snap["benchmarks"] = run_benchmarks(progress=True)
    with open(out, "w") as f:
        json.dump(snap, f, indent=2, sort_keys=True)
        f.write("\n")
    print("snapshot -> %s" % out, flush=True)
    return out


# ---------------------------------------------------------------- compare ---

def _fmt(v):
    if v is None:
        return "-"
    if isinstance(v, float):
        return "%.4g" % v
    return str(v)


def _changed(a, b):
    return "" if a == b else "  <--"


def _compact(v, limit=120):
    s = json.dumps(v, sort_keys=True) if not isinstance(v, str) else v
    if s is None:
        return "-"
    return s if len(s) <= limit else s[:limit] + "..."


def cmd_compare(args):
    with open(args.a) as f:
        A = json.load(f)
    with open(args.b) as f:
        B = json.load(f)
    la = A["meta"].get("taken_at", "?")[:10]
    lb = B["meta"].get("taken_at", "?")[:10]
    ka = A["config"].get("kernel_release", "?")
    kb = B["config"].get("kernel_release", "?")
    print("kernel-audit compare (tool v%s vs v%s)" % (
        A["meta"].get("version", "?"), B["meta"].get("version", "?")))
    print("  A: %s (%s)" % (ka, la))
    print("  B: %s (%s)" % (kb, lb))
    print()
    print("== config ==")
    rows = []
    ca, cb = A["config"], B["config"]
    simple = ["kernel_release", "profile", "nvidia_driver", "machine"]
    for k in simple:
        rows.append((k, _fmt(ca.get(k)), _fmt(cb.get(k))))
    s, t = ca.get("scheduler", {}), cb.get("scheduler", {})
    rows.append(("scheduler", _fmt(s.get("name")), _fmt(t.get("name"))))
    for k in ("model",):
        rows.append(("cpu." + k, _fmt(ca.get("cpu", {}).get(k)),
                     _fmt(cb.get("cpu", {}).get(k))))
    rows.append(("cpu.threads",
                 _fmt(ca.get("cpu", {}).get("threads")),
                 _fmt(cb.get("cpu", {}).get("threads"))))
    # governors: collapse to unique set
    ga = sorted(set(str(v) for v in ca.get("governors", {}).values()))
    gb = sorted(set(str(v) for v in cb.get("governors", {}).values()))
    rows.append(("governors", ",".join(ga), ",".join(gb)))
    rows.append(("cmdline", _fmt(ca.get("cmdline")), _fmt(cb.get("cmdline"))))
    # tunables: union of keys, show only differing ones
    for section in ("sched_tunables", "vm_tunables"):
        sa, sb = ca.get(section, {}), cb.get(section, {})
        for k in sorted(set(sa) | set(sb)):
            va, vb = sa.get(k), sb.get(k)
            if va != vb:
                rows.append((section + "." + k, _fmt(va), _fmt(vb)))
    # v2 anomaly sections: show differing keys, compact JSON
    aa, ab = ca.get("anomaly", {}), cb.get("anomaly", {})
    for k in sorted(set(aa) | set(ab)):
        va, vb = aa.get(k), ab.get(k)
        if va != vb:
            rows.append(("anomaly." + k, _compact(va), _compact(vb)))
    w = max(len(r[0]) for r in rows)
    wa = max(len(r[1]) for r in rows)
    for name, va, vb in rows:
        mark = _changed(va, vb)
        print("  %-*s  %-*s  %s%s" % (w, name, wa, va, vb, mark))
    print()
    print("== benchmarks (B vs A: + means B slower/bigger for latency, faster for throughput) ==")
    ba, bb = A.get("benchmarks", {}), B.get("benchmarks", {})
    metrics = [
        ("ctx_switch", "us_per_switch", "us/switch", "lower"),
        ("fork_exec", "ms_per_spawn", "ms/spawn", "lower"),
        ("memcpy", "gb_per_s", "GB/s", "higher"),
        ("int_loop", "ns_per_iter", "ns/iter", "lower"),
        ("matmul", "gflops", "GFLOPS", "higher"),
    ]
    for bench, key, unit, better in metrics:
        da = ba.get(bench, {})
        db = bb.get(bench, {})
        va = da.get(key)
        vb = db.get(key)
        if va is None or vb is None:
            print("  %-10s  A=%-12s B=%-12s (missing data)" %
                  (bench, _fmt(va), _fmt(vb)))
            continue
        if va == 0:
            delta = float("nan")
        else:
            delta = (vb - va) / abs(va) * 100.0
        if better == "lower":
            verdict = "B better" if delta < -1 else ("A better" if delta > 1 else "tie")
        else:
            verdict = "B better" if delta > 1 else ("A better" if delta < -1 else "tie")
        print("  %-10s  A=%-10s B=%-10s  %+7.1f%%  [%s]  (%s)" %
              (bench, _fmt(va) + " " + unit, _fmt(vb) + " " + unit,
               delta, verdict, key))
    print()
    print("done.")


def cmd_schema(_args):
    print(json.dumps({
        "meta": {"tool": TOOL, "version": VERSION,
                 "taken_at": "ISO-8601 UTC"},
        "config": {
            "kernel_release": "str (uname -r)",
            "kernel_version": "str", "machine": "str",
            "cmdline": "str (/proc/cmdline)",
            "profile": "str|null (kernel-profiles slug, best effort)",
            "scheduler": {"name": "BORE|EEVDF|BORE?",
                          "evidence": "str"},
            "cpu": {"model": "str", "threads": "int",
                    "cores": "int|null"},
            "governors": {"cpu0": "str|null", "...": "..."},
            "sched_tunables": {"/proc/sys/kernel/sched_*": "str"},
            "vm_tunables": {"/proc/sys/vm/*": "str"},
            "meminfo": {"MemTotal": "str", "...": "..."},
            "nvidia_driver": "str|null",
            "loadavg": [1, 5, 15],
            "uptime_s": "float|null",
            "anomaly": {
                "sysctl_disk_winners": "{key: {value, file}} (v2)",
                "postboot_writer_probe": {"mask_present": "bool",
                                          "vendor_rule_writes_swappiness": "str|null",
                                          "vendor_rule_disables_zswap": "bool"},
                "zswap": {"live_enabled": "Y|N|null",
                          "cmdline_requested": "str|null",
                          "config_default_on": "bool|null",
                          "mismatch": "bool"},
                "zram": {"zram0": {"disksize_bytes": "str|null", "...": "..."}},
                "swap_layout": "[{device, type, size_kb, used_kb, priority}]",
                "mglru": {"enabled": "str|null", "min_ttl_ms": "str|null"},
                "btrfs": {"statvfs": {"total_bytes": "int",
                                      "avail_bytes": "int",
                                      "used_pct": "float"},
                          "snapshots": {"count": "int", "names": "[str]"} or None},
                "smart": {"available": "bool",
                          "devices": "[{device, temperature_c, percentage_used, ...}]"},
                "failed_services": "[{unit, load, active, sub}]",
                "nvidia_persistenced": {"active": "str",
                                        "restart_dropin_present": "bool"},
                "vmstat": "{pswpin, pswpout, pgfault, ...}: str (v3)",
                "buddyinfo": "{node0_Normal: [order0..order10 free pages]} (v3)",
                "btrfs_detail": {
                    "usage": {"data|metadata|system":
                              {"profile": "str|null",
                               "device_size|device_allocated|device_unallocated|used": "int"}},
                    "unallocated_bytes": "int|null",
                    "rescan": "str|null",
                    "qgroups_top5_exclusive":
                        "[{qgroupid, referenced_bytes, exclusive_bytes}]|null",
                    "qgroup_count": "int|null",
                    "balance": "str|null",
                    "device_errors_nonzero": "{dev: {counter: int}}|null",
                    "snapshot_dir_count": "int|null",
                },
                "thermals": {"<hwmon name>": {"<label>": "float (C)"},
                             "nvidia_gpu": {"temperature_c": "str|null",
                                            "power_draw_w": "str|null"}},
            },
        },
        "benchmarks": {
            "ctx_switch": {"us_per_switch": "float", "iters": "int"},
            "fork_exec": {"ms_per_spawn": "float", "iters": "int"},
            "memcpy": {"gb_per_s": "float", "mb": "int", "iters": "int",
                       "best_of": True},
            "int_loop": {"ns_per_iter": "float", "iters": "int",
                         "checksum": "int"},
            "matmul": {"gflops": "float", "n": "int", "iters": "int",
                       "best_of": True,
                       "or": {"skipped": "numpy not available"}},
        },
    }, indent=2))


def main(argv=None):
    ap = argparse.ArgumentParser(prog="audit.py",
                                 description="kernel profile snapshot + compare")
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("snapshot", help="capture config + run benchmarks")
    s.add_argument("--out", default=None, help="output JSON path")
    s.add_argument("--skip-benchmarks", action="store_true",
                   help="config only, skip the ~60-90s benchmark suite")
    s.add_argument("name", nargs="?", default=None,
                   help="snapshot name (default: <uname -r>-<YYYYMMDD>)")
    s.set_defaults(fn=cmd_snapshot)
    c = sub.add_parser("compare", help="side-by-side table of two snapshots")
    c.add_argument("a"); c.add_argument("b")
    c.set_defaults(fn=cmd_compare)
    sc = sub.add_parser("schema", help="print the snapshot JSON schema")
    sc.set_defaults(fn=cmd_schema)
    args = ap.parse_args(argv)
    args.fn(args)


if __name__ == "__main__":
    main()

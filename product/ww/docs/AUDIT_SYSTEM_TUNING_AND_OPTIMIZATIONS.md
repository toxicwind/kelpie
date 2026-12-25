# Exhaustive Audit: pens-scripts System Tuning & Kernel/Limine Optimization Matrix

> **Hardware Baseline**: AMD Ryzen 7 8700F (8c/16t Zen 4, AVX-512) | NVIDIA GeForce RTX 3090 24GB (GA102 / SM_86) | 62 GiB DDR5 | WD_BLACK SN850X 1TB NVMe | CachyOS (`7.1.5-1-cachyos-server`)

This document provides a comprehensive variable-by-variable breakdown of the active live kernel command-line parameters, Limine bootloader configuration, sysctl virtual memory policies, and hardware acceleration flags powering **`pens-scripts-hypr`**. It details the exact technical mechanics of why each parameter is set, followed by speculative and forward-looking optimization vectors.

---

## Part 1: Active Kernel Command Line (`/proc/cmdline`) Variable Breakdown

```text
root=UUID=fe297947-f563-4189-b139-d741821d3087 rw rootflags=subvol=@,compress=zstd:1,ssd,discard=async,noatime,commit=120 mitigations=off nowatchdog threadirqs nvidia_drm.modeset=1 nvidia_drm.fbdev=1 nvidia.NVreg_PreserveVideoMemoryAllocations=1 nvidia.NVreg_TemporaryFilePath=/var/tmp nvidia.NVreg_EnableStreamMemOPs=1 nvidia.NVreg_UsePageAttributeTable=1 nvidia.NVreg_RegistryDwords="OverrideMaxPerf=0x1" transparent_hugepage=always amd_pstate=active amd_pstate.prefcore=1 processor.max_cstate=5 idle=mwait iommu=pt amd_iommu=on rcu_nocbs=8-15 pci=noaer pcie_aspm=off zswap.enabled=1 zswap.compressor=zstd zswap.max_pool_percent=25 zswap.shrinker_enabled=1 zswap.accept_threshold_percent=90 kvm_amd.avic=1 psi=1
```

### 1. Filesystem & Storage (Btrfs on PCIe 4.0 NVMe)

| Parameter | Type | Technical Mechanic & Why It Is Set |
| :--- | :--- | :--- |
| `rootflags=subvol=@` | Subvolume | Points the root mount directly to the `@` subvolume, isolating system root from `@home` and enabling atomic snapshot rollbacks via Snapper/Limine. |
| `compress=zstd:1` | Compression | Level 1 Zstandard compression. Provides ~2.5x compression ratio on binaries/text with virtually zero CPU overhead (decompression speeds > 4 GB/s on Zen 4), cutting NVMe write amplification and doubling effective I/O bandwidth. |
| `ssd` | Optimization | Forces Btrfs SSD allocation heuristics (disables block-group clustering designed for spinning disks). |
| `discard=async` | TRIM | Uses kernel background async TRIM queues rather than synchronous TRIM on every delete, preventing latency spikes during heavy file deletions. |
| `noatime` | I/O Reduction | Completely disables inode access-time updates on read. Eliminates redundant write operations on high-frequency read workloads (LLM model reads, build artifacts). |
| `commit=120` | Transaction | Increases Btrfs transaction commit interval from default 30s to 120s. Groups metadata writes into larger sequential batches, reducing flash wear and NVMe write latency during compilation and data ingestion. |

---

### 2. NVIDIA Proprietary Driver & DRM Modesetting (RTX 3090 / Wayland)

| Parameter | Parameter Value | Technical Mechanic & Why It Is Set |
| :--- | :--- | :--- |
| `nvidia_drm.modeset=1` | `1` | Enables Direct Rendering Manager (DRM) Kernel Mode Setting. Mandatory for Hyprland/Wayland compositors to manage displays directly without X11. |
| `nvidia_drm.fbdev=1` | `1` | Direct kernel framebuffer driver for NVIDIA DRM. Delivers flicker-free boots and seamless Plymouth/Limine-to-Hyprland transitions. |
| `nvidia.NVreg_PreserveVideoMemoryAllocations=1` | `1` | Retains all VRAM allocations across system suspend/sleep cycles by dumping VRAM to system NVMe. Prevents Hyprland UI crashes, black screens, or lost shader allocations upon wake. |
| `nvidia.NVreg_TemporaryFilePath=/var/tmp` | `/var/tmp` | Directs the preserved VRAM dump to `/var/tmp` (on fast NVMe storage) rather than `/tmp` (which may be a RAM-backed tmpfs). |
| `nvidia.NVreg_EnableStreamMemOPs=1` | `1` | Enables low-latency CUDA Stream Memory Operations (e.g., `cuStreamWriteValue32`, `cuStreamWaitValue32`), accelerating GPU-to-GPU and kernel-to-kernel barrier synchronization for LLM inference (llama.cpp/vLLM). |
| `nvidia.NVreg_UsePageAttributeTable=1` | `1` | Enforces x86 Page Attribute Table (PAT) mapping instead of MTRRs for write-combining memory buffers, improving PCIe bus transfer throughput between CPU RAM and GPU VRAM. |
| `nvidia.NVreg_RegistryDwords="OverrideMaxPerf=0x1"` | `0x1` | Disables GPU driver downclocking / power throttling in headless or mixed compute modes, locking the RTX 3090 in maximum performance P-states. |

---

### 3. CPU, Power, & Scheduler Tuning (AMD Zen 4 Ryzen 7 8700F)

| Parameter | Value | Technical Mechanic & Why It Is Set |
| :--- | :--- | :--- |
| `amd_pstate=active` | `active` | Activates AMD Autonomous Energy Performance Preference (`amd-pstate-epp`). The CPU hardware itself dynamically scales clocks at sub-millisecond intervals based on workload demands. |
| `amd_pstate.prefcore=1` | `1` | Reads the fused CPPC (Collaborative Processor Performance Control) highest-performance silicon core rankings from UEFI and pins latency-sensitive burst tasks to the fastest individual cores. |
| `processor.max_cstate=5` | `5` | Caps deep C-state sleep to C5, preventing transition delays to C6/C7 sleep states and slashing core wake latency. |
| `idle=mwait` | `mwait` | Uses native x86 `MONITOR`/`MWAIT` CPU instructions instead of ACPI halt for thread idling, reducing context switch wake-up latency. |
| `rcu_nocbs=8-15` | `8-15` | Offloads Read-Copy-Update (RCU) callbacks from CPU threads 8–15 (SMT hyperthreads) to dedicated kernel kthreads, leaving the primary cores unjittered for real-time compositor frames and audio processing. |
| `mitigations=off` | `off` | Disables Meltdown, Spectre, Retbleed, and MDS software mitigations. Reclaims 8–18% IPC throughput on Zen 4 for single-tenant local computing. |
| `nowatchdog` | `1` | Disables hard/soft kernel lockup watchdogs, eliminating periodic timer interrupt ticks (NMI interrupts) on every core. |
| `threadirqs` | `1` | Forces all hardware interrupt handlers into preemptible kernel threads, allowing audio (PipeWire) and compositor threads to preempt disk/network IRQs. |

---

### 4. Memory Architecture & Zswap (62 GiB DDR5 + NVMe)

| Parameter | Value | Technical Mechanic & Why It Is Set |
| :--- | :--- | :--- |
| `transparent_hugepage=always` | `always` | Enforces 2MB huge pages across memory allocations. Drastically reduces TLB (Translation Lookaside Buffer) misses for large memory structures like LLM weights (70B/8B models), PyTorch tensors, and QuickShell QML render engines. |
| `zswap.enabled=1` | `1` | Intercepts memory pages destined for swap and compresses them in RAM before writing to NVMe swap. |
| `zswap.compressor=zstd` | `zstd` | High-efficiency Zstandard compression engine for zswap, providing superior compression ratio over lz4/lzo with near-instant decompression. |
| `zswap.max_pool_percent=25` | `25` | Caps zswap RAM usage at 25% of total memory (~15.5 GiB), ensuring 46.5 GiB remains dedicated to active application pages. |
| `zswap.shrinker_enabled=1` | `1` | Dynamically uncompresses and writes truly cold pages out to physical NVMe swap when memory pressure rises, avoiding OOM freezes. |
| `zswap.accept_threshold_percent=90` | `90` | Only begins rejecting pages into zswap when the compressed pool reaches 90% capacity. |
| `psi=1` | `1` | Enables Pressure Stall Information accounting in `/proc/pressure/` (CPU, memory, I/O pressure metrics used by system health monitors). |

---

### 5. PCIe, Bus & Virtualization

| Parameter | Value | Technical Mechanic & Why It Is Set |
| :--- | :--- | :--- |
| `pci=noaer` | `1` | Disables Advanced Error Reporting logging on the PCIe bus, preventing interrupt floods from noisy hardware sensors. |
| `pcie_aspm=off` | `off` | Disables Active State Power Management on PCIe links, keeping PCIe lanes to the RTX 3090 and WD_BLACK NVMe at full electrical readiness with zero link-state wake latency. |
| `iommu=pt` | `pt` | Sets IOMMU in pass-through mode for host devices, removing DMA translation overhead for high-bandwidth GPU/NVMe access. |
| `amd_iommu=on` | `on` | Hardware-assisted memory protection and virtualization support for AMD platforms. |
| `kvm_amd.avic=1` | `1` | Advanced Virtual Interrupt Controller: hardware-accelerates virtual APIC interrupts for KVM/QEMU virtual machines. |

---

## Part 2: Virtual Memory & Sysctl Breakdown (`/etc/sysctl.d/`)

```ini
# /etc/sysctl.d/99-znver4-llm.conf & 99-zswap-vm.conf
fs.inotify.max_user_watches = 1048576
fs.inotify.max_user_instances = 65536
fs.inotify.max_queued_events = 524288

vm.swappiness = 10
vm.page-cluster = 0
vm.vfs_cache_pressure = 50
vm.dirty_background_ratio = 5
vm.dirty_ratio = 15
vm.dirty_expire_centisecs = 3000
vm.dirty_writeback_centisecs = 500
vm.max_map_count = 1048576
vm.nr_hugepages = 0
vm.overcommit_memory = 1
kernel.numa_balancing = 0
kernel.yama.ptrace_scope = 0
net.ipv4.ip_forward = 1
net.ipv6.conf.all.forwarding = 1
```

1. **Inotify (`max_user_watches = 1048576`)**: Allows IDEs (Zed, VS Code), file watchers, QuickShell hot-reload, and pens-scripts daemons to monitor massive multi-project repositories without running out of file handles.
2. **`vm.swappiness = 10`**: Prevents premature swapping while keeping RAM dedicated to hot buffers.
3. **`vm.page-cluster = 0`**: Disables multi-page swap readahead. On NVMe and Zswap, single 4KB page reads are orders of magnitude faster than readahead clustering.
4. **`vm.vfs_cache_pressure = 50`**: Instructs the kernel to favor retaining directory structure and inode caches in RAM over reclaiming them aggressively.
5. **`vm.max_map_count = 1048576`**: Essential for LLM inference engines (mmap-ing multi-gigabyte GGUF/safetensors files) and memory-heavy browsers without hitting allocation caps.
6. **`vm.overcommit_memory = 1`**: Enables heuristic memory overcommit, critical for PyTorch and large Rust/Go memory allocations.
7. **`kernel.numa_balancing = 0`**: Disables multi-node NUMA page migration sweeps on single-socket 8-core silicon.
8. **`kernel.yama.ptrace_scope = 0`**: Permits development debuggers (`gdb`, `lldb`, `dlv`) to attach to processes seamlessly.

---

## Part 3: Speculative & Future Optimization Vectors

Here are high-impact speculative optimizations tailored specifically for this hardware stack:

### 1. NVMe I/O Scheduler: `kyber` or `none`
- **Concept**: Default Linux NVMe scheduler is often `mq-deadline` or `bfq`. On PCIe 4.0 NVMe drives (WD_BLACK SN850X capable of 7,300 MB/s), OS-level software scheduling adds CPU overhead.
- **Speculative Action**: Set the I/O scheduler to `none` (hardware controller direct submission) or `kyber` (latency-governed token bucket scheduler):
  ```bash
  echo "none" | sudo tee /sys/block/nvme0n1/queue/scheduler
  ```
- **Expected Gain**: Reduced CPU cycles per I/O operation and lower p99 latency during concurrent LLM streaming and disk writes.

### 2. Transparent Hugepage Defrag & Compaction Tuning
- **Concept**: When `transparent_hugepage=always` is active, background `khugepaged` can sometimes cause stutter during heavy allocation.
- **Speculative Action**: Tune compaction aggressiveness:
  ```ini
  vm.compaction_proactiveness = 20
  vm.watermark_boost_factor = 0
  ```
  And in sysfs:
  ```bash
  echo "defer+madvise" | sudo tee /sys/kernel/mm/transparent_hugepage/defrag
  ```
- **Expected Gain**: Eliminates memory allocation stalls during burst LLM context window expansion while maintaining 2MB hugepage speed.

### 3. GPU Power Tuning & Undervolting via LACT / NVML
- **Concept**: The RTX 3090 has a default 350W TDP limit with aggressive voltage curves that produce thermal throttling past 75°C.
- **Speculative Action**: Lock memory clock offsets (`+1000 MHz` GDDR6X) and cap core voltage (`850mV @ 1860MHz` via `lact` or NVML daemon).
- **Expected Gain**: ~10–15% cooler GPU temperatures, consistent 24GB VRAM bandwidth for LLM generation with zero thermal downclocking.

### 4. Direct Wayland Explicit Synchronization (`linux-drm-syncobj-v1`)
- **Concept**: In modern Wayland and NVIDIA 555+ drivers, explicit synchronization replaces implicit fences to prevent tearing and out-of-order frame rendering.
- **Hyprland Tuning**:
  Ensure in `dots/.config/hypr/custom/general.lua`:
  ```lua
  render = {
      explicit_sync = 2,
      explicit_sync_kms = 2,
      direct_scanout = true
  }
  ```
- **Expected Gain**: Frame delivery with zero micro-stutters and lowest possible input latency for WezTerm and QuickShell overlays.

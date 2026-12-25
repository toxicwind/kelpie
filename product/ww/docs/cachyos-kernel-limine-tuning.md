# pens-scripts-hypr // ww — CachyOS Kernel & Limine Bootloader Tuning

This document audits and records the exact, verified system-level hardware tuning, kernel cmdline parameters, Limine bootloader configuration, and sysctl optimizations powering the **`pens-scripts-hypr`** desktop environment on CachyOS (Zen 4 + RTX 3090).

---

## 1. Active Hardware Platform
- **Processor**: AMD Ryzen 7 8700F (8 cores, 16 threads, Zen 4 / `-march=znver4` with AVX-512)
- **Graphics**: NVIDIA GeForce RTX 3090 (24 GiB GDDR6X, CUDA 12.x / SM_86)
- **Memory**: 62 GiB DDR5 RAM + 25% Zswap (zstd) + NVMe swap (138 GiB)
- **Storage**: WD_BLACK SN850X 1 TB + Crucial E100 1 TB (Btrfs subvolumes `@`, `@home`)
- **Active Kernel**: `7.1.5-1-cachyos-server` (`vmlinuz-linux-cachyos-server`)

---

## 2. Master Kernel Command Line Parameters (`/proc/cmdline`)

```text
root=UUID=fe297947-f563-4189-b139-d741821d3087 rw rootflags=subvol=@,compress=zstd:1,ssd,discard=async,noatime,commit=120 mitigations=off nowatchdog threadirqs nvidia_drm.modeset=1 nvidia_drm.fbdev=1 nvidia.NVreg_PreserveVideoMemoryAllocations=1 nvidia.NVreg_TemporaryFilePath=/var/tmp transparent_hugepage=always amd_pstate=active amd_pstate.prefcore=1 processor.max_cstate=5 idle=mwait iommu=pt amd_iommu=on rcu_nocbs=8-15 pci=noaer pcie_aspm=off zswap.enabled=1 zswap.compressor=zstd zswap.max_pool_percent=25 zswap.shrinker_enabled=1 zswap.accept_threshold_percent=90 kvm_amd.avic=1 psi=1
```

### Parameter Breakdown & Rationale

| Domain | Parameter | Purpose |
| :--- | :--- | :--- |
| **Filesystem** | `rootflags=subvol=@,compress=zstd:1,ssd,discard=async,noatime,commit=120` | Btrfs NVMe tuning with async discard, zstd compression, and 120s commit intervals to prevent write stalls. |
| **NVIDIA DRM** | `nvidia_drm.modeset=1` | Enables Direct Rendering Manager modesetting for Wayland compositors. |
| | `nvidia_drm.fbdev=1` | Direct kernel framebuffer for smooth boot transitions. |
| | `nvidia.NVreg_PreserveVideoMemoryAllocations=1` | Retains VRAM across suspend/resume without Wayland application crashes. |
| | `nvidia.NVreg_TemporaryFilePath=/var/tmp` | Uses fast NVMe storage for preserved VRAM dumps. |
| | `nvidia.NVreg_EnableStreamMemOPs=1` | Low-latency CUDA stream memory synchronization. |
| | `nvidia.NVreg_UsePageAttributeTable=1` | PAT page mapping optimization for write-combining. |
| | `nvidia.NVreg_RegistryDwords="OverrideMaxPerf=0x1"` | Forces full GPU P-state performance for LLM inference & rendering. |
| **CPU (Zen 4)** | `amd_pstate=active` | Autonomous hardware frequency scaling (`amd-pstate-epp`). |
| | `amd_pstate.prefcore=1` | Schedules single-threaded burst workloads onto the highest-binned silicon cores. |
| | `processor.max_cstate=5` | Limits deep sleep latency for real-time responsiveness. |
| | `idle=mwait` | Hardware-assisted thread idling. |
| | `rcu_nocbs=8-15` | Offloads RCU callbacks from performance threads to background workers. |
| **Memory** | `transparent_hugepage=always` | 2MB page allocation for high-throughput LLM workloads and compositor buffers. |
| | `zswap.enabled=1` | Fast compressed RAM cache before disk swapping. |
| | `zswap.compressor=zstd` | High-ratio compression with minimal CPU latency. |
| | `zswap.max_pool_percent=25` | Allocates up to ~15.5 GiB of RAM for compressed zswap pool. |
| | `zswap.shrinker_enabled=1` | Dynamically reclaims cold pages to NVMe swap. |
| | `psi=1` | Pressure Stall Information for kernel & daemon health monitoring. |
| **Latency** | `mitigations=off` | Disables speculative execution mitigations for peak IPC on single-tenant hardware. |
| | `nowatchdog` | Disables watchdog timer interrupts. |
| | `threadirqs` | Forces threaded IRQ handling for low-latency audio/video pipelines. |

---

## 3. Limine Bootloader Hierarchy (`/boot/limine.conf`)

Limine is configured with fallback and kernel variants:
1. **`CachyOS Server`** (Active Default): Running `7.1.5-1-cachyos-server` with full znver4 tuning.
2. **`CachyOS BORE`**: Burst-Oriented Response Enhancer scheduler kernel for real-time interactivity.
3. **`CachyOS Main`**: Upstream CachyOS kernel fallback.
4. **`EFI Fallback`**: Direct UEFI fallback binary.

---

## 4. Virtual Memory & Sysctl Tuning (`/etc/sysctl.d/`)

### `99-znver4-llm.conf`
```ini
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

---

## 5. Direct GPU & DRM Udev Permissions (`/etc/udev/rules.d/99-toxic-dri-permissions.rules`)

Grants seat and user ACL access to DRM and NVIDIA devices directly:
```udev
SUBSYSTEM=="drm", KERNEL=="card[0-9]*", GROUP="video", MODE="0660", TAG+="seat", TAG+="uaccess"
SUBSYSTEM=="drm", KERNEL=="renderD[0-9]*", GROUP="render", MODE="0666", TAG+="seat", TAG+="uaccess"
SUBSYSTEM=="nvidia", GROUP="video", MODE="0666"
SUBSYSTEM=="nvidiactl", GROUP="video", MODE="0666"
SUBSYSTEM=="nvidia-modeset", GROUP="video", MODE="0666"
SUBSYSTEM=="drm", KERNEL=="*", GROUP="render", MODE="0666", TAG+="uaccess"
```

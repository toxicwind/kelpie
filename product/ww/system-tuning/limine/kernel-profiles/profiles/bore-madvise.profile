# kernel profile: bore-madvise - A/B variant: single-variable THP test vs bore
# extracted from live /boot/limine.conf 2026-09-17 - edit this file, then render.sh
ENTRY_NAME="CachyOS BORE - znver4 LLM madvise"
DIR="CachyOS"
COMMENT="A/B variant - BORE kernel + full NVreg stack, THP madvise (vs always in bore)"
KERNEL_IMAGE="vmlinuz-linux-cachyos-bore"
UCODE_IMAGE="amd-ucode.img"
INITRAMFS_IMAGE="initramfs-linux-cachyos-bore.img"
CMDLINE_EXTRA='mitigations=off nowatchdog threadirqs nvidia_drm.modeset=1 nvidia_drm.fbdev=1 nvidia.NVreg_PreserveVideoMemoryAllocations=1 nvidia.NVreg_TemporaryFilePath=/var/tmp nvidia.NVreg_EnableStreamMemOPs=1 nvidia.NVreg_RegistryDwords=OverrideMaxPerf=0x1 processor.max_cstate=5 idle=mwait amd_pstate=active amd_pstate.prefcore=1 iommu=pt amd_iommu=on rcu_nocbs=8-15 transparent_hugepage=madvise pci=noaer pcie_aspm=off zswap.enabled=1 zswap.compressor=zstd zswap.max_pool_percent=25 zswap.shrinker_enabled=1 zswap.accept_threshold_percent=90 kvm_amd.avic=1 psi=1'

# kernel profile: main-nvreg
# extracted from live /boot/limine.conf 2026-09-17 - edit this file, then render.sh
ENTRY_NAME="CachyOS Main - NVreg bore opts (DP-1/DP-2 test)"
DIR="CachyOS"
COMMENT="additive test entry - Main kernel plus BORE NVreg opts"
KERNEL_IMAGE="vmlinuz-linux-cachyos"
UCODE_IMAGE="amd-ucode.img"
INITRAMFS_IMAGE="initramfs-linux-cachyos.img"
CMDLINE_EXTRA='mitigations=off nowatchdog threadirqs nvidia_drm.modeset=1 nvidia_drm.fbdev=1 nvidia.NVreg_PreserveVideoMemoryAllocations=1 nvidia.NVreg_TemporaryFilePath=/var/tmp nvidia.NVreg_EnableStreamMemOPs=1 nvidia.NVreg_RegistryDwords=OverrideMaxPerf=0x1 transparent_hugepage=always amd_pstate=active amd_pstate.prefcore=1 processor.max_cstate=5 idle=mwait iommu=pt amd_iommu=on rcu_nocbs=8-15 pci=noaer pcie_aspm=off zswap.enabled=1 zswap.compressor=zstd zswap.max_pool_percent=25 zswap.shrinker_enabled=1 zswap.accept_threshold_percent=90 kvm_amd.avic=1 psi=1'

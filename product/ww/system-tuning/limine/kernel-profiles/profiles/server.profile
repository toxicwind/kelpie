# kernel profile: server
# extracted from live /boot/limine.conf 2026-09-17 - edit this file, then render.sh
ENTRY_NAME="CachyOS Server"
DIR="CachyOS"
COMMENT=""
KERNEL_IMAGE="vmlinuz-linux-cachyos-server"
UCODE_IMAGE="amd-ucode.img"
INITRAMFS_IMAGE="initramfs-linux-cachyos-server.img"
CMDLINE_EXTRA='mitigations=off nowatchdog threadirqs nvidia_drm.modeset=1 nvidia_drm.fbdev=1 nvidia.NVreg_PreserveVideoMemoryAllocations=1 nvidia.NVreg_TemporaryFilePath=/var/tmp transparent_hugepage=always amd_pstate=active amd_pstate.prefcore=1 processor.max_cstate=5 idle=mwait iommu=pt amd_iommu=on rcu_nocbs=8-15 pci=noaer pcie_aspm=off zswap.enabled=1 zswap.compressor=zstd zswap.max_pool_percent=25 zswap.shrinker_enabled=1 zswap.accept_threshold_percent=90 kvm_amd.avic=1 psi=1'

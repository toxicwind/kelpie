# udev rules — system-tuning/udev

Files here are installed to `/etc/udev/rules.d/` by
`apply-system-tuning.sh` (udev section: plain `cp`, then
`udevadm control --reload-rules && udevadm trigger`).

## 30-zram.rules — intentional zero-byte mask

**This file is empty on purpose. Its existence IS the mask.**
The explanation lives here, not in the file — the file must stay
byte-exact zero length (asserted by
`system-tuning/tests/installer-staging-test.sh`).

`/usr/lib/udev/rules.d/30-zram.rules` is owned by the `cachyos-settings`
package (`1:1.4.0-1`, verified via `pacman -Qo`). It fires on every zram0
init and does two things:

```
SYSCTL{vm.swappiness}="150"
RUN+="/bin/sh -c 'echo N > /sys/module/zswap/parameters/enabled'"
```

That silently tramples this repo's hand-tuned sysctl config
(`vm.swappiness=60`, zswap enabled) on every boot. CachyOS assumes
"zram XOR zswap"; this box deliberately runs both (2026-09-21: zram0
62.4G zstd prio 100 + zswap enabled + 138.3G NVMe swap prio 10).

udev precedence: a same-named file in `/etc/udev/rules.d` overrides
`/usr/lib/udev/rules.d` (and `/run/udev/rules.d`). An empty file means
"no rules under this name" — the vendor rule never fires. The mask
survives `cachyos-settings` upgrades, unlike editing the vendor file
directly (which gets clobbered).

Why zero bytes and not comments: comments would still mask correctly,
but byte-exact emptiness is the strongest form of the statement — there
is nothing to misread, nothing to drift, and the installer test can
assert it with `stat -c%s` = 0.

Installed live on yote 2026-09-21 (verified: 0 bytes, root-owned,
`swappiness=60`, zswap `Y`).

Full evidence: `system-tuning/limine/kernel-profiles/anomaly-hunt-2026-09-21.md`
(lane 1: swappiness/zswap provenance).

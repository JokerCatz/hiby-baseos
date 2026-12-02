# 0033 - The flash, read and not written (2026-09-24)

Read-only `dd` of the first bytes of each MTD partition, `/proc/mtd`, and the stock OTA scripts.

| mtd | name | size | what the first bytes say |
|---|---|---|---|
| 0 | uboot | 512 KB | |
| 1 | kernel | 5 MB | uImage `Linux-4.4.94+`, 3.76 MB |
| 2 | rootfs | 45 MB | squashfs, 4394 inodes, **33.8 MB used**, made 2026-01-15 - the Jan 2026 stock, byte for byte the size in `ota_update.in` |
| 3 | kernel2 | 5 MB | uImage `Linux-4.4.94+`, a different build (3.75 MB, other CRC) |
| 4 | rootfs2 | 24 MB | squashfs, 1909 inodes, **10.6 MB used**, made 2025-07-23 |
| 5 | ota | 512 KB | text: `ota:kernel` at 0, `theme:2` at 0x20000 |
| 6 | userdata | 45 MB (truncated to the chip's end) | ubifs `/usr/data`, 35.8 MB, 25.4 MB free |

The chip is a 128 MB SPI NAND (`sfc_nand`, seven partitions).

**It is not an alternating A/B.** `ota_update.in` names its two images `kernel` and `rootfs`, and the
OTA scripts resolve those names through `/proc/mtd` - so an update always erases and rewrites mtd1
and mtd2 in place (`flash_erase`, then `nandwrite -m -p`). mtd3/mtd4 is a smaller, older system
that `bootmode.sh Recovery` selects by writing `ota:kernel2` into mtd5: a recovery bank, never the
target of an update. That is why the sizes differ (45 vs 24 MB) and why the current rootfs would not
fit the second bank.

`/usr/data` holds the stock player's state: its library database `usrlocal_media.db` (19.6 MB, the
bulk of what is used), `radio.db`, Bluetooth and Wi-Fi settings and pairings, `eq.ini`, region and
time zone, `user.ini`, `autoupdate/` (empty). One fifo, `hsh-tp`, is ours and stale.

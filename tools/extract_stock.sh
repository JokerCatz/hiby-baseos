#!/usr/bin/env bash
# Unpack a stock HiBy OS .upt into ./stock/<name>/ for local analysis (git-ignored).
# Needs: 7z (p7zip), unsquashfs (squashfs-tools).
#   tools/extract_stock.sh path/to/r3proii.upt [name]
# Stock images: https://github.com/hiby-modding/hiby_os_crack/tree/main/r3proii/firmware/original
#               or HiBy's official download page.
set -euo pipefail
upt="${1:?usage: $0 file.upt [name]}"
name="${2:-$(basename "$upt" .upt)}"
repo="$(cd "$(dirname "$0")/.." && pwd)"
out="$repo/stock/$name"
command -v 7z >/dev/null || { echo "need 7z"; exit 1; }
command -v unsquashfs >/dev/null || { echo "need unsquashfs"; exit 1; }
[ -e "$out" ] && { echo "$out exists; remove it first"; exit 1; }
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
( cd "$tmp" && 7z x -y "$(realpath "$upt")" >/dev/null )
mkdir -p "$out"
cat "$tmp"/ota_v0/rootfs.squashfs.* > "$tmp/rootfs.squashfs"
cat "$tmp"/ota_v0/xImage.* > "$out/xImage"
cp "$tmp"/ota_v0/ota_update.in "$out/" 2>/dev/null || true
unsquashfs -q -d "$out/rootfs" "$tmp/rootfs.squashfs" >/dev/null
echo "rootfs: $out/rootfs"
echo "kernel: $out/xImage"
# quick facts
r="$out/rootfs"
echo "--- init scripts:"; ls "$r/etc/init.d"
echo "--- config:"; grep -o '"version":"[^"]*"' "$r/usr/resource/config.json" 2>/dev/null || true
echo "--- md5 (compare with device snapshot misc.txt):"
( cd "$r" && md5sum usr/bin/hiby_player usr/bin/sys_server usr/bin/bluealsa usr/bin/hiby_player.sh )

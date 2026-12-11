#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
lab=$(cd "$here/.." && pwd)
out=$(realpath "$1")
root=$(realpath "$2")
mode=$3
case "$mode" in R00|R01|R02|R03) ;; *) exit 2;; esac
printf '%s  %s\n' aaa183cb110590bbaeec9d1a8288e4754c9d0a16b679f7427a084cb7a3b61629 "$root" | sha256sum -c -
# Retain known-working bootstrap BusyBox and loop helper, not its old disk/rootfs.
bash "$lab/prepare-platform.sh" "$out"
g="$out/guest"
sudo -n unsquashfs -no-xattrs -no-progress -processors 2 -d "$out/pogo-root" "$root"
src="$out/pogo-root"
mkdir -p "$out/elf" "$g/f07"
# Preserve real directory structure and native relative symlinks. Frozen from
# F07.01 physical ldd/maps; do not silently flatten /usr/lib into /lib.
rm -rf "$g/lib" "$g/usr" "$g/sbin"
mkdir -p "$g/lib" "$g/usr/lib" "$g/sbin"
objects=(
  sbin/init sbin/procd
  lib/libc.so lib/libgcc_s.so.1 lib/libubox.so.20260213
  lib/libubus.so.20251202 lib/libblobmsg_json.so.20260213
  lib/libjson_script.so.20260213 usr/lib/libjson-c.so.5.4.0
  usr/lib/libudebug.so
)
aliases=(lib/ld-musl-arm.so.1 usr/lib/libjson-c.so.5)
printf '%s\n' "${objects[@]}" > "$g/f07/objects"
for p in "${objects[@]}" "${aliases[@]}"; do
    cp -a "$src/$p" "$g/$p"
    printf '%s: ' "$p"
    ls -l "$src/$p"
    if [[ -L "$src/$p" ]]; then
        readlink "$src/$p"
    fi
    sha256sum "$src/$p" "$g/$p"
    readelf -W -h -l -d -A "$src/$p" > "$out/elf/${p//\//_}.txt"
done
# Additional actual live root identities (not copied to RAM closure).
for p in bin/busybox sbin/ubusd; do
    sha256sum "$src/$p"
    readelf -W -h -l -d -A "$src/$p" > "$out/elf/${p//\//_}.txt"
done
sha256sum "$g/bin/busybox" "$g/bin/loop-lab"
readelf -W -h -l -d -A "$g/bin/busybox" > "$out/elf/bootstrap-busybox.txt"
printf '%s\n' "$mode" > "$g/f07/mode"
install -m 0755 "$here/init" "$g/init"
for f in stage2 collect stable S99zz-f07 K90umount mount_root 01_f07-observe procd-wrapper; do
    install -m 0755 "$here/$f" "$g/f07/$f"
done
# Fresh independent storage. Never use old template disk or host device.
rm -f "$out/lab-fat.img" "$out/overlay.img"
truncate -s 96M "$out/lab-fat.img"
mkfs.fat -F 32 -n BOOT "$out/lab-fat.img"
truncate -s 32M "$out/overlay.img"
mkfs.ext4 -F -m 0 "$out/overlay.img"
mmd -i "$out/lab-fat.img" ::/openwrt
mcopy -i "$out/lab-fat.img" "$root" ::/openwrt/pogowrt.squashfs
mcopy -i "$out/lab-fat.img" "$out/overlay.img" ::/openwrt/overlay.img
mdir -i "$out/lab-fat.img" ::/openwrt
(cd "$g" && find . -print0 | sort -z | cpio --null -o -H newc --owner=0:0) | gzip -n > "$out/initramfs.cpio.gz"
sha256sum "$root" "$out/initramfs.cpio.gz" "$out/lab-fat.img" "$out/overlay.img" > "$out/f07-before.sha256"
cat "$out/f07-before.sha256"

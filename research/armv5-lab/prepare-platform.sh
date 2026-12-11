#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
out=$(realpath "$1")
repo=$(cd "$here/../.." && pwd)
mkdir -p "$out/openwrt" "$out/guest" "$out/guest-extract"
# Reuse already verified N01/N02 scripts without changing them.
bash "$repo/research/exitrd/experiments/fetch-native-input.sh" "$out/openwrt"
printf '%s  %s\n' 6e7b504e77ef2f9cf076b5b10aa36304eb9e5faa330daf98eeb7ba9b6fbe6bdf \
    "$out/openwrt/input/root.squashfs" | sha256sum -c -
python3 "$repo/research/exitrd/experiments/native-elf-closure.py" "$out/openwrt/source-root" "$out/openwrt"
unsquashfs -no-xattrs -no-progress -processors 2 -d "$out/guest-extract" \
    "$out/openwrt/input/root.squashfs" bin/busybox
g="$out/guest"
mkdir -p "$g"/{bin,sbin,lib,proc,sys,dev,etc,storage/boot,storage/rom,storage/upper,sysroot}
cp -p "$out/guest-extract/bin/busybox" "$g/bin/busybox"
cp -a "$out/openwrt/runtime/lib/." "$g/lib/"
cp "$here/init-q01-q06" "$g/init"
chmod 0755 "$g/init"
ln -s busybox "$g/bin/sh"
ln -s /proc/self/mounts "$g/etc/mtab"
arm-linux-gnueabi-gcc -march=armv5te -mfloat-abi=soft -Os -Wall -Wextra -Werror \
    -static "$here/loop-lab.c" -o "$g/bin/loop-lab"
readelf -h -l -d -A "$g/bin/busybox" "$g/bin/loop-lab"
sha256sum "$g/bin/busybox" "$g/lib/ld-musl-arm.so.1" "$g/bin/loop-lab" | tee "$out/guest-input.sha256"
# A static console node is needed before the guest mounts devtmpfs.
sudo -n mknod "$g/dev/console" c 5 1
sudo -n chmod 0600 "$g/dev/console"
(cd "$g" && find . -print0 | sort -z | cpio --null -o -H newc --owner=0:0) | gzip -n > "$out/initramfs.cpio.gz"
truncate -s 64M "$out/lab-fat.img"
mkfs.fat -F 32 -n ARMV5LAB "$out/lab-fat.img"
truncate -s 16M "$out/overlay.img"
mkfs.ext4 -F -m 0 "$out/overlay.img"
mcopy -i "$out/lab-fat.img" "$out/openwrt/input/root.squashfs" ::/pogowrt.squashfs
mcopy -i "$out/lab-fat.img" "$out/overlay.img" ::/overlay.img
mdir -i "$out/lab-fat.img" ::
sha256sum "$out/initramfs.cpio.gz" "$out/lab-fat.img" "$out/overlay.img" | tee "$out/preboot.sha256"

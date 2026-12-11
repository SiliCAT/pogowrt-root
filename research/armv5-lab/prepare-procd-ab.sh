#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
out=$(realpath "$1")
mode=$2
[[ "$mode" == A || "$mode" == B ]]
# Keep the previously accepted preparation workflow unchanged.
bash "$here/prepare-platform.sh" "$out"
g="$out/guest"
mkdir -p "$g/lab/rc.d" "$g/lab/init.d"
cp -p "$out/openwrt/runtime/sbin/procd" "$g/sbin/procd"
cp "$here/procd-ab/init" "$g/init"
cp "$here/procd-ab/stage2" "$g/stage2"
cp "$here/procd-ab/audit.sh" "$g/lab/audit.sh"
cp "$here/procd-ab/inittab" "$g/lab/inittab"
cp "$here/procd-ab/S10lab" "$g/lab/rc.d/S10lab"
cp "$here/procd-ab/K10lab" "$g/lab/rc.d/K10lab"
chmod 0755 "$g/init" "$g/stage2" "$g/lab/audit.sh" "$g/lab/rc.d/"*
printf '%s\n' "$mode" > "$g/lab/mode"
arm-linux-gnueabi-gcc -march=armv5te -mfloat-abi=soft -Os -Wall -Wextra -Werror \
    -static "$here/procd-ab/audit-maps.c" -o "$g/bin/audit-maps"
printf '%s  %s\n' 8cdb52b93c4a70d138e4fd397f9e3e6a2ad8268c6257790be9c8ffd4a104f45a "$g/sbin/procd" | sha256sum -c -
sha256sum "$g/bin/audit-maps" "$g/sbin/procd"
(cd "$g" && find . -print0 | sort -z | cpio --null -o -H newc --owner=0:0) | gzip -n > "$out/initramfs.cpio.gz"
sha256sum "$out/initramfs.cpio.gz" "$out/lab-fat.img" > "$out/ab-preboot.sha256"

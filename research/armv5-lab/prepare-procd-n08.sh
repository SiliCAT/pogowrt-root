#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
out=$(realpath "$1")
case "$2" in native|storage-control) ;; *) exit 1;; esac
# Reuse the accepted N07 build and all fixed inputs.
bash "$here/prepare-procd-n07.sh" "$out" B
g="$out/guest"
arm-linux-gnueabi-gcc -march=armv5te -mfloat-abi=soft -Os -Wall -Wextra -Werror \
    -static "$here/procd-n08/n08-helper.c" -o "$g/bin/n07-helper"
if [[ "$2" == native ]]; then
    install -m 0755 "$here/procd-n08/stage2" "$g/stage2"
    install -m 0755 "$here/procd-n08/audit.sh" "$g/lab/audit.sh"
else
    install -m 0755 "$here/procd-n08/init-storage-control" "$g/init"
fi
sha256sum "$g/bin/n07-helper" "$g/sbin/procd"
(cd "$g" && find . -print0 | sort -z | cpio --null -o -H newc --owner=0:0) | gzip -n > "$out/initramfs.cpio.gz"
sha256sum "$out/initramfs.cpio.gz" "$out/overlay.img" > "$out/n08-immutable.sha256"
sha256sum "$out/lab-fat.img" "$out/overlay.img" "$out/openwrt/input/root.squashfs" > "$out/n08-storage-before.sha256"
cat "$out/n08-storage-before.sha256"

#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
out=$(realpath "$1")
case "$2" in A|B) mode=$2;; mechanisms) mode=B;; *) exit 1;; esac
bash "$here/prepare-procd-ab.sh" "$out" "$mode"
g="$out/guest"
arm-linux-gnueabi-gcc -march=armv5te -mfloat-abi=soft -Os -Wall -Wextra -Werror \
    -static "$here/procd-n07/n07-helper.c" -o "$g/bin/n07-helper"
if [[ "$2" == mechanisms ]]; then
    install -m 0755 "$here/procd-n07/init-mechanisms" "$g/init"
else
    install -m 0755 "$here/procd-n07/audit.sh" "$g/lab/audit.sh"
    install -m 0755 "$here/procd-n07/K10lab" "$g/lab/rc.d/K10lab"
fi
sha256sum "$g/bin/n07-helper" "$g/sbin/procd"
(cd "$g" && find . -print0 | sort -z | cpio --null -o -H newc --owner=0:0) | gzip -n > "$out/initramfs.cpio.gz"
sha256sum "$out/initramfs.cpio.gz" "$out/lab-fat.img" > "$out/ab-preboot.sha256"

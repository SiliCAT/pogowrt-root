#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$(realpath "$1")
mode=$3
action=$4
case "$action" in baseline|exit) ;; *) exit 2;; esac
bash "$here/prepare.sh" "$out" "$2" "$mode"
g="$out/guest"
arm-linux-gnueabi-gcc -march=armv5te -mfloat-abi=soft -Os -Wall -Wextra -Werror \
    -static "$here/exit-lab.c" -o "$g/bin/f07-exit-lab"
install -m 0755 "$here/K90exit" "$g/f07/K90umount"
printf '%s\n' "$action" > "$g/f07/action"
# Run isolated reference probes before the existing stable observations.
mv "$g/f07/stable" "$g/f07/stable-original"
install -m 0755 "$here/stable-exit" "$g/f07/stable"
(cd "$g" && find . -print0 | sort -z | cpio --null -o -H newc --owner=0:0) | gzip -n > "$out/initramfs.cpio.gz"
sha256sum "$g/bin/f07-exit-lab" "$out/initramfs.cpio.gz" | tee "$out/f07-exit-input.sha256"

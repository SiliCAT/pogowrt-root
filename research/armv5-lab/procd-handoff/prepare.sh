#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
out=$(realpath "$1")
build=$(realpath "$2")
case_id=$3
case "$case_id" in
    10A) binary=original; mode=disabled;;
    10B) binary=rebuilt; mode=disabled;;
    10C) binary=handoff; mode=disabled;;
    20L-R) binary=handoff; mode=late;;
    20E-R) binary=handoff; mode=early;;
    *) exit 2;;
esac
mkdir -p "$out"
(cd "$build" && sha256sum -c SHA256SUMS)
g="$out/guest"
test ! -e "$g"
sudo -n unsquashfs -no-xattrs -no-progress -processors 2 -d "$g" "$build/root.squashfs"
sudo -n mkdir -p "$g/lab/rc.d" "$g/lab/init.d" "$g/dev" "$g/proc" "$g/sys"
sudo -n rm -rf "$g/etc/hotplug.d"
sudo -n mkdir "$g/etc/hotplug.d"
sudo -n install -m 0755 "$build/procd/$binary/procd" "$g/sbin/procd"
sudo -n install -m 0755 "$build/management/handoff-controller" "$g/phr-controller"
sudo -n install -m 0755 "$here/guest-init" "$g/init"
sudo -n install -m 0755 "$here/audit.sh" "$g/lab/audit.sh"
sudo -n install -m 0755 "$here/S10lab" "$g/lab/rc.d/S10lab"
sudo -n install -m 0755 "$here/K10lab" "$g/lab/rc.d/K10lab"
sudo -n install -m 0644 "$here/inittab" "$g/etc/inittab"
if [[ ! -c "$g/dev/console" ]]; then sudo -n mknod "$g/dev/console" c 5 1; fi
printf '%s\n' "$mode" > "$out/mode.txt"
printf '%s\n' "$case_id" > "$out/case.txt"
sha256sum "$g/sbin/procd" "$g/phr-controller" > "$out/guest-input.sha256"
(cd "$g"; sudo -n find . -print0 | sort -z | sudo -n cpio --null -o -H newc --owner=0:0) | gzip -n > "$out/initramfs.cpio.gz"
sha256sum "$out/initramfs.cpio.gz" > "$out/initramfs.sha256"

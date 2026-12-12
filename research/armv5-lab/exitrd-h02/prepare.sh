#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
out=$(realpath "$1")
case_id=$2
image="$out/rootfs/pogowrt/pogowrt-root-aligned.squashfs"
kernel="$out/kernel"
delivery="$out/delivery"
case "$case_id" in A|B|C|D|E|F) ;; *) exit 2;; esac
(cd "$delivery"; sha256sum -c SHA256SUMS)
printf '%s  %s\n' 409780014fc43ae8a1f25d05b5243b262e4c2fcfcc23d3ba7cde98b9923365e4 "$delivery/boot/init" \
 f8f6b586c837a423071ba4f97326472a41c1925bb7f40f041d4a10da2dcc4ca6 "$delivery/boot/exitrd-bootstrap.tar.gz" \
 aaa183cb110590bbaeec9d1a8288e4754c9d0a16b679f7427a084cb7a3b61629 "$image" | sha256sum -c -
sudo -n unsquashfs -no-xattrs -no-progress -processors 2 -d "$out/source-root" "$image"
# Only the early lab initramfs gets the original OpenWrt loader closure.
python3 - "$here/../../../layouts/single-fat-loop-exitrd/build-runtime.py" "$out/source-root" "$image" "$out/early" <<'PY'
import importlib.util, sys
from pathlib import Path
spec = importlib.util.spec_from_file_location("runtime", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
m.TOOLS += ("/sbin/insmod", "/sbin/modprobe")
m.build(Path(sys.argv[2]), Path(sys.argv[3]), Path(sys.argv[4]))
PY
g="$out/guest"
mkdir "$g"
cp -a "$out/early/root/." "$g/"
# H01 uses uname by name in the early initramfs, not the RAM bundle.
if [[ ! -e "$g/bin/uname" && ! -L "$g/bin/uname" ]]; then ln -s busybox "$g/bin/uname"; fi
mkdir -p "$g"/{dev,proc,sys,boot}
sudo -n mknod "$g/dev/console" c 5 1
sudo -n chmod 0600 "$g/dev/console"
install -m 0755 "$here/adapter" "$g/init"
printf '%s\n' "$case_id" > "$g/h02-case"
if [[ "$case_id" != A ]]; then
    release=$(cat "$kernel/kernelrelease")
    test "$release" = 6.12.71-armv5lab-h02
    root="$kernel/modules-root"
    dest="$g/lib/modules/$release"
    mkdir -p "$dest"
    # The matching host dependency plan determines the early closure.
    # OpenWrt uses a flat module directory; do not copy physical .ko files.
    for mod in loop ext4; do
        modprobe -d "$root" -S "$release" --show-depends "$mod"
    done | tee "$out/module-plan.txt"
    awk '$1=="insmod"{print $2}' "$out/module-plan.txt" | sort -u > "$out/module-paths.txt"
    test -s "$out/module-paths.txt"
    while IFS= read -r f; do
        test -f "$f"
        test ! -e "$dest/${f##*/}"
        cp "$f" "$dest/"
    done < "$out/module-paths.txt"
    test -f "$dest/loop.ko" && test -f "$dest/ext4.ko"
    (cd "$dest"; sha256sum *.ko) > "$out/modules-before.sha256"
    test -f "$dest/crc32c_generic.ko"
    case "$case_id" in
        C) rm "$dest/loop.ko";;
        D) rm "$dest/ext4.ko";;
        F) rm "$dest/crc32c_generic.ko";;
    esac
    (cd "$dest"; sha256sum *.ko) > "$out/modules-actual.sha256"
fi
(cd "$g"; find . -print0 | sort -z | cpio --null -o -H newc --owner=0:0) | gzip -n > "$out/initramfs.cpio.gz"
truncate -s 96M "$out/lab-fat.img"
mkfs.fat -F 32 -n BOOT "$out/lab-fat.img"
truncate -s 32M "$out/overlay.img"
mkfs.ext4 -F -m 0 "$out/overlay.img"
mmd -i "$out/lab-fat.img" ::/boot ::/openwrt
mcopy -i "$out/lab-fat.img" "$delivery/boot/init" ::/boot/init
mcopy -i "$out/lab-fat.img" "$delivery/boot/exitrd-bootstrap.tar.gz" ::/boot/exitrd-bootstrap.tar.gz
mcopy -i "$out/lab-fat.img" "$image" ::/openwrt/pogowrt.squashfs
mcopy -i "$out/lab-fat.img" "$out/overlay.img" ::/openwrt/overlay.img
sha256sum "$out/lab-fat.img" > "$out/fat-before.sha256"
sha256sum "$out/initramfs.cpio.gz" > "$out/initramfs.sha256"

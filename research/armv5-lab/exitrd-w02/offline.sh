#!/usr/bin/env bash
set -uo pipefail
export LC_ALL=C
out=$(realpath "$1")
observe() {
    local name=$1 rc=0; shift
    "$@" > "$out/$name.log" 2>&1 || rc=$?
    cat "$out/$name.log"
    printf '%s_RC=%s\n' "$name" "$rc" | tee -a "$out/offline-rc.txt"
}
observe fat-fsck fsck.fat -n "$out/lab-fat.img"
observe extract-init mcopy -i "$out/lab-fat.img" ::/boot/init "$out/boot-init.offline"
observe extract-package mcopy -i "$out/lab-fat.img" ::/boot/exitrd-bootstrap.tar.gz "$out/package.offline"
observe extract-ext4 mcopy -i "$out/lab-fat.img" ::/openwrt/overlay.img "$out/overlay.offline.img"
observe extract-root mcopy -i "$out/lab-fat.img" ::/openwrt/pogowrt.squashfs "$out/root.offline.squashfs"
observe compare-init cmp "$out/delivery/boot/init" "$out/boot-init.offline"
observe compare-package cmp "$out/delivery/boot/exitrd-bootstrap.tar.gz" "$out/package.offline"
observe compare-root cmp "$out/rootfs/pogowrt/pogowrt-root-aligned.squashfs" "$out/root.offline.squashfs"
observe ext4-fsck e2fsck -f -n "$out/overlay.offline.img"
observe ext4-superblock dumpe2fs -h "$out/overlay.offline.img"
observe marker-extract debugfs -R "dump /p1-root/upper/exitrd-native-marker $out/marker.offline" "$out/overlay.offline.img"
printf '%s\n' 'ExitRD F05.06 native marker' > "$out/marker.expected"
observe marker-compare cmp "$out/marker.expected" "$out/marker.offline"
for p in .exitrd sbin/exitrd sbin/reboot sbin/halt sbin/poweroff sbin/mount_root; do
    observe "upper-$(echo "$p" | tr / _)" debugfs -R "stat /p1-root/upper/$p" "$out/overlay.offline.img"
done
observe hashes sha256sum "$out/boot-init.offline" "$out/package.offline" "$out/root.offline.squashfs" "$out/overlay.offline.img"

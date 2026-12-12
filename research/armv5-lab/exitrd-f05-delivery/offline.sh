#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
out=$(realpath "$1")
rc=0
observe() {
    local name=$1 result=0
    shift
    "$@" > "$out/$name.log" 2>&1 || result=$?
    cat "$out/$name.log"
    printf '%s_RC=%s\n' "$name" "$result" | tee -a "$out/offline-rc.txt"
    if ((result!=0)); then rc=1; fi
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
if grep -qw needs_recovery "$out/ext4-superblock.log" || ! grep -Eq '^Filesystem state:[[:space:]]+clean$' "$out/ext4-superblock.log"; then rc=1; fi
observe marker-extract debugfs -R "dump /p1-root/upper/exitrd-native-marker $out/marker.offline" "$out/overlay.offline.img"
printf '%s\n' 'ExitRD F05.06 native marker' > "$out/marker.expected"
observe marker-compare cmp "$out/marker.expected" "$out/marker.offline"
observe hashes sha256sum "$out/boot-init.offline" "$out/package.offline" "$out/root.offline.squashfs" "$out/overlay.offline.img"
if ((rc==0)); then echo F05_OFFLINE_GATE=PASS; else echo F05_OFFLINE_GATE=FAIL; fi
exit "$rc"

#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
out=$(realpath "$1")
kernel=$(realpath "$2")
case_id=$3
limit=480
throttle=
case "$case_id" in B01) throttle=",bps_wr=262144";; B02|B03) limit=240;; B04) ;; *) exit 2;; esac
if timeout --kill-after=10s "${limit}s" qemu-system-arm \
    -M versatilepb -cpu arm926 -m 128M -accel tcg \
    -display none -serial stdio -monitor none -nic none \
    -kernel "$kernel/zImage" -dtb "$kernel/versatile-pb.dtb" \
    -initrd "$out/initramfs.cpio.gz" \
    -drive "file=$out/lab-fat.img,if=scsi,format=raw,cache=writeback$throttle" \
    -append 'console=ttyAMA0,115200 rdinit=/init panic=1 exitrd.lab=1' -no-reboot \
    </dev/null 2>&1 | tee "$out/serial.log"; then qrc=0; else qrc=$?; fi
printf 'QEMU_RC=%s\n' "$qrc" | tee "$out/qemu-exit.txt"
observe() {
    local name=$1 rc=0
    shift
    "$@" > "$out/$name.log" 2>&1 || rc=$?
    cat "$out/$name.log"
    printf '%s_RC=%s\n' "$name" "$rc" | tee -a "$out/offline-rc.txt"
}
observe fat-fsck fsck.fat -n "$out/lab-fat.img"
observe extract-init mcopy -i "$out/lab-fat.img" ::/boot/init "$out/boot-init.offline"
observe extract-package mcopy -i "$out/lab-fat.img" ::/boot/exitrd-bootstrap.tar.gz "$out/package.offline"
observe extract-ext4 mcopy -i "$out/lab-fat.img" ::/openwrt/overlay.img "$out/overlay.offline.img"
observe extract-root mcopy -i "$out/lab-fat.img" ::/openwrt/pogowrt.squashfs "$out/root.offline.squashfs"
observe ext4-fsck e2fsck -f -n "$out/overlay.offline.img"
observe ext4-superblock dumpe2fs -h "$out/overlay.offline.img"
observe marker debugfs -R "cat /p1-root/upper/exitrd-native-marker" "$out/overlay.offline.img"
if [[ "$case_id" == B01 ]]; then
    observe writer-dump debugfs -R "dump /p1-root/upper/exitrd-write.bin $out/writer.offline.bin" "$out/overlay.offline.img"
    observe writer-size stat -c '%s' "$out/writer.offline.bin"
    observe writer-hash sha256sum "$out/writer.offline.bin"
fi
observe hashes sha256sum "$out/boot-init.offline" "$out/package.offline" "$out/overlay.offline.img" "$out/root.offline.squashfs" "$out/lab-fat.img"
exit "$qrc"

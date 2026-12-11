#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
out=$(realpath "$1")
kernel=$(realpath "$2")
if timeout --kill-after=10s 240s qemu-system-arm \
    -M versatilepb -cpu arm926 -m 128M -accel tcg \
    -display none -serial stdio -monitor none -nic none \
    -kernel "$kernel/zImage" -dtb "$kernel/versatile-pb.dtb" \
    -initrd "$out/initramfs.cpio.gz" \
    -drive "file=$out/lab-fat.img,if=scsi,format=raw,cache=writeback" \
    -append 'console=ttyAMA0,115200 rdinit=/init panic=1' -no-reboot \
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
observe extract-ext4 mcopy -i "$out/lab-fat.img" ::/overlay.img "$out/overlay.offline.img"
observe extract-squash mcopy -i "$out/lab-fat.img" ::/pogowrt.squashfs "$out/root.offline.squashfs"
observe extract-runtime mcopy -i "$out/lab-fat.img" ::/runtime.tar.gz "$out/runtime.offline.tar.gz"
observe ext4-fsck e2fsck -f -n "$out/overlay.offline.img"
observe ext4-superblock dumpe2fs -h "$out/overlay.offline.img"
observe hashes sha256sum "$out/root.offline.squashfs" "$out/runtime.offline.tar.gz"
exit "$qrc"

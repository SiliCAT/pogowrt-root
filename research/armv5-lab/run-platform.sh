#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
out=$(realpath "$1")
kernel=$(realpath "$2")
qemu-system-arm --version
qemu-system-arm -machine help | grep versatile
qemu-system-arm -cpu help | grep arm926
cat "$kernel/kernelrelease"
(cd "$kernel" && sha256sum -c SHA256SUMS)
# The sole writable disk is a newly generated regular file. No network, no host device.
if timeout --kill-after=10s 300s qemu-system-arm \
    -M versatilepb -cpu arm926 -m 128M -accel tcg \
    -display none -serial stdio -monitor none -nic none \
    -kernel "$kernel/zImage" -dtb "$kernel/versatile-pb.dtb" \
    -initrd "$out/initramfs.cpio.gz" \
    -drive "file=$out/lab-fat.img,if=scsi,format=raw,cache=writeback" \
    -append 'console=ttyAMA0,115200 rdinit=/init panic=1' -no-reboot \
    </dev/null 2>&1 | tee "$out/serial.log"; then rc=0; else rc=$?; fi
echo "QEMU_RC=$rc"
printf '%s\n' "$rc" > "$out/qemu-exit-code.txt"
# Always obtain independent offline observations after QEMU exits.
if fsck.fat -n "$out/lab-fat.img" > "$out/fat-fsck.log" 2>&1; then fat_rc=0; else fat_rc=$?; fi
cat "$out/fat-fsck.log"
echo "FAT_FSCK_RC=$fat_rc"
mcopy -i "$out/lab-fat.img" ::/overlay.img "$out/overlay.offline.img"
mcopy -i "$out/lab-fat.img" ::/pogowrt.squashfs "$out/root.offline.squashfs"
if e2fsck -f -n "$out/overlay.offline.img" > "$out/ext4-fsck.log" 2>&1; then ext_rc=0; else ext_rc=$?; fi
cat "$out/ext4-fsck.log"
echo "EXT4_FSCK_RC=$ext_rc"
debugfs -R 'cat /upper/qemu-marker' "$out/overlay.offline.img" > "$out/marker.offline"
cat "$out/marker.offline"
sha256sum "$out/root.offline.squashfs" "$out/overlay.offline.img" "$out/lab-fat.img"
# These are explicit active experiment assertions, not build observation gates.
[[ "$rc" == 0 && "$fat_rc" == 0 && "$ext_rc" == 0 ]]
for marker in Q03_PID1_BOOTED=YES Q04_ORIGINAL_BUSYBOX_EXECUTED=YES \
    Q05_STORAGE_RW=YES Q05_OVERLAY_UPPER_RO=YES Q05_FAT_RO=YES Q05_STORAGE_RELEASED=YES Q06_GUEST_READY_FOR_REBOOT=YES; do
    tr -d '\r' < "$out/serial.log" | grep -Fx "$marker"
done
grep -F 'LOOP_DETACHED=/dev/loop0 ' "$out/serial.log"
grep -F 'LOOP_DETACHED=/dev/loop1 ' "$out/serial.log"
grep -F 'Restarting system' "$out/serial.log"
if grep -E 'QLAB_FAILED=|Kernel panic' "$out/serial.log"; then exit 1; fi
cmp "$out/root.offline.squashfs" "$out/openwrt/input/root.squashfs"
printf 'ARMv5 QEMU platform admission marker\n' | cmp - "$out/marker.offline"
echo Q06_OFFLINE_INTEGRITY=YES

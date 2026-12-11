#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
out=$(realpath "$1")
kernel=$(realpath "$2")
mode=$3
[[ "$mode" == native || "$mode" == storage-control ]]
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
dumpe2fs -h "$out/overlay.offline.img" > "$out/ext4-superblock.log" 2>&1
cat "$out/ext4-superblock.log"
debugfs -R 'cat /upper/n08-marker' "$out/overlay.offline.img" > "$out/marker.offline"
cat "$out/marker.offline"
sha256sum "$out/root.offline.squashfs" "$out/overlay.offline.img" "$out/lab-fat.img"
sha256sum -c "$out/n08-immutable.sha256"
sha256sum "$out/root.offline.squashfs" "$out/overlay.offline.img" "$out/lab-fat.img" > "$out/n08-storage-after.sha256"
# These are explicit active experiment assertions, not build observation gates.
[[ "$rc" == 0 && "$fat_rc" == 0 && "$ext_rc" == 0 ]]
grep -E '^Filesystem state:[[:space:]]+clean[[:space:]]*$' "$out/ext4-superblock.log"
features=$(grep '^Filesystem features:' "$out/ext4-superblock.log")
[[ " $features " != *" needs_recovery "* ]]
echo N08_EXT4_CLEAN=YES
tr -d '\r' < "$out/serial.log" > "$out/serial.normalized.log"
if [[ "$mode" == native ]]; then
    markers=(N_MODE=B N08_PERSISTENT_LAYOUT=YES N_FORWARD_PIVOT=YES N_PROCD_EXEC_REQUESTED=YES
        N_SYSINIT=YES N_RUNNING_CASE=B N_SERVICE_STARTED=YES N08_PERSISTENT_WRITE=YES
        N_EXPECTED_ELF_MAPPED=YES N_EXE_EXPECTED=YES N_SERVICE_STOPPED=YES N_AUDIT_COMPLETE=YES
        N07_IDLE_RAM=YES N_SHUTDOWN_SCRIPT=YES N07_UBUS_QUERY_RC=0 N07_UBUSD_STOPPED=YES
        N07_LIVE_DEV_MOVED=YES N07_REVERSE_PIVOT=YES N07_PID1_CONSOLE_CONTINUOUS=YES
        N08_OVERLAY_UPPER_RO=YES N07_OLDROOT_RELEASED=YES N08_BACKING_MARKER=YES
        N08_BOTH_LOOPS_DETACHED=YES N08_FAT_RO=YES N08_STORAGE_RELEASED=YES
        N07_PID1_MAPS_CONTINUOUS=YES N07_NATIVE_K_COMPLETE=YES N08_NATIVE_K_COMPLETE=YES)
else
    markers=(Q03_PID1_BOOTED=YES Q04_ORIGINAL_BUSYBOX_EXECUTED=YES Q05_STORAGE_RW=YES
        Q05_OVERLAY_UPPER_RO=YES N08_FAT_BUSY_WITH_RW_LOOP=YES
        Q05_FAT_RO=YES Q05_STORAGE_RELEASED=YES Q06_GUEST_READY_FOR_REBOOT=YES)
fi
for marker in "${markers[@]}"; do grep -Fx "$marker" "$out/serial.normalized.log"; done
grep -F 'LOOP_DETACHED=/dev/loop0 ' "$out/serial.log"
grep -F 'LOOP_DETACHED=/dev/loop1 ' "$out/serial.log"
grep -F 'Restarting system' "$out/serial.log"
if grep -E 'QLAB_FAILED=|N07_FAILED=|N_BOOT_FAILED=|N_AUDIT_FAILED=|Kernel panic|Rebooting as procd has crashed' "$out/serial.log"; then exit 1; fi
cmp "$out/root.offline.squashfs" "$out/openwrt/input/root.squashfs"
printf 'N08 persistent ARMv5 marker\n' | cmp - "$out/marker.offline"
echo N08_OFFLINE_INTEGRITY=YES
echo N08_CASE_COMPLETE=YES

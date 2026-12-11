#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
out=$(realpath "$1")
kernel=$(realpath "$2")
mode=$3
[[ "$mode" == A || "$mode" == B || "$mode" == mechanisms ]]
(cd "$kernel" && sha256sum -c SHA256SUMS)
if timeout --kill-after=10s 240s qemu-system-arm \
    -M versatilepb -cpu arm926 -m 128M -accel tcg \
    -display none -serial stdio -monitor none -nic none \
    -kernel "$kernel/zImage" -dtb "$kernel/versatile-pb.dtb" \
    -initrd "$out/initramfs.cpio.gz" \
    -drive "file=$out/lab-fat.img,if=scsi,format=raw,readonly=on" \
    -append 'console=ttyAMA0,115200 rdinit=/init panic=1' -no-reboot \
    </dev/null 2>&1 | tee "$out/serial.log"; then rc=0; else rc=$?; fi
echo "QEMU_RC=$rc"
printf '%s\n' "$rc" > "$out/qemu-exit-code.txt"
# Disk is read-only; exact before/after identity is stronger than fsck alone.
sha256sum -c "$out/ab-preboot.sha256"
if fsck.fat -n "$out/lab-fat.img" > "$out/fat-fsck.log" 2>&1; then fat_rc=0; else fat_rc=$?; fi
cat "$out/fat-fsck.log"
echo "FAT_FSCK_RC=$fat_rc"
[[ "$rc" == 0 && "$fat_rc" == 0 ]]
tr -d '\r' < "$out/serial.log" > "$out/serial.normalized.log"
if [[ "$mode" == mechanisms ]]; then
    markers=(N07_WATCH_ONLY_UMOUNT=YES N07_CONSOLE_MOVE_CONTROL=YES N07_MECHANISMS_COMPLETE=YES)
else
    markers=("N_MODE=$mode" N_FORWARD_PIVOT=YES N_PROCD_EXEC_REQUESTED=YES N_SYSINIT=YES
        "N_RUNNING_CASE=$mode" N_SERVICE_STARTED=YES N_EXPECTED_ELF_MAPPED=YES N_EXE_EXPECTED=YES
        N_SERVICE_STOPPED=YES N_AUDIT_COMPLETE=YES N07_IDLE_RAM=YES N_SHUTDOWN_SCRIPT=YES
        N07_UBUSD_STOPPED=YES N07_LIVE_DEV_MOVED=YES N07_REVERSE_PIVOT=YES
        N07_PID1_CONSOLE_CONTINUOUS=YES N07_PID1_MAPS_CONTINUOUS=YES N07_NATIVE_K_COMPLETE=YES)
    if [[ "$mode" == B ]]; then markers+=(N07_OLDROOT_RELEASED=YES); else markers+=(N07_NEGATIVE_OLDROOT_BUSY=YES); fi
fi
for marker in "${markers[@]}"; do grep -Fx "$marker" "$out/serial.normalized.log"; done
grep -F 'Restarting system' "$out/serial.normalized.log"
if grep -E 'N07_FAILED=|N_BOOT_FAILED=|N_AUDIT_FAILED=|Kernel panic|Rebooting as procd has crashed' "$out/serial.normalized.log"; then exit 1; fi
echo N07_CASE_COMPLETE=YES

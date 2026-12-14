#!/usr/bin/env bash
set -euo pipefail
out=$(realpath "$1")
kernel=$(realpath "$2")
mode=$(cat "$out/mode.txt")
case "$mode" in disabled|late|early) ;; *) exit 2;; esac
(cd "$kernel" && sha256sum -c SHA256SUMS)
set +e
timeout --kill-after=10s 100s qemu-system-arm \
    -M versatilepb -cpu arm926 -m 128M -accel tcg \
    -display none -serial stdio -monitor none -nic none \
    -kernel "$kernel/zImage" -dtb "$kernel/versatile-pb.dtb" \
    -initrd "$out/initramfs.cpio.gz" \
    -append "console=ttyAMA0,115200 rdinit=/init panic=1 phr.lab=1 phr.handoff=$mode" \
    -no-reboot </dev/null 2>&1 | tee "$out/serial.log"
rc=${PIPESTATUS[0]} log_rc=${PIPESTATUS[1]}
set -e
printf '%s\n' "$rc" > "$out/qemu-exit-code.txt"
echo "QEMU_RC=$rc SERIAL_TEE_RC=$log_rc"
[[ "$log_rc" == 0 ]]
python3 "$(dirname "$0")/report.py" "$out"

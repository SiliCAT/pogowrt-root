#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
out=$(realpath "$1")
kernel=$(realpath "$2")
# Guest gets only a disposable regular file and no network.
case_id=$(cat "$out/scenario.txt")
limit=420
extra=""
if [[ "$case_id" == D03a ]]; then extra=",bps_wr=262144"; fi
if [[ "$case_id" == D03b ]]; then extra=",bps_wr=131072"; fi
# A halted guest may not exit QEMU; host timeout is separately recorded.
if [[ "$case_id" == D05b ]]; then limit=240; fi
printf "F07_D_QEMU case=%s limit=%s drive_extra=%s\n" "$case_id" "$limit" "$extra"
if timeout --kill-after=10s "${limit}s" qemu-system-arm \
    -M versatilepb -cpu arm926 -m 128M -accel tcg \
    -display none -serial stdio -monitor none -nic none \
    -kernel "$kernel/zImage" -dtb "$kernel/versatile-pb.dtb" \
    -initrd "$out/initramfs.cpio.gz" \
    -drive "file=$out/lab-fat.img,if=scsi,format=raw,cache=writeback${extra}" \
    -append 'console=ttyAMA0,115200 rdinit=/init panic=1' -no-reboot \
    </dev/null 2>&1 | tee "$out/serial.log"; then qrc=0; else qrc=$?; fi
printf '%s\n' "$qrc" > "$out/qemu-exit-code.txt"
echo "QEMU_RC=$qrc"
# Preserve independent observations even if a preceding command fails.
observe() {
    local name=$1 rc
    shift
    if "$@" > "$out/$name.log" 2>&1; then rc=0; else rc=$?; fi
    cat "$out/$name.log"
    printf '%s_RC=%s\n' "$name" "$rc" | tee -a "$out/offline-rc.txt"
}
observe fat-fsck fsck.fat -n "$out/lab-fat.img"
observe extract-ext4 mcopy -i "$out/lab-fat.img" ::/openwrt/overlay.img "$out/overlay.offline.img"
observe extract-squash mcopy -i "$out/lab-fat.img" ::/openwrt/pogowrt.squashfs "$out/root.offline.squashfs"
observe ext4-fsck e2fsck -f -n "$out/overlay.offline.img"
observe ext4-superblock dumpe2fs -h "$out/overlay.offline.img"
observe marker debugfs -R 'cat /p1-root/upper/f07-marker' "$out/overlay.offline.img"
observe hashes sha256sum "$out/root.offline.squashfs" "$out/overlay.offline.img" "$out/lab-fat.img"
if [[ "$case_id" == D03a || "$case_id" == D03b ]]; then
    observe writer-dump debugfs -R "dump /p1-root/upper/f07-write.bin $out/writer.offline.bin" "$out/overlay.offline.img"
    observe writer-size stat -c "%s bytes" "$out/writer.offline.bin"
    observe writer-hash sha256sum "$out/writer.offline.bin"
fi
exit "$qrc"

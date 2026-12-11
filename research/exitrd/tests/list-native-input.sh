#!/usr/bin/env bash
# QEMU user-mode loader list only. Do not enter procd main or use PID1.
set -euo pipefail
export LC_ALL=C
out=$(realpath "$1")
qemu=$(command -v qemu-arm-static)
[[ -x "$qemu" ]]
qemu=$(realpath "$qemu")
"$qemu" --version
scratch=$(mktemp -d "$RUNNER_TEMP/exitrd-native-list.XXXXXX")
trap 'rm -r -- "$scratch"' EXIT
cp -a "$out/runtime/." "$scratch/"
cp -p "$qemu" "$scratch/qemu-arm-static"
chmod 0755 "$scratch"
# No old root / host libraries are accessible inside chroot.
# No /dev, /proc, /sys, network setup or firmware actions.
echo '===== N03 explicit musl loader --list (ARM926 emulation) ====='
sudo -n env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C \
    timeout --kill-after=3s 30s chroot --userspec=65534:65534 "$scratch" \
    /qemu-arm-static -cpu arm926 /lib/ld-musl-arm.so.1 \
    --library-path /lib --list /sbin/procd
echo N03_LOADER_LIST_RC=0
echo PROCD_MAIN_NOT_REQUESTED=YES
echo '===== Candidate file usage (not process memory) ====='
du -sk "$out/runtime"
find "$out/runtime" -type f -printf '%P\t%s\n' | LC_ALL=C sort

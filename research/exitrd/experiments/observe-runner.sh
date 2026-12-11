#!/usr/bin/env bash
# Observation only: missing information is not a gate.
set -euo pipefail
export LC_ALL=C
observe() {
    local rc
    printf '\n---'
    printf ' %q' "$@"
    printf ' ---\n'
    if "$@" 2>&1; then rc=0; else rc=$?; fi
    printf 'OBSERVATION_RC=%s\n' "$rc"
}
echo "===== R01 Runner observation ====="
observe uname -a
observe cat /etc/os-release
observe id
observe free -m
observe df -h /tmp
observe findmnt -n -M / -o SOURCE,FSTYPE
observe readlink /proc/self/ns/mnt
observe readlink /proc/self/ns/pid
observe cat /proc/filesystems
for tool in cc unshare pivot_root chroot mount umount losetup \
            mkfs.vfat fsck.vfat mkfs.ext4 e2fsck readelf file sha256sum; do
    observe command -v "$tool"
done
observe cc --version
observe unshare --version
observe sudo -n true
observe ls -l /dev/loop-control
observe ls -d /sys/class/block/loop*
observe cat /proc/sys/user/max_user_namespaces
echo "Active namespace and storage probes are not part of R01."

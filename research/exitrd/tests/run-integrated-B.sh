#!/usr/bin/env bash
# F05.03.07-B driver: independent active experiment, not build observation.
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
[[ $(id -u) -eq 0 ]] || { echo "root required" >&2; exit 1; }
bin=$(realpath -- "${1:?binary required}")
out=$(realpath -- "${2:?existing evidence directory required}")
here=$(cd -- "$(dirname -- "$0")" && pwd)
[[ -x "$bin" && -d "$out" ]]
umask 022
evidence=$(mktemp -d "$out/integration-B.XXXXXX")
chmod 0755 "$evidence"
scratch=$(mktemp -d /dev/shm/exitrd-integration-B.XXXXXX)
echo "EVIDENCE=$evidence SCRATCH=$scratch"
host_ns=$(readlink /proc/self/ns/mnt)
host_root=$(findmnt -n -M / -o SOURCE,FSTYPE)

loop_identity() {
    losetup -l -n -O BACK-INO,BACK-MAJ:MIN "$1" |
        awk 'NF==2 {print $1, $2; n++} END {exit n!=1}'
}
detached() {
    local sys="/sys/class/block/${1##*/}"
    [[ -d /sys/class/block ]] &&
    [[ ! -e "$sys/loop/backing_file" ]] &&
    { [[ ! -e "$sys/size" ]] || [[ "$(cat "$sys/size")" == 0 ]]; }
}
cleanup_record() {
    local record=$1 dev ino mm extra actual i
    [[ -f "$record" ]] || return 0
    read -r dev ino mm extra < "$record" || return 1
    [[ "$dev" =~ ^/dev/loop[0-9]+$ && "$ino" =~ ^[0-9]+$ &&
       "$mm" =~ ^[0-9]+:[0-9]+$ && -z "$extra" ]] || return 1
    if detached "$dev"; then return 0; fi
    actual=$(loop_identity "$dev") || return 1
    if [[ "$actual" != "$ino $mm" ]]; then
        echo "REFUSED cleanup: binding identity changed: $dev" >&2
        return 1
    fi
    losetup -d "$dev" || return 1
    for i in {1..50}; do
        if detached "$dev"; then
            echo "Owned cleanup detached: $dev"
            return 0
        fi
        sleep 0.2
    done
    echo "Owned cleanup timeout: $dev" >&2
    return 1
}
on_exit() {
    local rc=$?
    trap - EXIT
    if [[ $rc -ne 0 ]]; then
        echo "INTEGRATION_INTERRUPTED_RC=$rc"
        # Namespace is gone before this trap executes. Never touch other loops.
        cleanup_record "$evidence/inner.loop" || echo "Inner cleanup incomplete"
        cleanup_record "$evidence/rom.loop" || echo "ROM cleanup incomplete"
        cleanup_record "$evidence/outer.loop" || echo "Outer cleanup incomplete"
        echo "Scratch retained in ephemeral runner: $scratch"
        echo "Evidence retained: $evidence"
    fi
    exit "$rc"
}
trap on_exit EXIT
[[ "$(findmnt -n -T "$scratch" -o FSTYPE)" == tmpfs ]]
echo "HOST_MOUNT_NS=$host_ns"
echo "HOST_ROOT=$host_root"
truncate -s 64M "$scratch/fat.img"
mkfs.vfat -F 32 -n L07LAB "$scratch/fat.img"

echo "===== F05.03.07-B integrated namespace ====="
if timeout --kill-after=5s 120s unshare \
        --mount --pid --fork --kill-child --propagation private \
        bash "$here/../experiments/setup-integrated-B.sh" "$scratch" "$evidence" \
        "$bin" "$here/../experiments/shutdown-worker-B.sh" "$host_ns" \
        > "$evidence/namespace.log" 2>&1; then rc=0; else rc=$?; fi
cat "$evidence/namespace.log"
echo "NAMESPACE_RC=$rc"
[[ $rc -eq 0 ]]

for item in 'NAMESPACE_ISOLATION=OK' 'LAUNCHER_PID=1' 'SUPERVISOR_PID=1' \
    'OLDROOT_FD4_FD5_OPEN=YES' 'FD4_CLOSED_AFTER_EXEC=YES' \
    'FD5_CLOSED_AFTER_EXEC=YES' 'WDTFD_INHERITED=YES' \
    'SIGCHLD_IGNORE_INHERITED=YES' 'SIGCHLD_RESTORED=YES' \
    'PRE_EXEC_EXE=/oldroot/bin/supervisor-integrated' \
    'POST_EXEC_EXE=/bin/supervisor-integrated' 'MOCK_ON_RAM_ROOT=YES' \
    'WORKER_WDTFD_CLOSED=YES' 'OLDROOT_SHA256_MATCH=YES' \
    'ROM_LOOP_READONLY=YES' 'INNER_LOOP_READWRITE=YES' \
    'SQUASHFS_MOUNTED=YES' 'SQUASHFS_OLDROOT_RO=YES' \
    'SQUASHFS_MOVED_RO=YES' 'SQUASHFS_UNMOUNTED=YES' \
    'ROM_LOOP_DETACHED=YES' 'SQUASHFS_SHA256_MATCH=YES' \
    'OLDROOT_UNMOUNTED=YES' 'EXT4_UNMOUNTED=YES' \
    'INNER_LOOP_DETACHED=YES' 'FAT_READONLY=YES' 'EXT4_FSCK_RC=0' \
    'SHA256_MATCH=YES' 'OUTER_LOOP_DETACHED=YES' 'FINAL_RAM_ONLY=YES' \
    'WORKER_STORAGE_COMPLETE=YES' 'WORKER_REAPED=YES' 'WORKER_EXIT_RC=0' \
    'RESULT=SUCCESS' 'MOCK_FINAL_ACTION=poweroff'; do
    grep -Fxq "$item" "$evidence/namespace.log" ||
        { echo "ASSERTION_FAILED=$item" >&2; exit 1; }
done
awk '/^MOCK_TIMELINE_BEGIN$/ {on=1; next}
     /^MOCK_TIMELINE_END$/ {on=0; next}
     on {print}' "$evidence/namespace.log" > "$evidence/mock-timeline.txt"
awk '!/^[0-9]+$/ {bad=1}
     NR>1 && ($1-prev<1000 || $1-prev>2000) {bad=1}
     {prev=$1}
     END {exit !(NR>=3 && !bad)}' "$evidence/mock-timeline.txt"
count=$(wc -l < "$evidence/mock-timeline.txt" | tr -d '[:space:]')
grep -Fxq "WDT_PING_COUNT=$count" "$evidence/namespace.log"
echo "MOCK_TIMELINE_VERIFIED=YES"

# No offline FAT check while any owned device remains attached.
for record in "$evidence/rom.loop" "$evidence/inner.loop" "$evidence/outer.loop"; do
    read -r dev _ < "$record"
    [[ "$dev" =~ ^/dev/loop[0-9]+$ ]]
    detached "$dev"
done
echo "===== B12 Offline FAT ====="
if fsck.vfat -v -n "$scratch/fat.img" > "$evidence/fat-fsck.log" 2>&1; then
    rc=0
else
    rc=$?
fi
cat "$evidence/fat-fsck.log"
echo "FAT_FSCK_RC=$rc"
[[ $rc -eq 0 ]]
[[ "$(readlink /proc/self/ns/mnt)" == "$host_ns" ]]
[[ "$(findmnt -n -M / -o SOURCE,FSTYPE)" == "$host_root" ]]
echo "HOST_UNCHANGED=YES"
rm -- "$scratch/fat.img"
rmdir -- "$scratch"/{fat,ext4,lower,merged} "$scratch"
echo "Cleanup: OK"
trap - EXIT
echo "===== F05.03.07-B Completed ====="

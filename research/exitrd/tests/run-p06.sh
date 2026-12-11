#!/usr/bin/env bash
# P06.03-05 driver: independent active experiment, not build observation.
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
[[ $(id -u) -eq 0 ]] || { echo "root required" >&2; exit 1; }
out=$(realpath -- "${1:?existing evidence directory required}")
here=$(cd -- "$(dirname -- "$0")" && pwd)
[[ -d "$out" ]]
umask 022
evidence=$(mktemp -d "$out/p06.XXXXXX")
chmod 0755 "$evidence"
scratch=$(mktemp -d /dev/shm/exitrd-p06.XXXXXX)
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
# Run P06.01-02 in a separate fresh namespace; still run P06.03-05 on failure.
hidden=$(mktemp -d /dev/shm/exitrd-p06-hidden.XXXXXX)
if timeout --kill-after=5s 60s unshare --mount --pid --fork --kill-child \
    --propagation private bash "$here/../experiments/hidden-p06.sh" \
    "$hidden" "$host_ns" > "$evidence/hidden.log" 2>&1; then hidden_rc=0; else hidden_rc=$?; fi
cat "$evidence/hidden.log"
echo "P06_HIDDEN_RC=$hidden_rc"
for item in LOWER_UPPER_VISIBLE_MOUNTS_GONE=YES HIDDEN_LOWER_READ_UPPER_WRITE=YES HIDDEN_OVERLAY_UNMOUNTED=YES; do
    grep -Fxq "$item" "$evidence/hidden.log" || hidden_rc=1
done
if [[ "$hidden_rc" == 0 ]]; then
    rmdir "$hidden"/{lower,data,merged} "$hidden"
else
    echo "Hidden case scratch retained: $hidden"
fi
truncate -s 64M "$scratch/fat.img"
mkfs.vfat -F 32 -n L07LAB "$scratch/fat.img"

echo "===== P06.03-05 reversible RAM namespace ====="
if timeout --kill-after=5s 120s unshare \
        --mount --pid --fork --kill-child --propagation private \
        bash "$here/../experiments/setup-p06.sh" "$scratch" "$evidence" \
        "$here/../experiments/return-p06.sh" "$host_ns" \
        "$here/../experiments/live-p06.sh" \
        > "$evidence/namespace.log" 2>&1; then rc=0; else rc=$?; fi
cat "$evidence/namespace.log"
echo "NAMESPACE_RC=$rc"
[[ $rc -eq 0 ]]

for item in NAMESPACE_ISOLATION=OK RAM_CREATED_BEFORE_STORAGE=YES \
    FORWARD_PIVOT=YES ORIGINAL_RAM_RETAINED=YES LIVE_ROOT_WRITABLE=YES \
    REVERSE_PIVOT=YES ORIGINAL_RAM_ID_RESTORED=YES STORAGE_SIBLING_TOPOLOGY=YES \
    LIVE_WRITE_REACHED_UPPER=YES OLDROOT_SHA256_MATCH=YES OLDROOT_UNMOUNTED=YES \
    NO_STORAGE_MOUNT_MOVE=YES ROM_LOOP_DETACHED=YES INNER_LOOP_DETACHED=YES \
    FAT_READONLY=YES SQUASHFS_SHA256_MATCH=YES EXT4_FSCK_RC=0 SHA256_MATCH=YES \
    LIVE_WRITE_OFFLINE_MATCH=YES OUTER_LOOP_DETACHED=YES FINAL_RAM_ONLY=YES \
    P06_STORAGE_COMPLETE=YES; do
    grep -Fxq "$item" "$evidence/namespace.log" ||
        { echo "ASSERTION_FAILED=$item" >&2; exit 1; }
done

# No offline FAT check while any owned device remains attached.
for record in "$evidence/rom.loop" "$evidence/inner.loop" "$evidence/outer.loop"; do
    read -r dev _ < "$record"
    [[ "$dev" =~ ^/dev/loop[0-9]+$ ]]
    detached "$dev"
done
echo "===== P06.05 Offline FAT ====="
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
rmdir -- "$scratch/ram" "$scratch"
echo "Cleanup: OK"
trap - EXIT
echo "===== P06.03-05 Completed ====="
[[ "$hidden_rc" == 0 ]]
echo "===== P06.01-05 Completed ====="

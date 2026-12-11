#!/bin/sh
# P06.05: after reverse pivot, running in original RAM root.
set -eu
export PATH=/bin LC_ALL=C
[ "$$" -eq 1 ]
[ -n "$INNER" ] && [ -n "$OUTER" ] && [ -n "$ROM" ]
[ "$INNER" != "$OUTER" ] && [ "$ROM" != "$INNER" ] && [ "$ROM" != "$OUTER" ]
verify_mode() {
    awk -v p="$1" -v mode="$2" '
        $5==p {
            nr++
            for(i=7;i<=NF;i++) if($i=="-") break
            pat="(^|,)" mode "(,|$)"
            ok=($6 ~ pat && $(i+3) ~ pat)
        }
        END {exit !(nr==1 && ok)}
    ' /proc/self/mountinfo
}

verify_rom() {
    verify_mode "$1" ro
    # Mount source text can be an alias; compare actual block dev_t.
    rom_dev=$(cat "/sys/class/block/${ROM##*/}/dev")
    awk -v p="$1" -v dev="$rom_dev" '
        $5==p {
            for(i=7;i<=NF;i++) if($i=="-") break
            if($(i+1)=="squashfs" && $3==dev) ok=1
        }
        END {exit !ok}
    ' /proc/self/mountinfo
}

verify_unmounted() {
    awk -v p="$1" '$5==p {found=1} END {exit found ? 1 : 0}' \
        /proc/self/mountinfo
}

loop_identity() {
    losetup -l -n -O BACK-INO,BACK-MAJ:MIN "$1" |
        awk 'NF==2 {print $1, $2; n++} END {exit n!=1}'
}

detach_owned() {
    dev=$1
    expected=$2
    case "$dev" in /dev/loop[0-9]*) ;; *) return 1;; esac
    [ "$(loop_identity "$dev")" = "$expected" ]
    sys="/sys/class/block/${dev##*/}"
    [ -d /sys/class/block ]
    [ -e "$sys/loop/backing_file" ]
    losetup -d "$dev"
    n=1
    while [ "$n" -le 50 ]; do
        if [ ! -e "$sys/loop/backing_file" ] &&
            { [ ! -e "$sys/size" ] || [ "$(cat "$sys/size")" = 0 ]; }; then
            echo "Detach confirmed: $dev poll=$n"
            return 0
        fi
        sleep 0.2
        n=$((n+1))
    done
    echo "ERROR: detach timeout $dev" >&2
    return 1
}

echo "===== P06.05 Reverse pivot and sibling topology ====="
cat /proc/self/mountinfo
awk -v ram="$RAM_ID" -v ov="$MERGED_ID" '
    $1==ram && $5=="/" {r=1}
    $1==ov && $2==ram && $5=="/sysroot" {o=1}
    $2==ram && $5=="/storage/boot" {b=1}
    $2==ram && $5=="/storage/rom" {l=1}
    $2==ram && $5=="/storage/upper" {u=1}
    index($5,"/sysroot/")==1 {bad=1}
    END {exit !(r&&o&&b&&l&&u&&!bad)}
' /proc/self/mountinfo
echo REVERSE_PIVOT=YES
echo ORIGINAL_RAM_ID_RESTORED=YES
echo STORAGE_SIBLING_TOPOLOGY=YES
verify_rom /storage/rom
verify_mode /storage/upper rw
verify_mode /storage/boot rw
[ "$(cat /sysroot/p06-live-marker)" = 'P06 live write after forward pivot' ]
[ "$(cat /storage/upper/upper/p06-live-marker)" = 'P06 live write after forward pivot' ]
echo LIVE_WRITE_REACHED_UPPER=YES
sync -f /sysroot
mount -n -t overlay -o remount,ro overlay /sysroot
verify_mode /sysroot ro
mount -n -t ext4 -o remount,ro "$INNER" /storage/upper
verify_mode /storage/upper ro
current=$(sha256sum /sysroot/marker)
[ "${current%% *}" = "$HASH" ]
echo OLDROOT_SHA256_MATCH=YES
# No storage mount moves are needed after the reverse pivot.
umount -n /sysroot
verify_unmounted /sysroot
echo OLDROOT_UNMOUNTED=YES
echo NO_STORAGE_MOUNT_MOVE=YES
umount -n /storage/rom
verify_unmounted /storage/rom
[ "$(stat -c '%i %Hd:%Ld' /storage/boot/lower.squashfs)" = "$ROM_ID" ]
detach_owned "$ROM" "$ROM_ID"
echo ROM_LOOP_DETACHED=YES
umount -n /storage/upper
verify_unmounted /storage/upper
[ "$(stat -c '%i %Hd:%Ld' /storage/boot/overlay.img)" = "$INNER_ID" ]
detach_owned "$INNER" "$INNER_ID"
echo INNER_LOOP_DETACHED=YES
mount -n -t vfat -o remount,ro "$OUTER" /storage/boot
verify_mode /storage/boot ro
echo FAT_READONLY=YES
rom_offline=$(sha256sum /storage/boot/lower.squashfs)
[ "${rom_offline%% *}" = "$ROM_HASH" ]
echo SQUASHFS_SHA256_MATCH=YES
if e2fsck -f -n /storage/boot/overlay.img; then rc=0; else rc=$?; fi
echo "EXT4_FSCK_RC=$rc"
[ "$rc" -eq 0 ]
debugfs -R 'cat /upper/marker' /storage/boot/overlay.img > /marker.offline
offline=$(sha256sum /marker.offline)
echo "OFFLINE_SHA256=${offline%% *}"
[ "${offline%% *}" = "$HASH" ]
echo SHA256_MATCH=YES
debugfs -R 'cat /upper/p06-live-marker' /storage/boot/overlay.img > /live.offline
[ "$(cat /live.offline)" = 'P06 live write after forward pivot' ]
echo LIVE_WRITE_OFFLINE_MATCH=YES
umount -n /storage/boot
verify_unmounted /storage/boot
detach_owned "$OUTER" "$OUTER_ID"
echo OUTER_LOOP_DETACHED=YES
cat /proc/self/mountinfo
awk '$5!="/" && $5!="/proc" && $5!="/sys" {bad=1} END {exit bad}' /proc/self/mountinfo
echo FINAL_RAM_ONLY=YES
echo P06_STORAGE_COMPLETE=YES

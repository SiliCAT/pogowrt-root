#!/bin/sh
# F05.03.07-B: execute only inside the isolated RAM root.
set -eu
export PATH=/bin LC_ALL=C
[ "$$" -ne 1 ]
[ "$(readlink /proc/1/exe)" = /bin/supervisor-integrated ]
[ -n "$INNER" ] && [ -n "$OUTER" ] && [ "$INNER" != "$OUTER" ]
[ -n "$ROM" ] && [ "$ROM" != "$INNER" ] && [ "$ROM" != "$OUTER" ]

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

echo "===== B05 RAM worker initial topology ====="
cat /proc/self/mountinfo
verify_mode /oldroot ro
verify_mode /oldroot/overlay ro
verify_mode /oldroot/boot rw
verify_rom /oldroot/rom
[ "$(cat "/sys/class/block/${ROM##*/}/ro")" = 1 ]
echo "SQUASHFS_OLDROOT_RO=YES"
# A controlled wait, not a claim of physical I/O latency.
echo "WORKER_CONTROLLED_WAIT=3s"
sleep 3
echo "===== B06 Move backing mounts ====="
mount -n --move /oldroot/boot /boot
mount -n --move /oldroot/overlay /overlay
mount -n --move /oldroot/rom /rom
verify_mode /boot rw
verify_mode /overlay ro
verify_rom /rom
echo "SQUASHFS_MOVED_RO=YES"
cat /proc/self/mountinfo

current=$(sha256sum /oldroot/marker)
[ "${current%% *}" = "$HASH" ]
echo "OLDROOT_SHA256_MATCH=YES"

echo "===== B07 Release old OverlayFS ====="
umount -n /oldroot
verify_unmounted /oldroot
[ ! -e /oldroot/marker ]
echo "OLDROOT_UNMOUNTED=YES"

echo "===== B08 Release SquashFS RO Loop and EXT4 RW Loop ====="
umount -n /rom
verify_unmounted /rom
echo "SQUASHFS_UNMOUNTED=YES"
[ "$(stat -c '%i %Hd:%Ld' /boot/lower.squashfs)" = "$ROM_ID" ]
detach_owned "$ROM" "$ROM_ID"
echo "ROM_LOOP_DETACHED=YES"
umount -n /overlay
verify_unmounted /overlay
echo "EXT4_UNMOUNTED=YES"
[ "$(stat -c '%i %Hd:%Ld' /boot/overlay.img)" = "$INNER_ID" ]
detach_owned "$INNER" "$INNER_ID"
echo "INNER_LOOP_DETACHED=YES"

echo "===== B09 Finalize FAT ====="
mount -n -t vfat -o remount,ro "$OUTER" /boot
verify_mode /boot ro
echo "FAT_READONLY=YES"

echo "===== B10 Offline SquashFS image and EXT4 ====="
rom_offline=$(sha256sum /boot/lower.squashfs)
echo "SQUASHFS_OFFLINE_SHA256=${rom_offline%% *}"
[ "${rom_offline%% *}" = "$ROM_HASH" ]
echo "SQUASHFS_SHA256_MATCH=YES"
if e2fsck -f -n /boot/overlay.img; then rc=0; else rc=$?; fi
echo "EXT4_FSCK_RC=$rc"
[ "$rc" -eq 0 ]
debugfs -R 'cat /upper/marker' /boot/overlay.img > /marker.offline
offline=$(sha256sum /marker.offline)
echo "ONLINE_SHA256=$HASH"
echo "OFFLINE_SHA256=${offline%% *}"
[ "${offline%% *}" = "$HASH" ]
echo "SHA256_MATCH=YES"
umount -n /boot
verify_unmounted /boot
detach_owned "$OUTER" "$OUTER_ID"
echo "OUTER_LOOP_DETACHED=YES"

echo "===== B11 Final RAM topology ====="
cat /proc/self/mountinfo
awk '$5!="/" && $5!="/proc" && $5!="/sys" {bad=1}
     END {exit bad}' /proc/self/mountinfo
echo "FINAL_RAM_ONLY=YES"
echo "WORKER_STORAGE_COMPLETE=YES"

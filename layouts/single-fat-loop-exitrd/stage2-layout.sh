#!/bin/sh
# F05 H01 candidate startup without automatic exit hooks; frozen lab only.
set -eu
bb=/bin/busybox
export PATH=/bin:/sbin:/usr/bin:/usr/sbin LC_ALL=C
unset LD_LIBRARY_PATH LD_PRELOAD INITRAMFS PREINIT
stage=entry
trap 'rc=$?; trap - EXIT HUP INT TERM; set +e; echo "EXITRD_STAGE2_ERROR stage=$stage rc=$rc"; while :; do /.exitrd/bin/busybox sleep 5 2>/dev/null || /bin/busybox sleep 5; done' EXIT
trap 'exit 1' HUP INT TERM
[ "$$" -eq 1 ]
support=/exitrd/support
tool=$support/storage-tool
boot=/storage/boot
bootdev=$("$bb" cat /exitrd/boot-dev)
bootmm=$("$bb" cat /exitrd/boot-mm)
bootid=$("$bb" cat /exitrd/boot-mount-id)
observe() {
    printf '\nEXITRD_OBSERVE %s\n' "$*"
    rc=0; "$@" || rc=$?
    printf 'EXITRD_OBS_RC=%s\n' "$rc"
}
mount_state() {
    "$bb" awk -v p="$1" -v id="$2" -v mm="$3" -v fs="$4" -v mode="$5" '
      $5==p {n++;for(i=7;i<=NF;i++)if($i=="-")break;
      ok=($1==id&&$3==mm&&$4=="/"&&$(i+1)==fs&&$6~("^"mode"(,|$)")&&$(i+3)~("^"mode"(,|$)"))}
      END{exit !(n==1&&ok)}' /proc/self/mountinfo
}
mount_id() { "$bb" awk -v p="$1" '$5==p{print $1}' /proc/self/mountinfo; }
mount_mm() { "$bb" awk -v p="$1" '$5==p{print $3}' /proc/self/mountinfo; }
safe_dir() {
    [ ! -L "$1" ] && { [ ! -e "$1" ] || [ -d "$1" ]; } || return 1
    "$bb" mkdir -p "$1"
}
echo EXITRD_T01_MANAGEMENT_ROOT
observe "$bb" cat /proc/self/mountinfo
stage=storage-identity
mount_state "$boot" "$bootid" "$bootmm" vfat ro
[ -b "$bootdev" ] && [ ! -L "$bootdev" ]
[ ! -L "$boot/openwrt" ] && [ -d "$boot/openwrt" ]
for p in "$boot/openwrt/pogowrt.squashfs" "$boot/openwrt/overlay.img"; do
    [ ! -L "$p" ] && [ -f "$p" ] && [ -s "$p" ] || exit 1
done
(cd "$boot/openwrt"; "$bb" sha256sum -c "$support/rootfs.sha256")
# H01: recheck the prepared capabilities after switch_root, while FAT is RO.
stage=storage-capabilities
[ "$("$bb" stat -L -c '%t:%T' "$bootdev")" = "$(printf '%x:%x' "${bootmm%:*}" "${bootmm#*:}")" ]
for spec in console:5:1 null:1:3; do
    name=${spec%%:*}
    mm=${spec#*:}
    [ ! -L "/dev/$name" ] && [ -c "/dev/$name" ] || exit 1
    [ "$("$bb" stat -L -c '%t:%T' "/dev/$name")" = "$mm" ]
done
for fs in ext4 squashfs overlay; do
    "$bb" awk -v fs="$fs" '$NF==fs{ok=1} END{exit !ok}' /proc/filesystems
done
# EXT4 on Linux 6.12 allocates the CRC32C shash at mount time.
# Registration is stronger than a module filename or successful modprobe.
crc32c_ready() {
    [ -r /proc/crypto ] || return 1
    "$bb" awk '
      $1=="name" {name=$3;tested=0;external=0}
      $1=="selftest" {tested=($3=="passed")}
      $1=="internal" {external=($3=="no")}
      $1=="type"&&$3=="shash"&&name=="crc32c"&&tested&&external {ok=1}
      END{exit !ok}
    ' /proc/crypto
}
stage=storage-crc32c
crc32c_ready
echo EXITRD_STAGE2_CRC32C_READY
stage=loop-prepare
for n in loop0 loop1; do
    [ -r "/sys/class/block/$n/dev" ]
    IFS=: read -r major minor < "/sys/class/block/$n/dev"
    [ ! -L "/dev/$n" ]
    if [ ! -b "/dev/$n" ]; then
        [ ! -e "/dev/$n" ]
        "$bb" mknod "/dev/$n" b "$major" "$minor"
    fi
    [ "$("$bb" stat -L -c '%t:%T' "/dev/$n")" = "$(printf '%x:%x' "$major" "$minor")" ]
    IFS= read -r loop_size < "/sys/class/block/$n/size"
    [ "$loop_size" = 0 ] && [ ! -e "/sys/class/block/$n/loop/backing_file" ] || exit 1
done
echo EXITRD_STAGE2_CAPABILITIES_READY
stage=storage-rw
"$bb" mount -t vfat -o remount,rw "$bootdev" "$boot"
mount_state "$boot" "$bootid" "$bootmm" vfat rw
stage=loop
"$tool" attach /dev/loop0 "$boot/openwrt/pogowrt.squashfs" ro
"$tool" attach /dev/loop1 "$boot/openwrt/overlay.img" rw
loop0mm=$("$bb" cat /sys/class/block/loop0/dev)
loop1mm=$("$bb" cat /sys/class/block/loop1/dev)
stage=assemble
safe_dir /storage/rom
safe_dir /storage/upper
"$bb" mount -t squashfs -o ro /dev/loop0 /storage/rom
"$bb" mount -t ext4 -o rw,noatime /dev/loop1 /storage/upper
safe_dir /storage/upper/p1-root
safe_dir /storage/upper/p1-root/upper
safe_dir /storage/upper/p1-root/work
"$bb" mount -t overlay -o lowerdir=/storage/rom,upperdir=/storage/upper/p1-root/upper,workdir=/storage/upper/p1-root/work overlay /sysroot
romid=$(mount_id /storage/rom)
upperid=$(mount_id /storage/upper)
rootid=$(mount_id /sysroot)
rootmm=$(mount_mm /sysroot)
mount_state /storage/rom "$romid" "$loop0mm" squashfs ro
mount_state /storage/upper "$upperid" "$loop1mm" ext4 rw
mount_state /sysroot "$rootid" "$rootmm" overlay rw
stage=identity-observation
observe "$support/verify-live" /sysroot / "$support/verify-plan.tsv"
# No admission policy based on observation RC. Only frozen normal input in this experiment.
# F05.07: classify all persistent handoff objects before modifying any of them.
# This is an exact frozen-layout contract, not a migration or repair mechanism.
stage=handoff-admission
handoff_dir=/sysroot/.exitrd
handoff_entry=/sysroot/sbin/exitrd
handoff_wrapper=/sysroot/sbin/mount_root
handoff_temp=/sysroot/sbin/.mount_root.exitrd-new
handoff_target=/.exitrd/exitrd/support/exitrd
absent() { [ ! -e "$1" ] && [ ! -L "$1" ]; }
owned_mode() { [ "$("$bb" stat -c '%u:%g:%a' "$1")" = "0:0:$2" ]; }
empty_dir() {
    [ -d "$1" ] && [ ! -L "$1" ] || return 1
    for item in "$1"/* "$1"/.[!.]* "$1"/..?*; do
        absent "$item" || return 1
    done
}
handoff_reject() {
    echo "EXITRD_HANDOFF_CONFLICT object=$1"
    exit 1
}
[ -d /sysroot/sbin ] && [ ! -L /sysroot/sbin ] || handoff_reject sbin
absent "$handoff_temp" || handoff_reject temporary-wrapper
[ -f "$handoff_wrapper" ] && [ ! -L "$handoff_wrapper" ] || handoff_reject wrapper-type
owned_mode "$handoff_wrapper" 755 || handoff_reject wrapper-metadata
if absent "$handoff_dir" && absent "$handoff_entry"; then
    [ -f /storage/rom/sbin/mount_root ] && [ ! -L /storage/rom/sbin/mount_root ] || handoff_reject lower-wrapper
    "$bb" cmp -s "$handoff_wrapper" /storage/rom/sbin/mount_root || handoff_reject first-wrapper
    handoff_mode=install
elif ! absent "$handoff_dir" && ! absent "$handoff_entry"; then
    empty_dir "$handoff_dir" && owned_mode "$handoff_dir" 755 || handoff_reject directory
    [ -L "$handoff_entry" ] && owned_mode "$handoff_entry" 777 || handoff_reject entry-type
    # Preserve trailing newlines in the comparison; never dereference the link.
    [ "$("$bb" readlink "$handoff_entry" && printf '.')" = "$(printf '%s\n.' "$handoff_target")" ] || handoff_reject entry-target
    "$bb" cmp -s "$handoff_wrapper" "$support/mount_root" || handoff_reject wrapper-content
    handoff_mode=reuse
else
    handoff_reject incomplete-installation
fi
echo "EXITRD_HANDOFF_ADMITTED mode=$handoff_mode"
stage=prepare-handoff
if [ "$handoff_mode" = install ]; then
    "$bb" mkdir -m 0755 "$handoff_dir"
fi
for p in boot rom overlay dev proc sys tmp; do safe_dir "/sysroot/$p"; done
# Native init may reopen the live console before coldplug creates its /dev.
# Keep the early management console separate and retain any valid live node.
stage=live-console
[ ! -L /sysroot/dev/console ]
if [ ! -c /sysroot/dev/console ]; then
    [ ! -e /sysroot/dev/console ]
    "$bb" mknod /sysroot/dev/console c 5 1
    "$bb" chmod 0600 /sysroot/dev/console
fi
[ "$("$bb" stat -L -c '%t:%T' /sysroot/dev/console)" = 5:1 ]
echo EXITRD_LIVE_CONSOLE_READY
stage=prepare-handoff
printf '%s\n' "$bootid $bootmm $romid $loop0mm $upperid $loop1mm $rootid $rootmm" > /exitrd/storage.state
# Only the first installation writes the wrapper and entry. A validated
# repeat boot leaves all three persistent handoff objects unchanged.
if [ "$handoff_mode" = install ]; then
    "$bb" cp "$support/mount_root" "$handoff_temp"
    "$bb" chmod 0755 "$handoff_temp"
    "$bb" mv -f "$handoff_temp" "$handoff_wrapper"
    "$bb" ln -s "$handoff_target" "$handoff_entry"
fi
echo "EXITRD_HANDOFF_READY mode=$handoff_mode"
stage=residency
count=0
while IFS= read -r p; do
    [ -n "$p" ]
    [ -f "$p" ] && [ ! -L "$p" ] && [ -f "/sysroot$p" ] && [ ! -L "/sysroot$p" ] || exit 1
    "$bb" mount -o bind "$p" "/sysroot$p"
    echo "EXITRD_RESIDENCY_BIND $p"
    observe "$bb" stat -L -c '%d %i %n' "$p" "/sysroot$p"
    count=$((count+1))
done < /exitrd/residency.list
[ "$count" -gt 0 ]
echo "EXITRD_RESIDENCY_COUNT=$count"
stage=move
"$bb" mount -o move /storage/boot /sysroot/boot
"$bb" mount -o move /storage/rom /sysroot/rom
"$bb" mount -o move /storage/upper /sysroot/overlay
mount_state /sysroot/boot "$bootid" "$bootmm" vfat rw
mount_state /sysroot/rom "$romid" "$loop0mm" squashfs ro
mount_state /sysroot/overlay "$upperid" "$loop1mm" ext4 rw
stage=pivot
cd /
"$tool" pivot
cd /
echo EXITRD_T02_FORWARD_PIVOT
observe /.exitrd/bin/busybox cat /.exitrd/proc/self/mountinfo
echo EXITRD_NATIVE_INIT_EXEC
# Native procd establishes its own live virtual mounts. Preserve WDTFD if present.
exec /sbin/init

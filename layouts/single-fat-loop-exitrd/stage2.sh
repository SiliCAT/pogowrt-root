#!/bin/sh
# F02c.04 experimental forward startup; frozen normal-input lab only.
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
stage=storage-rw
"$bb" mount -t vfat -o remount,rw "$bootdev" "$boot"
mount_state "$boot" "$bootid" "$bootmm" vfat rw
stage=loop
for n in loop0 loop1; do
    [ -r "/sys/class/block/$n/dev" ]
    IFS=: read -r major minor < "/sys/class/block/$n/dev"
    [ ! -L "/dev/$n" ]
    if [ ! -b "/dev/$n" ]; then
        [ ! -e "/dev/$n" ]
        "$bb" mknod "/dev/$n" b "$major" "$minor"
    fi
    [ "$("$bb" stat -L -c '%t:%T' "/dev/$n")" = "$(printf '%x:%x' "$major" "$minor")" ]
done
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
stage=prepare-handoff
[ ! -e /sysroot/.exitrd ] && [ ! -L /sysroot/.exitrd ]
for p in .exitrd boot rom overlay dev proc sys tmp; do safe_dir "/sysroot/$p"; done
printf '%s\n' "$bootid $bootmm $romid $loop0mm $upperid $loop1mm $rootid $rootmm" > /exitrd/storage.state
# Persistent wrapper follows original layout's atomic install concept.
# Preinit and S99 hooks are disposable lab instrumentation.
[ -d /sysroot/sbin ] && [ ! -L /sysroot/sbin ]
[ -f /sysroot/sbin/mount_root ] && [ ! -L /sysroot/sbin/mount_root ]
[ ! -e /sysroot/sbin/.mount_root.exitrd-new ] && [ ! -L /sysroot/sbin/.mount_root.exitrd-new ]
"$bb" cp "$support/mount_root" /sysroot/sbin/.mount_root.exitrd-new
"$bb" chmod 0755 /sysroot/sbin/.mount_root.exitrd-new
"$bb" mv -f /sysroot/sbin/.mount_root.exitrd-new /sysroot/sbin/mount_root
for p in lib/preinit etc/rc.d; do [ -d "/sysroot/$p" ] && [ ! -L "/sysroot/$p" ] || exit 1; done
[ ! -e /sysroot/lib/preinit/01_exitrd-observe ] && [ ! -L /sysroot/lib/preinit/01_exitrd-observe ]
[ ! -e /sysroot/etc/rc.d/S99zz-exitrd ] && [ ! -L /sysroot/etc/rc.d/S99zz-exitrd ]
"$bb" cp "$support/01_exitrd-observe" /sysroot/lib/preinit/01_exitrd-observe
"$bb" cp "$support/S99zz-exitrd" /sysroot/etc/rc.d/S99zz-exitrd
"$bb" chmod 0755 /sysroot/lib/preinit/01_exitrd-observe /sysroot/etc/rc.d/S99zz-exitrd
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

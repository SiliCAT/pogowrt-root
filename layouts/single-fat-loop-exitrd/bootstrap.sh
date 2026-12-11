#!/bin/sh
# F05 H01 engineering candidate. Render to FAT /boot/init by package builder.
# Stage2 remains test-only, not a production init.
set -eu
export PATH=/bin:/sbin:/usr/bin:/usr/sbin LC_ALL=C
unset LD_LIBRARY_PATH LD_PRELOAD
umask 022
bb=/bin/busybox
stage=entry
trap 'rc=$?; trap - EXIT HUP INT TERM; set +e; echo "EXITRD_BOOTSTRAP_ERROR stage=$stage rc=$rc"; while :; do /bin/busybox sleep 5; done' EXIT
trap 'exit 1' HUP INT TERM
[ "$$" -eq 1 ]
[ "@@PACKAGE_SHA256@@" != "" ]
[ "$BOOT_MNT" = /boot ]
[ -b "$BOOT_DEV" ]
case "$BOOT_DEV" in /dev/*) ;; *) exit 1;; esac
stage=boot-identity
"$bb" awk -v dev="$BOOT_DEV" '
    $2=="/boot" {n++;ok=($1==dev&&$3=="vfat"&&$4~/^ro(,|$)/)}
    END{exit !(n==1&&ok)}
' /proc/self/mounts
"$bb" awk '
    $2=="/proc"&&$3=="proc"{p++}
    $2=="/sys"&&$3=="sysfs"{s++}
    $2=="/dev"&&($3=="tmpfs"||$3=="devtmpfs"){d++}
    END{exit !(p==1&&s==1&&d==1)}
' /proc/self/mounts
boot_mm=$("$bb" awk '$5=="/boot"{print $3}' /proc/self/mountinfo)
boot_id=$("$bb" awk '$5=="/boot"{print $1}' /proc/self/mountinfo)
[ -n "$boot_mm" ] && [ -n "$boot_id" ]
echo "EXITRD_BOOT_SOURCE dev=$BOOT_DEV mm=$boot_mm mount_id=$boot_id"
stage=package
# Package is generated together with this script; SHA is identity, not signature.
pkg=/boot/boot/exitrd-bootstrap.tar.gz
[ -f "$pkg" ] && [ ! -L "$pkg" ]
printf '%s  %s\n' '@@PACKAGE_SHA256@@' "$pkg" | "$bb" sha256sum -c -
stage=management
[ ! -e /exitrd-ram ] && [ ! -L /exitrd-ram ]
"$bb" mkdir /exitrd-ram
"$bb" mount -t tmpfs -o mode=0755,size=32m tmpfs /exitrd-ram
"$bb" mkdir -p /exitrd-ram/.bootstrap /exitrd-ram/exitrd
"$bb" tar -xzf "$pkg" -C /exitrd-ram/.bootstrap
(cd /exitrd-ram/.bootstrap; "$bb" sha256sum -c package.sha256)
"$bb" tar -xzf /exitrd-ram/.bootstrap/runtime.tar.gz -C /exitrd-ram/.bootstrap
(cd /exitrd-ram/.bootstrap/root; "$bb" sha256sum -c ../files.sha256)
# Move entries within the same tmpfs; do not retain a second copy of ELF payload.
for p in /exitrd-ram/.bootstrap/root/*; do
    "$bb" mv "$p" /exitrd-ram/
done
"$bb" mv /exitrd-ram/.bootstrap/stage2 /exitrd-ram/exitrd/stage2
# Optional package-owned tools and lifecycle scripts; no second payload copy.
if [ -d /exitrd-ram/.bootstrap/support ]; then
    "$bb" mv /exitrd-ram/.bootstrap/support /exitrd-ram/exitrd/support
fi
for p in manifest.json files.sha256 aliases.tsv residency.list; do
    "$bb" mv "/exitrd-ram/.bootstrap/$p" /exitrd-ram/exitrd/
done
"$bb" rm /exitrd-ram/.bootstrap/runtime.tar.gz /exitrd-ram/.bootstrap/package.sha256
"$bb" rmdir /exitrd-ram/.bootstrap/root /exitrd-ram/.bootstrap
"$bb" mkdir -p /exitrd-ram/dev /exitrd-ram/proc /exitrd-ram/sys /exitrd-ram/storage/boot /exitrd-ram/sysroot
printf '%s\n' "$BOOT_DEV" > /exitrd-ram/exitrd/boot-dev
printf '%s\n' "$boot_mm" > /exitrd-ram/exitrd/boot-mm
printf '%s\n' "$boot_id" > /exitrd-ram/exitrd/boot-mount-id
# H01: the layout owns its capabilities, not the transport selector.
# Prepare them while the original initramfs module tree is still available.
stage=early-devices
[ ! -L "$BOOT_DEV" ] && [ -b "$BOOT_DEV" ] || exit 1
[ "$("$bb" stat -L -c '%t:%T' "$BOOT_DEV")" = "$(printf '%x:%x' "${boot_mm%:*}" "${boot_mm#*:}")" ]
for spec in console:5:1 null:1:3; do
    name=${spec%%:*}
    mm=${spec#*:}
    [ ! -L "/dev/$name" ] && [ -c "/dev/$name" ] || exit 1
    [ "$("$bb" stat -L -c '%t:%T' "/dev/$name")" = "$mm" ]
done
stage=prepare-loop
if [ ! -r /sys/class/block/loop0/dev ] || [ ! -r /sys/class/block/loop1/dev ]; then
    # Never unload an already resident driver to manufacture the two roles.
    [ ! -d /sys/module/loop ]
    modules="/lib/modules/$(uname -r)"
    [ -f "$modules/loop.ko" ]
    insmod "$modules/loop.ko" max_loop=2
fi
for n in loop0 loop1; do
    IFS=: read -r major minor < "/sys/class/block/$n/dev"
    [ -n "$major" ] && [ -n "$minor" ] || exit 1
    echo "EXITRD_EARLY_LOOP $n dev=$major:$minor"
done
stage=prepare-filesystems
fs_registered() {
    "$bb" awk -v fs="$1" '$NF==fs{ok=1} END{exit !ok}' /proc/filesystems
}
for fs in ext4 squashfs overlay; do
    if ! fs_registered "$fs"; then
        modprobe -v "$fs"
    fi
    fs_registered "$fs"
    echo "EXITRD_EARLY_FS $fs registered"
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
stage=prepare-crc32c
if ! crc32c_ready; then
    # Use the kernel's algorithm alias first; fallback to the generic provider
    # in the matching early module tree. Do not depend on softdep processing.
    modprobe -v crypto-crc32c || :
    if ! crc32c_ready; then
        modprobe -v crc32c_generic
    fi
fi
crc32c_ready
echo EXITRD_EARLY_CRC32C_READY
echo EXITRD_EARLY_CAPABILITIES_READY
stage=move
"$bb" mount -o move /boot /exitrd-ram/storage/boot
"$bb" mount -o move /dev /exitrd-ram/dev
"$bb" mount -o move /sys /exitrd-ram/sys
"$bb" mount -o move /proc /exitrd-ram/proc
stage=switch-root
echo EXITRD_BOOTSTRAP_SWITCH_ROOT
unset INITRAMFS PREINIT BOOT_DEV BOOT_MNT
# Do not clear WDTFD: actual physical watchdog behavior needs separate review.
exec "$bb" switch_root -c /dev/console /exitrd-ram /bin/sh /exitrd/stage2

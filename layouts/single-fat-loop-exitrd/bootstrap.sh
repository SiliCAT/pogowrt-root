#!/bin/sh
# F02c.03 engineering candidate. Render to FAT /boot/init by package builder.
# Stage2 in this experimental package is test-only, not a production init.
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

#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
out=$(realpath "$1")
work=$(mktemp -d "$RUNNER_TEMP/exitrd-h02-kernel.XXXXXX")
version=6.12.71
archive=linux-$version.tar.xz
sha=143e8bc76cc41f831b51aa5e75819bed55bed41f299d35922820f1d2d2b02600
mkdir -p "$out/kernel/modules-root"
cd "$work"
printf '%s  %s\n' "$sha" "$archive" > "$out/kernel/kernel-source.sha256"
curl --fail --location --retry 3 --connect-timeout 15 --max-time 600 \
    -o "$archive" "https://cdn.kernel.org/pub/linux/kernel/v6.x/$archive"
sha256sum -c "$out/kernel/kernel-source.sha256"
tar -xf "$archive"
cd "linux-$version"
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-
export KBUILD_BUILD_USER=armv5lab KBUILD_BUILD_HOST=github-actions
export KBUILD_BUILD_TIMESTAMP='2026-12-11 00:00:00 UTC'
arm-linux-gnueabi-gcc --version
arm-linux-gnueabi-ld --version
make versatile_defconfig
scripts/kconfig/merge_config.sh -m .config "$here/../versatile-lab.config" "$here/modular.config"
make olddefconfig
cp .config "$out/kernel/config"
for value in CONFIG_MODULES=y CONFIG_MODULE_UNLOAD=y CONFIG_BLK_DEV_LOOP=m \
    CONFIG_EXT4_FS=m CONFIG_JBD2=m CONFIG_FS_MBCACHE=m CONFIG_TMPFS=y \
    CONFIG_TMPFS_XATTR=y CONFIG_DEVTMPFS=y CONFIG_OVERLAY_FS=y CONFIG_SQUASHFS=y \
    CONFIG_VFAT_FS=y CONFIG_BLK_DEV_SD=y CONFIG_SCSI_SYM53C8XX_2=y; do
    grep -Fx "$value" .config
done
make -j"$(nproc)" zImage dtbs modules
release=$(make -s kernelrelease)
[ "$release" = "6.12.71-armv5lab-h02" ]
printf '%s\n' "$release" > "$out/kernel/kernelrelease"
cp arch/arm/boot/zImage "$out/kernel/zImage"
cp arch/arm/boot/dts/arm/versatile-pb.dtb "$out/kernel/versatile-pb.dtb"
root="$out/kernel/modules-root"
make INSTALL_MOD_PATH="$root" INSTALL_MOD_STRIP=1 modules_install
# Do not ship build-directory links; retain module dependency metadata.
rm -f "$root/lib/modules/$release/build" "$root/lib/modules/$release/source"
depmod -b "$root" "$release"
{
    for mod in loop ext4 jbd2 mbcache; do
        printf '\n===== %s =====\n' "$mod"
        f=$(modinfo -b "$root" -k "$release" -n "$mod")
        test -f "$f"
        file "$f"
        modinfo "$f"
        v=$(modinfo -F vermagic "$f")
        test "${v%% *}" = "$release"
        modprobe -d "$root" -S "$release" --show-depends "$mod"
    done
} | tee "$out/kernel/module-report.txt"
cp "$out/source-commit.txt" "$out/kernel/"
cp "$here/../versatile-lab.config" "$out/kernel/base.config"
cp "$here/modular.config" "$out/kernel/modular.config"
(cd "$out/kernel"; find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS; sha256sum -c SHA256SUMS)

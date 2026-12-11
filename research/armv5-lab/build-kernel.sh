#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
out=$(realpath "$1")
work=$(mktemp -d "$RUNNER_TEMP/armv5-lab-kernel.XXXXXX")
version=6.12.71
archive=linux-$version.tar.xz
sha=143e8bc76cc41f831b51aa5e75819bed55bed41f299d35922820f1d2d2b02600
mkdir -p "$out/kernel"
cd "$work"
printf '%s  %s\n' "$sha" "$archive" > "$out/kernel-source.sha256"
curl --fail --location --retry 3 --connect-timeout 15 --max-time 600 \
    -o "$archive" "https://cdn.kernel.org/pub/linux/kernel/v6.x/$archive"
sha256sum -c "$out/kernel-source.sha256"
tar -xf "$archive"
cd "linux-$version"
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-
export KBUILD_BUILD_USER=armv5lab KBUILD_BUILD_HOST=github-actions
export KBUILD_BUILD_TIMESTAMP='2026-12-11 00:00:00 UTC'
arm-linux-gnueabi-gcc --version
arm-linux-gnueabi-ld --version
make versatile_defconfig
scripts/kconfig/merge_config.sh -m .config "$here/versatile-lab.config"
make olddefconfig
cp .config "$out/kernel/config"
# Independent observations: print requested and actual values; do not gate build.
while IFS= read -r line; do
    case "$line" in
        CONFIG_*=*) key=${line%%=*};;
        '# CONFIG_'*' is not set') key=$(awk '{print $2}' <<< "$line");;
        *) continue;;
    esac
    printf 'REQUESTED=%s\n' "$line"
    if ! grep -E "^($key=|# $key is not set$)" .config; then
        printf 'ACTUAL=unavailable (%s absent after olddefconfig)\n' "$key"
    fi
done < "$here/versatile-lab.config" | tee "$out/config-observation.log"
make -j"$(nproc)" zImage dtbs
cp arch/arm/boot/zImage "$out/kernel/zImage"
cp arch/arm/boot/dts/arm/versatile-pb.dtb "$out/kernel/versatile-pb.dtb"
make -s kernelrelease > "$out/kernel/kernelrelease"
cp "$out/kernel-source.sha256" "$out/kernel/"
cp "$out/source-commit.txt" "$out/kernel/"
cp "$here/versatile-lab.config" "$out/kernel/requested.config"
(cd "$out/kernel" && sha256sum zImage versatile-pb.dtb config kernelrelease kernel-source.sha256 source-commit.txt requested.config > SHA256SUMS)
cat "$out/kernel/kernelrelease" "$out/kernel/SHA256SUMS"
file "$out/kernel/zImage" "$out/kernel/versatile-pb.dtb"
stat -c '%n %s bytes' "$out/kernel/zImage" "$out/kernel/versatile-pb.dtb"

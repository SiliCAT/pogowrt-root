#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
source "$here/inputs.lock"
out=$(realpath "$1")
work=$(realpath "$2")
mkdir -p "$out"/{procd/original,procd/rebuilt,procd/handoff,management,elf,patches} "$work"
git -C "$repo" rev-parse HEAD > "$out/source-commit.txt"
cp "$here/inputs.lock" "$out/"
bash "$repo/research/exitrd/experiments/fetch-native-input.sh" "$work/native"
printf '%s  %s\n' "$ROOTFS_SHA256" "$work/native/input/root.squashfs" | sha256sum -c -
printf '%s  %s\n' "$ORIGINAL_SHA256" "$work/native/source-root/sbin/procd" | sha256sum -c -
cp "$work/native/source-root/sbin/procd" "$out/procd/original/procd"
cp "$work/native/input/root.squashfs" "$out/root.squashfs"
arm-linux-gnueabi-gcc -march=armv5te -mfloat-abi=soft -static -Os -Wall -Wextra -Werror \
    "$here/controller.c" -o "$out/management/handoff-controller"
curl --fail --location --retry 3 --connect-timeout 20 --max-time 600 \
    "$SDK_URL/$SDK_NAME" -o "$work/$SDK_NAME"
printf '%s  %s\n' "$SDK_SHA256" "$work/$SDK_NAME" | sha256sum -c -
tar --zstd -xf "$work/$SDK_NAME" -C "$work"
cd "$work/$(basename "$SDK_NAME" .tar.zst)"
cat feeds.conf.default | tee "$out/feeds.conf.default"
grep -E '^src-git[^ ]* .*base .*\^[0-9a-f]{7,40}$' feeds.conf.default > feeds.conf
cat feeds.conf
./scripts/feeds update base
git -C feeds/base rev-parse HEAD | tee "$out/base-feed-commit.txt"
./scripts/feeds install -p base procd
recipe=$(realpath package/feeds/base/procd)
grep -Fx "PKG_SOURCE_VERSION:=$PROCD_REV" "$recipe/Makefile"
grep -Fx "PKG_MIRROR_HASH:=$PROCD_MIRROR_HASH" "$recipe/Makefile"
cp "$recipe/Makefile" "$out/procd-recipe.txt"
printf 'CONFIG_PACKAGE_procd=m\n# CONFIG_ALL_KMODS is not set\n# CONFIG_ALL_NONSHARED is not set\n# CONFIG_ALL is not set\n' > .config
make defconfig
cp .config "$out/sdk.config"
grep -E '^CONFIG_PACKAGE_procd=[ym]$' .config
# Retain the SDK's prepared source and stripped APK payload for this
# research build. SDK auto-remove otherwise deletes both after packaging.
# Keep the same override for P1 and P2; do not change the package recipe.
sdk_make=(make CONFIG_AUTOREMOVE=)
source_name=procd-2026.02.20~2881a59f
package_name="$source_name-r1.apk"
package_path="bin/packages/arm_xscale/base/$package_name"
copy_procd() {
    local dest=$1
    local -a candidates
    mapfile -t candidates < <(find build_dir -type f -path '*/procd-default/procd-*/ipkg-arm_xscale/procd/sbin/procd' | sort)
    printf 'PACKAGE_BINARY_CANDIDATE=%s\n' "${candidates[@]}"
    [[ ${#candidates[@]} == 1 ]]
    # ipkg-arm_xscale is the stripped payload used by apk mkpkg;
    # .pkgdir is the staging copy, not the actual APK input.
    cp "${candidates[0]}" "$dest/procd"
    cp "$package_path" "$dest/$package_name"
    sha256sum "$dest/procd" "$dest/$package_name"
}
test ! -e "$package_path"
"${sdk_make[@]}" -j2 package/feeds/base/procd/compile V=s
copy_procd "$out/procd/rebuilt"

# Generate the patch from the exact prepared P1 source, before cleaning.
mapfile -t sources < <(find build_dir -type f -path "*/procd-default/$source_name/state.c" | sort)
printf 'PREPARED_SOURCE_CANDIDATE=%s\n' "${sources[@]}"
[[ ${#sources[@]} == 1 ]]
cp "${sources[0]}" "$out/patches/state.c.original"
python3 "$here/make-patch.py" "$out/patches/state.c.original" > "$out/patches/handoff.patch"
# Exercise the generated patch against the frozen source before rebuilding.
# This is a patch application operation, not a guest acceptance report.
patch --batch --forward -o "$out/patches/state.c.patched" "$out/patches/state.c.original" < "$out/patches/handoff.patch"
mkdir -p "$recipe/patches"
test ! -e "$recipe/patches/999-phr-handoff.patch"
cp "$out/patches/handoff.patch" "$recipe/patches/999-phr-handoff.patch"
"${sdk_make[@]}" package/feeds/base/procd/clean V=s
# The clean target may leave a packaged APK in bin/; remove that exact
# research output so that it cannot be mistaken for the P2 artifact.
rm -f "$package_path"
"${sdk_make[@]}" -j2 package/feeds/base/procd/compile V=s
copy_procd "$out/procd/handoff"
for name in original rebuilt handoff; do
    readelf -h -l -d -A "$out/procd/$name/procd" > "$out/elf/$name.txt"
    stat -c '%n %s bytes' "$out/procd/$name/procd"
done
readelf -h -l -d -A "$out/management/handoff-controller" > "$out/elf/controller.txt"
stat -c '%n %s bytes' "$out/management/handoff-controller"
(cd "$out"; find procd management elf patches -type f -print0 | sort -z | xargs -0 sha256sum; sha256sum root.squashfs inputs.lock sdk.config procd-recipe.txt base-feed-commit.txt source-commit.txt) > "$out/SHA256SUMS"

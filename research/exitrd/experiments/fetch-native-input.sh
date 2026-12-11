#!/usr/bin/env bash
# Fixed official published image; no apk install, no firmware write.
set -euo pipefail
export LC_ALL=C
out=$(realpath -- "$1")
mkdir -p "$out/input"
base=https://downloads.openwrt.org/releases/25.12.0/targets/kirkwood/generic
image=openwrt-25.12.0-kirkwood-generic-cloudengines_pogoplugv4-squashfs-sysupgrade.bin
manifest=openwrt-25.12.0-kirkwood-generic.manifest
image_sha=71c27ef16c98be8dbe649b4d77b207313235a87e815e1d4cbc6af6eb3498b079
manifest_sha=65e6c4b53b44a84837df1be890cf83a8c1526dfab0e52b10eb99b4ccf77fa7e9
cd "$out/input"
printf '%s\n' "$base/$image" "$base/$manifest" > urls.txt
printf '%s  %s\n' "$image_sha" "$image" "$manifest_sha" "$manifest" > expected.sha256
for name in "$image" "$manifest"; do
    curl --fail --location --retry 3 --connect-timeout 15 --max-time 180 \
        --output "$name" "$base/$name"
done
sha256sum -c expected.sha256
echo '===== N01 target manifest ====='
awk '$1=="procd" || $1=="libc" || $1=="libgcc" || $1 ~ /^libubox/ || $1 ~ /^libubus/ || $1 ~ /^libudebug/ {print}' "$manifest"
# This is explicit admission of fixed input for the research experiment.
# The release-wide manifest is not proof of the installed package database.
awk '$1=="procd" {n++; if ($NF=="2026.02.20~2881a59f-r1") good++} END {exit !(n==1&&good==1)}' "$manifest"
tar -tf "$image" > tar-members.txt
cat tar-members.txt
mapfile -t members < <(grep -E '^(\./)?sysupgrade-[^/]+/root$' tar-members.txt)
[[ "${#members[@]}" == 1 ]]
tar -xOf "$image" "${members[0]}" > root.squashfs
sha256sum root.squashfs
unsquashfs -s root.squashfs
# Only extract to a fresh private directory; no mounts or target execution.
unsquashfs -no-xattrs -no-progress -processors 2 -d "$out/source-root" root.squashfs \
    sbin/procd lib usr/lib etc/openwrt_release etc/openwrt_version
for f in etc/openwrt_release etc/openwrt_version; do
    if [[ -f "$out/source-root/$f" ]]; then
        printf '\n===== %s =====\n' "$f"
        cat "$out/source-root/$f"
    fi
done
echo '===== Extracted APK database paths (if present) ====='
find "$out/source-root" -path '*/apk/db/*' -printf '%P\n' | LC_ALL=C sort
echo 'N01_SOURCE_EXTRACTED=YES'

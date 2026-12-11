#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
layout="$here/../../../layouts/single-fat-loop-exitrd"
out=$(realpath "$1")
image=$(realpath "$2")
bundle=$(realpath "$3")
case_id=$4
case "$case_id" in C00|C01|C02|C03|C04|C05|C06) ;; *) exit 2;; esac
printf '%s  %s\n' aaa183cb110590bbaeec9d1a8288e4754c9d0a16b679f7427a084cb7a3b61629 "$image" \
    e8191fb45cefd0caa2309e6b748d91c48908dd4fa012383c412a026582f48c0a "$bundle" | sha256sum -c -
mkdir "$out/bundle"
tar -xzf "$bundle" -C "$out/bundle"
printf '%s  %s\n' 347eb1e34a6e8dc5a400b11b4ca99108708fcff5f97d2979f2dfe4358c2a633c "$out/bundle/manifest.json" | sha256sum -c -
g="$out/guest"
mkdir "$g"
cp -a "$out/bundle/root/." "$g/"
mkdir -p "$g"/{dev,proc,sys,ram,boot,rom,upper,live}
sudo -n mknod "$g/dev/console" c 5 1
sudo -n chmod 0600 "$g/dev/console"
install -m 0755 "$here/init" "$g/init"
printf '%s\n' "$case_id" > "$g/case"
python3 "$layout/make-verify-plan.py" "$out/bundle/manifest.json" > "$g/verify-plan.tsv"
cp "$g/verify-plan.tsv" "$out/verify-plan.txt"
cat "$out/verify-plan.txt"
arm-linux-gnueabi-gcc -march=armv5te -mfloat-abi=soft -Os -Wall -Wextra -Werror \
    -static "$layout/verify-live.c" -o "$g/bin/verify-live"
arm-linux-gnueabi-gcc -march=armv5te -mfloat-abi=soft -Os -Wall -Wextra -Werror \
    -static "$here/../loop-lab.c" -o "$g/bin/loop-lab"
sh -n "$g/init"
(cd "$g" && find . -print0 | sort -z | cpio --null -o -H newc --owner=0:0) | gzip -n > "$out/initramfs.cpio.gz"
truncate -s 96M "$out/lab-fat.img"
mkfs.fat -F 32 -n BOOT "$out/lab-fat.img"
truncate -s 32M "$out/overlay.img"
mkfs.ext4 -F -m 0 "$out/overlay.img"
mcopy -i "$out/lab-fat.img" "$image" ::/pogowrt.squashfs
mcopy -i "$out/lab-fat.img" "$bundle" ::/runtime.tar.gz
mcopy -i "$out/lab-fat.img" "$out/overlay.img" ::/overlay.img
sha256sum "$g/bin/verify-live" "$g/bin/loop-lab" "$out/initramfs.cpio.gz" "$out/lab-fat.img" > "$out/before.sha256"
cat "$out/before.sha256"

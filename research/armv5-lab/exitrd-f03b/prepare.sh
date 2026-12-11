#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
umask 022
here=$(cd "$(dirname "$0")" && pwd)
layout="$here/../../../layouts/single-fat-loop-exitrd"
out=$(realpath "$1")
image=$(realpath "$2")
bundle=$(realpath "$3")
case_id=$4
case "$case_id" in B01|B02|B03|B04) ;; *) exit 2;; esac
printf '%s  %s\n' aaa183cb110590bbaeec9d1a8288e4754c9d0a16b679f7427a084cb7a3b61629 "$image" \
    e8191fb45cefd0caa2309e6b748d91c48908dd4fa012383c412a026582f48c0a "$bundle" | sha256sum -c -
mkdir "$out/bundle" "$out/package" "$out/guest"
tar -xzf "$bundle" -C "$out/bundle"
g="$out/guest"
cp -a "$out/bundle/root/." "$g/"
mkdir -p "$g"/{dev,proc,sys,boot}
sudo -n mknod "$g/dev/console" c 5 1
sudo -n chmod 0600 "$g/dev/console"
install -m 0755 "$here/../exitrd-f02c-bootstrap/adapter" "$g/init"
cp "$bundle" "$out/package/runtime.tar.gz"
install -m 0755 "$layout/stage2.sh" "$out/package/stage2"
p="$out/package/support"
mkdir "$p"
arm-linux-gnueabi-gcc -march=armv5te -mfloat-abi=soft -Os -Wall -Wextra -Werror -static "$layout/storage-tool.c" -o "$p/storage-tool"
arm-linux-gnueabi-gcc -march=armv5te -mfloat-abi=soft -Os -Wall -Wextra -Werror -static "$layout/verify-live.c" -o "$p/verify-live"
printf '%s  %s\n' 347eb1e34a6e8dc5a400b11b4ca99108708fcff5f97d2979f2dfe4358c2a633c "$out/bundle/manifest.json" | sha256sum -c -
python3 "$layout/make-verify-plan.py" "$out/bundle/manifest.json" > "$p/verify-plan.tsv"
cp "$p/verify-plan.tsv" "$out/verify-plan.txt"
printf '%s  %s\n' aaa183cb110590bbaeec9d1a8288e4754c9d0a16b679f7427a084cb7a3b61629 pogowrt.squashfs > "$p/rootfs.sha256"
install -m 0755 "$layout/mount_root.sh" "$p/mount_root"
for name in 01_exitrd-observe S99zz-exitrd collect; do install -m 0755 "$here/../exitrd-f02c-native/$name" "$p/$name"; done
install -m 0755 "$here/stable" "$p/stable"
install -m 0755 "$layout/list-services" "$p/list-services"
install -m 0644 "$layout/service-keys.uc" "$p/service-keys.uc"
python3 "$here/derive.py" "$layout/exit-transaction.c" "$out/exit-transaction.generated.c"
arm-linux-gnueabi-gcc -march=armv5te -mfloat-abi=soft -Os -Wall -Wextra -Werror -static -I "$layout" "$out/exit-transaction.generated.c" -o "$p/exit-transaction"
arm-linux-gnueabi-gcc -march=armv5te -mfloat-abi=soft -Os -Wall -Wextra -Werror -static "$here/worker.c" -o "$p/worker"
printf '%s\n' "$case_id" > "$p/scenario"
cp "$p/scenario" "$out/scenario.txt"
sh -n "$p/list-services"
sha256sum "$p/exit-transaction" > "$out/transaction.sha256"
for name in mount_root 01_exitrd-observe S99zz-exitrd collect stable; do sh -n "$p/$name"; done
readelf -h -A "$p/storage-tool" "$p/verify-live" "$p/exit-transaction" > "$out/support-elf.txt"
(cd "$out/package"; sha256sum runtime.tar.gz stage2 support/* > package.sha256)
tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner \
    -C "$out/package" -cf - runtime.tar.gz stage2 package.sha256 support | gzip -n > "$out/exitrd-bootstrap.tar.gz"
sha=$(sha256sum "$out/exitrd-bootstrap.tar.gz"); sha=$(printf '%s' "$sha" | cut -d' ' -f1)
sed "s/@@PACKAGE_SHA256@@/$sha/g" "$layout/bootstrap.sh" > "$out/boot-init"
sh -n "$out/boot-init"
sh -n "$out/package/stage2"
sh -n "$here/../exitrd-f02c-bootstrap/adapter"
(cd "$g" && find . -print0 | sort -z | cpio --null -o -H newc --owner=0:0) | gzip -n > "$out/initramfs.cpio.gz"
truncate -s 96M "$out/lab-fat.img"
mkfs.fat -F 32 -n BOOT "$out/lab-fat.img"
truncate -s 32M "$out/overlay.img"
mkfs.ext4 -F -m 0 "$out/overlay.img"
mmd -i "$out/lab-fat.img" ::/boot ::/openwrt
mcopy -i "$out/lab-fat.img" "$out/boot-init" ::/boot/init
mcopy -i "$out/lab-fat.img" "$out/exitrd-bootstrap.tar.gz" ::/boot/exitrd-bootstrap.tar.gz
mcopy -i "$out/lab-fat.img" "$image" ::/openwrt/pogowrt.squashfs
mcopy -i "$out/lab-fat.img" "$out/overlay.img" ::/openwrt/overlay.img
sha256sum "$out/boot-init" "$out/exitrd-bootstrap.tar.gz" "$out/initramfs.cpio.gz" "$out/lab-fat.img" "$out/overlay.img" > "$out/before.sha256"
cat "$out/before.sha256"
cp "$out/boot-init" "$out/boot-init.txt"

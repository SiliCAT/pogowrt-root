#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
umask 022
here=$(cd "$(dirname "$0")" && pwd)
image=$(realpath "$1")
runtime=$(realpath "$2")
mkdir "$3"
out=$(realpath "$3")
printf '%s  %s\n' 4851770a17246d2336e2e4c62de232404a0e6d8c39375041b6649fe177521f5d "$image" \
 77c7a1ece2a7626b6ba68172da6db1cdc54c46603d01aff37a4f9e194a779c34 "$runtime" | sha256sum -c -
mkdir -p "$out/work/runtime" "$out/work/package/support" "$out/delivery/boot" "$out/evidence"
work="$out/work"
p="$work/package/support"
tar -xzf "$runtime" -C "$work/runtime"
printf '%s  %s\n' dd33c3f3b297406152d819968b6aa1700932414be968cb7cdb6efbcb30d6d32e "$work/runtime/manifest.json" | sha256sum -c -
cp "$runtime" "$work/package/runtime.tar.gz"
install -m 0755 "$here/stage2-layout.sh" "$work/package/stage2"
cc=arm-linux-gnueabi-gcc
flags=(-march=armv5te -mfloat-abi=soft -Os -Wall -Wextra -Werror -static)
"$cc" "${flags[@]}" "$here/storage-tool.c" -o "$p/storage-tool"
"$cc" "${flags[@]}" "$here/verify-live.c" -o "$p/verify-live"
"$cc" "${flags[@]}" "$here/transaction.c" -o "$p/exit-transaction"
"$cc" "${flags[@]}" "$here/request.c" -o "$p/exitrd"
python3 "$here/make-verify-plan.py" "$work/runtime/manifest.json" > "$p/verify-plan.tsv"
printf '%s  %s\n' 4851770a17246d2336e2e4c62de232404a0e6d8c39375041b6649fe177521f5d pogowrt.squashfs > "$p/rootfs.sha256"
install -m 0755 "$here/mount_root.sh" "$p/mount_root"
install -m 0755 "$here/list-services" "$p/list-services"
install -m 0644 "$here/service-keys.uc" "$p/service-keys.uc"
for name in "$work/package/stage2" "$p/mount_root" "$p/list-services"; do sh -n "$name"; done
(cd "$work/package"; sha256sum runtime.tar.gz stage2 support/* > package.sha256)
tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner \
 -C "$work/package" -cf - runtime.tar.gz stage2 package.sha256 support | gzip -n > "$out/delivery/boot/exitrd-bootstrap.tar.gz"
sha=$(sha256sum "$out/delivery/boot/exitrd-bootstrap.tar.gz")
sha=$(printf '%s' "$sha" | cut -d' ' -f1)
sed "s/@@PACKAGE_SHA256@@/$sha/g" "$here/bootstrap.sh" > "$out/delivery/boot/init"
chmod 0755 "$out/delivery/boot/init"
sh -n "$out/delivery/boot/init"
(cd "$out/delivery"; sha256sum boot/init boot/exitrd-bootstrap.tar.gz > SHA256SUMS)
cat "$out/delivery/SHA256SUMS"
cat > "$out/delivery/README.txt" <<'EOF'
F05.09 nonpersistent engineering candidate. NOT FOR PHYSICAL DEPLOYMENT.
Requires exact frozen pogowrt.squashfs (SHA256 4851770a17246d2336e2e4c62de232404a0e6d8c39375041b6649fe177521f5d).
EXT4 overlay image is provisioned separately. No formatting or overlay image shipped.
Only boot/init and boot/exitrd-bootstrap.tar.gz are FAT payload.
Controller and requester retain disposable QEMU lab guard. Physical sd-init, drivers,
device nodes, watchdog, arbitrary live-root admission and old-upper migration not qualified.
Requires immutable /.exitrd and /boot directories in the frozen SquashFS.
No automatic startup-triggered exit. Administrator request /.exitrd/exitrd/support/exitrd reboot is a handoff,
not success acknowledgement. Exit all live sessions; residual tasks block transaction.
Native reboot bypass is not prevented. This is NOT a production shutdown replacement.
EOF

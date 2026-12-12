#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
umask 022
here=$(cd "$(dirname "$0")" && pwd)
image=$(realpath "$1")
runtime=$(realpath "$2")
mkdir "$3"
out=$(realpath "$3")
printf '%s  %s\n' 322f31850a71fc2a83b45076a08520f5d42f1762957435932b35f4b783c72f9a "$image" \
 bb1d439e2166cc81c253f733074c3e89b0711d581877319cff32994e3a08c2d2 "$runtime" | sha256sum -c -
mkdir -p "$out/work/runtime" "$out/work/package/support" "$out/delivery/boot" "$out/evidence"
work="$out/work"
p="$work/package/support"
tar -xzf "$runtime" -C "$work/runtime"
# The complete runtime archive is already pinned above. Verify its manifest's
# source binding directly, rather than duplicate a digest of its member.
python3 - "$image" "$work/runtime/manifest.json" <<'PY'
import hashlib, json, sys
from pathlib import Path
image, manifest = map(Path, sys.argv[1:])
with image.open("rb") as f:
    source = {"sha256": hashlib.file_digest(f, "sha256").hexdigest(),
              "bytes": image.stat().st_size}
if json.loads(manifest.read_text())["source"] != source:
    raise SystemExit("runtime source identity mismatch")
PY
cp "$runtime" "$work/package/runtime.tar.gz"
install -m 0755 "$here/stage2-layout.sh" "$work/package/stage2"
cc=arm-linux-gnueabi-gcc
flags=(-march=armv5te -mfloat-abi=soft -Os -Wall -Wextra -Werror -static)
"$cc" "${flags[@]}" "$here/storage-tool.c" -o "$p/storage-tool"
"$cc" "${flags[@]}" "$here/verify-live.c" -o "$p/verify-live"
"$cc" "${flags[@]}" "$here/transaction.c" -o "$p/exit-transaction"
"$cc" "${flags[@]}" "$here/request.c" -o "$p/exitrd"
python3 "$here/make-verify-plan.py" "$work/runtime/manifest.json" > "$p/verify-plan.tsv"
printf '%s  %s\n' 322f31850a71fc2a83b45076a08520f5d42f1762957435932b35f4b783c72f9a pogowrt.squashfs > "$p/rootfs.sha256"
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
F05.10 retained-FAT engineering candidate. NOT FOR PHYSICAL DEPLOYMENT.
Requires exact frozen pogowrt.squashfs (SHA256 322f31850a71fc2a83b45076a08520f5d42f1762957435932b35f4b783c72f9a).
EXT4 overlay image is provisioned separately. No formatting or overlay image shipped.
Only boot/init and boot/exitrd-bootstrap.tar.gz are FAT payload.
Controller and requester retain disposable QEMU lab guard. Physical sd-init, drivers,
device nodes, watchdog, arbitrary live-root admission and old-upper migration not qualified.
Requires immutable /.exitrd directory in the frozen SquashFS.
No automatic startup-triggered exit. Administrator request /.exitrd/exitrd/support/exitrd reboot is a handoff,
not success acknowledgement. Exit all live sessions; residual tasks block transaction.
Native reboot bypass is not prevented. This is NOT a production shutdown replacement.
EOF

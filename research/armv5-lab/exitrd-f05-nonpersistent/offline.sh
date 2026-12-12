#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
out=$(realpath "$1")
img="$out/overlay.offline.img"
# debugfs read-only; its status alone is not sufficient for absence.
absent() {
    local target=$1 output
    output=$(debugfs -R "stat $target" "$img" 2>&1)
    printf '%s\n' "$output"
    grep -Fq 'File not found by ext2_lookup' <<< "$output"
    ! grep -Eq '^Inode:' <<< "$output"
}
absent /p1-root/upper/sbin/exitrd
if [[ "$VARIANT" == B ]]; then
    absent /p1-root/upper/sbin/mount_root
else
    debugfs -R "dump /p1-root/upper/sbin/mount_root $out/wrapper.offline" "$img"
    tar -xOzf "$out/delivery/boot/exitrd-bootstrap.tar.gz" support/mount_root > "$out/wrapper.expected"
    cmp "$out/wrapper.offline" "$out/wrapper.expected"
fi
debugfs -R 'ls -p /p1-root/upper' "$img" 2>&1
for d in sbin dev .exitrd boot rom overlay proc sys tmp; do
    echo "===== upper/$d ====="
    debugfs -R "ls -p /p1-root/upper/$d" "$img" 2>&1
done
echo F05_NONPERSISTENT_OFFLINE_GATE=PASS

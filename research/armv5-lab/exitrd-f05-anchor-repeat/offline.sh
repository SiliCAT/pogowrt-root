#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
out=$(realpath "$1")
img="$out/overlay.offline.img"
absent() {
    local target=$1 output
    output=$(debugfs -R "stat $target" "$img" 2>&1)
    printf '%s\n' "$output"
    grep -Fq 'File not found by ext2_lookup' <<< "$output"
    ! grep -Eq '^Inode:' <<< "$output"
}
for path in .exitrd boot sbin/exitrd sbin/mount_root sbin/.mount_root.exitrd-new dev/console; do
    absent "/p1-root/upper/$path"
done
if [[ "$CYCLE" == 1 ]]; then
    absent /p1-root/upper/exitrd-repeat-marker
else
    debugfs -R "dump /p1-root/upper/exitrd-repeat-marker $out/repeat-marker.offline" "$img"
    printf '%s\n' 'ExitRD F05.08 second cycle' > "$out/repeat-marker.expected"
    cmp "$out/repeat-marker.offline" "$out/repeat-marker.expected"
fi
debugfs -R 'ls -p /p1-root/upper' "$img" 2>&1
echo "F05_STATIC_OFFLINE_GATE=PASS cycle=$CYCLE"

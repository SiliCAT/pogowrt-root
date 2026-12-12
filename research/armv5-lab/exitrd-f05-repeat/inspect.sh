#!/usr/bin/env bash
# F05.07.01 read-only inspection of the first clean cycle's extracted upper.
set -euo pipefail
export LC_ALL=C
out=$(realpath "$1")
img="$out/overlay.offline.img"
root=/p1-root/upper
for path in .exitrd sbin/exitrd sbin/mount_root; do
    echo "===== F05_REPEAT_OBJECT $path ====="
    debugfs -R "stat $root/$path" "$img" 2>&1
done | tee "$out/repeat-objects.txt"
debugfs -R "ls -p $root/.exitrd" "$img" 2>&1 | tee "$out/repeat-directory.txt"
debugfs -R "dump $root/sbin/mount_root $out/repeat-wrapper" "$img"
tar -xOzf "$out/delivery/boot/exitrd-bootstrap.tar.gz" support/mount_root > "$out/repeat-wrapper.expected"
cmp "$out/repeat-wrapper" "$out/repeat-wrapper.expected"
# Stat output must describe actual objects, not debugfs's sometimes-zero status.
grep -Eq 'Type:[[:space:]]+directory' "$out/repeat-objects.txt"
grep -F 'Fast link dest: "/.exitrd/exitrd/support/exitrd"' "$out/repeat-objects.txt"
grep -Eq 'Type:[[:space:]]+regular' "$out/repeat-objects.txt"
# debugfs ls -p records use /inode/mode/uid/gid/name/size/.
awk -F/ '
    /^\/[0-9]+\// {if($6==".")dot++;else if($6=="..")parent++;else if($6!="")other++}
    END{exit !(dot==1&&parent==1&&other==0)}
' "$out/repeat-directory.txt"
sha256sum "$out/lab-fat.img" > "$out/second-fat-before.sha256"
echo F05_REPEAT_PERSISTENT_OBJECTS_READY

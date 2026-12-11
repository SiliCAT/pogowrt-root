#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
out=$(realpath "$1")
e="$out/evidence"
mkdir "$e/extracted"
tar -xzf "$out/delivery/boot/exitrd-bootstrap.tar.gz" -C "$e/extracted"
{
 printf '===== Delivery =====\n'
 (cd "$out/delivery"; find . -type f -printf '%P %s bytes\n' | sort; sha256sum boot/init boot/exitrd-bootstrap.tar.gz)
 printf '===== Package contents =====\n'
 tar -tvzf "$out/delivery/boot/exitrd-bootstrap.tar.gz"
 printf '===== Extracted package fingerprints =====\n'
 (cd "$e/extracted"; find . -type f -print0 | sort -z | xargs -0 sha256sum)
 printf '===== Static helper ELF observations =====\n'
 for name in storage-tool verify-live exit-transaction exitrd; do
   printf '\n===== %s =====\n' "$name"
   stat -c '%s bytes' "$e/extracted/support/$name"
   readelf -W -h -l -d -A "$e/extracted/support/$name"
 done
 printf '===== Startup instrumentation names in extracted stage2 =====\n'
 rc=0
 grep -nE 'S99zz-exitrd|01_exitrd-observe|/support/stable|/support/collect' "$e/extracted/stage2" || rc=$?
 printf 'OBS_GREP_RC=%s\n' "$rc"
 printf '===== Entry installation =====\n'
 rc=0
 grep -nE '/sbin/exitrd|support/exitrd' "$e/extracted/stage2" || rc=$?
 printf 'OBS_GREP_RC=%s\n' "$rc"
} > "$e/layout-report.txt" 2>&1
cat "$e/layout-report.txt"

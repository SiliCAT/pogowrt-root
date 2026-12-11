#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$(realpath "$1")
root=$(realpath "$2")
case_id=$3
case "$case_id" in D01|D02a|D02b|D03a|D03b|D04a|D04b|D05a|D05b|D06) ;; *) exit 2;; esac
ref="$here/../procd-f07"
bash "$ref/prepare-exit.sh" "$out" "$root" R02 exit
g="$out/guest"
# Freeze the B helper byte identity before generating a derivative.
printf '%s  %s\n' e5382ba7c5cf70f36931e4a69d13234599abe5c9 "$ref/exit-lab.c" > "$out/reference-git-blob.txt"
actual=$(git hash-object "$ref/exit-lab.c")
test "$actual" = e5382ba7c5cf70f36931e4a69d13234599abe5c9
python3 "$here/derive.py" "$ref/exit-lab.c" "$out/f07-d-generated.c"
arm-linux-gnueabi-gcc -march=armv5te -mfloat-abi=soft -Os -Wall -Wextra -Werror \
    -I "$ref" -I "$here" -static "$out/f07-d-generated.c" -o "$g/bin/f07-exit-lab"
arm-linux-gnueabi-gcc -march=armv5te -mfloat-abi=soft -Os -Wall -Wextra -Werror \
    -static "$here/worker.c" -o "$g/bin/f07-worker"
install -m 0755 "$here/stable" "$g/f07/stable"
install -m 0755 "$here/list-services" "$g/f07/list-services"
install -m 0644 "$here/service-keys.uc" "$g/f07/service-keys.uc"
install -m 0755 "$here/register-late" "$g/f07/register-late"
printf '%s\n' "$case_id" > "$g/f07/scenario"
printf '%s\n' "$case_id" > "$out/scenario.txt"
# Ensure script syntax using host shell; runtime behavior remains a guest observation.
for f in "$here/stable" "$here/list-services" "$here/register-late"; do sh -n "$f"; done
(cd "$g" && find . -print0 | sort -z | cpio --null -o -H newc --owner=0:0) | gzip -n > "$out/initramfs.cpio.gz"
sha256sum "$g/bin/f07-exit-lab" "$g/bin/f07-worker" "$out/initramfs.cpio.gz" > "$out/f07-d-input.sha256"
cat "$out/f07-d-input.sha256"

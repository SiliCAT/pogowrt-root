#!/usr/bin/env bash
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
scratch=$1 bin=$2 plugin=$3 mode=$4 host_ns=$5
[[ $$ -eq 1 && "$(readlink /proc/self/ns/mnt)" != "$host_ns" ]]
mkdir "$scratch"/{lower,upper,work,merged,ram}
mount -t tmpfs -o size=32m tmpfs "$scratch/ram"
ram="$scratch/ram"
mkdir -p "$ram"/{bin,lib,proc,oldroot}
cp -p "$bin" "$ram/bin/resident-dynamic"
cp -p "$plugin" "$ram/lib/libprobe.so"
mkdir -p "$scratch/lower"/{exitrd,lib}
cp -p "$plugin" "$scratch/lower/lib/libprobe.so"
cmp "$ram/lib/libprobe.so" "$scratch/lower/lib/libprobe.so"
# Resolve the actual PT_INTERP and dependencies of the trusted locally built ELF.
interp=$(readelf -l "$bin" | sed -n 's/.*Requesting program interpreter: \(.*\)\].*/\1/p')
[[ "$interp" == /* && -f "$interp" ]]
echo "ORIGINAL_PT_INTERP=$interp"
cp -pL "$interp" "$ram/lib/ld-runtime.so"
deps=$(ldd "$bin")
printf '%s\n' "$deps"
if grep -q 'not found' <<< "$deps"; then exit 1; fi
libs=$(awk '$2=="=>" && $3 ~ /^\// {print $3}' <<< "$deps")
while IFS= read -r lib; do
    [[ -n "$lib" ]] || continue
    [[ -f "$lib" ]]
    cp -pL "$lib" "$ram/lib/${lib##*/}"
done <<< "$libs"
[[ -f "$ram/lib/libc.so.6" ]]
sha256sum "$ram/bin/resident-dynamic" "$ram/lib/"*
du -sk "$ram"
mount -t overlay overlay -o "lowerdir=$scratch/lower,upperdir=$scratch/upper,workdir=$scratch/work" "$scratch/merged"
mount --move "$ram" "$scratch/merged/exitrd"
mount -t proc proc "$scratch/merged/exitrd/proc"
# PT_INTERP of the app still names the normal host path, absent in the live root.
# Invoke the RAM copy explicitly; no LD_PRELOAD or inherited search-path variables.
exec env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C chroot "$scratch/merged" \
    /exitrd/lib/ld-runtime.so --inhibit-cache --library-path /exitrd/lib \
    /exitrd/bin/resident-dynamic "$mode"

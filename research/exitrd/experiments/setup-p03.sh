#!/usr/bin/env bash
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
scratch=$1 bin=$2 mode=$3 host_ns=$4
[[ $$ -eq 1 && "$(readlink /proc/self/ns/mnt)" != "$host_ns" ]]
mkdir "$scratch"/{lower,upper,work,merged,ram}
mount -t tmpfs -o size=16m tmpfs "$scratch/ram"
mkdir -p "$scratch/ram"/{bin,proc,oldroot}
cp "$bin" "$scratch/ram/bin/resident"
mkdir "$scratch/lower/exitrd"
printf 'P03 old-root reference\n' > "$scratch/lower/marker"
# upper/work need a common filesystem; scratch is tmpfs.
mount -t overlay overlay -o "lowerdir=$scratch/lower,upperdir=$scratch/upper,workdir=$scratch/work" "$scratch/merged"
mount --move "$scratch/ram" "$scratch/merged/exitrd"
mount -t proc proc "$scratch/merged/exitrd/proc"
exec chroot "$scratch/merged" /exitrd/bin/resident "$mode"

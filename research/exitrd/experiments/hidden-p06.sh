#!/usr/bin/env bash
# Separate tiny tmpfs-only experiment. No loop or real devices.
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
scratch=$1 host_ns=$2
[[ $$ -eq 1 && "$(readlink /proc/self/ns/mnt)" != "$host_ns" ]]
mkdir "$scratch"/{lower,data,merged}
mount -t tmpfs tmpfs "$scratch/lower"
mount -t tmpfs tmpfs "$scratch/data"
mkdir "$scratch/data"/{upper,work}
printf 'lower bytes\n' > "$scratch/lower/lower-marker"
mount -t overlay overlay -o "lowerdir=$scratch/lower,upperdir=$scratch/data/upper,workdir=$scratch/data/work" "$scratch/merged"
printf 'before hide\n' > "$scratch/merged/writable"
echo '===== P06.01 visible ====='
findmnt -M "$scratch/lower"; findmnt -M "$scratch/data"; findmnt -M "$scratch/merged"
umount "$scratch/lower"
umount "$scratch/data"
if findmnt -n -M "$scratch/lower" || findmnt -n -M "$scratch/data"; then exit 1; fi
echo LOWER_UPPER_VISIBLE_MOUNTS_GONE=YES
[[ "$(cat "$scratch/merged/lower-marker")" == 'lower bytes' ]]
[[ "$(cat "$scratch/merged/writable")" == 'before hide' ]]
printf 'after hide\n' > "$scratch/merged/writable"
printf 'new file\n' > "$scratch/merged/new"
[[ "$(cat "$scratch/merged/writable")" == 'after hide' ]]
[[ "$(cat "$scratch/merged/new")" == 'new file' ]]
sync -f "$scratch/merged"
echo HIDDEN_LOWER_READ_UPPER_WRITE=YES
findmnt -M "$scratch/merged"
umount "$scratch/merged"
if findmnt -n -M "$scratch/merged"; then exit 1; fi
echo HIDDEN_OVERLAY_UNMOUNTED=YES
echo '===== P06.01-02 Completed ====='

#!/usr/bin/env bash
# J01-08: P06 topology + P03 static resident PID1.
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
scratch=$1
evidence=$2
recipe=$3
host_ns=$4
binary=$5
[[ $$ -eq 1 ]]
ns=$(readlink /proc/self/ns/mnt)
[[ "$ns" != "$host_ns" ]]
echo "LAB_MOUNT_NS=$ns"
echo "NAMESPACE_ISOLATION=OK"

ram="$scratch/ram"
mkdir "$ram"
mount -t tmpfs -o size=64m tmpfs "$ram"
mkdir -p "$ram"/{storage/boot,storage/rom,storage/upper,sysroot,bin,proc,sys,dev,etc}
boot="$ram/storage/boot"
data="$ram/storage/upper"
lower="$ram/storage/rom"
merged="$ram/sysroot"
fat="$scratch/fat.img"
echo "RAM_CREATED_BEFORE_STORAGE=YES"

loop_identity() {
    losetup -l -n -O BACK-INO,BACK-MAJ:MIN "$1" |
        awk 'NF==2 {print $1, $2; n++} END {exit n!=1}'
}
bind_owned() {
    local file=$1 record=$2 dev identity expected
    shift 2
    # Explicit returns: Bash command substitution may clear errexit.
    expected=$(stat -c '%i %Hd:%Ld' "$file") || return 1
    dev=$(losetup --find --show "$@" "$file") || return 1
    # Record immediately, before any destructive operation.
    printf '%s %s\n' "$dev" "$expected" > "$record" || return 1
    [[ "$dev" =~ ^/dev/loop[0-9]+$ ]] || return 1
    identity=$(loop_identity "$dev") || return 1
    [[ "$identity" == "$expected" ]] || return 1
    printf '%s\n' "$dev"
}

install_bin() {
    local root=$1 src=$2 dst=$3 deps libs lib
    mkdir -p "$root/${dst%/*}"
    cp -pL "$src" "$root/$dst"
    deps=$(ldd "$src")
    if grep -q 'not found' <<< "$deps"; then
        printf '%s\n' "$deps" >&2
        return 1
    fi
    libs=$(awk '$2=="=>" && $3 ~ /^\// {print $3}
                $1 ~ /^\// {print $1}' <<< "$deps")
    while IFS= read -r lib; do
        [[ -n "$lib" ]] || continue
        [[ -f "$lib" ]]
        mkdir -p "$root${lib%/*}"
        if [[ ! -f "$root$lib" ]]; then cp -pL "$lib" "$root$lib"; fi
    done <<< "$libs"
}

echo "===== J01-J03 Create private FAT and EXT4 ====="
# Outer file was created by the host driver in a private tmpfs directory.
outer=$(bind_owned "$fat" "$evidence/outer.loop")
outer_id=$(loop_identity "$outer")
echo "OUTER=$outer ID=$outer_id"
mount -t vfat "$outer" "$boot"
dd if=/dev/zero of="$boot/overlay.img" bs=1M count=16 status=none
inner=$(bind_owned "$boot/overlay.img" "$evidence/inner.loop")
inner_id=$(loop_identity "$inner")
[[ "$inner" != "$outer" ]]
echo "INNER=$inner ID=$inner_id"
# Recheck exact backing identity before formatting.
[[ "$(loop_identity "$inner")" == "$inner_id" ]]
mkfs.ext4 -F -m 0 -E nodiscard "$inner"
mount -t ext4 -o rw,noatime "$inner" "$data"
mkdir "$data/upper" "$data/work"

echo "===== J01-J03 SquashFS RO Loop and OverlayFS simulated root ====="
lower_src="$scratch/lower-src"
mkdir -p "$lower_src"/{run/initramfs,bin,etc}
for cmd in sh pivot_root cat; do
    install_bin "$lower_src" "$(command -v "$cmd")" "bin/$cmd"
done
# No live script: the static resident program runs from retained RAM.

# Real SquashFS file on the same FAT as overlay.img; no implicit loop.
mksquashfs "$lower_src" "$boot/lower.squashfs" \
    -noappend -all-root -processors 2 -comp gzip
rom_hash=$(sha256sum "$boot/lower.squashfs")
rom_hash=${rom_hash%% *}
echo "SQUASHFS_ONLINE_SHA256=$rom_hash"
stat -c 'SQUASHFS_SIZE_BYTES=%s' "$boot/lower.squashfs"
sync -f "$boot"
rm -r -- "$lower_src"

rom=$(bind_owned "$boot/lower.squashfs" "$evidence/rom.loop" --read-only)
rom_id=$(loop_identity "$rom")
[[ "$rom" != "$inner" && "$rom" != "$outer" ]]
[[ "$(cat "/sys/class/block/${rom##*/}/ro")" == 1 ]]
[[ "$(cat "/sys/class/block/${inner##*/}/ro")" == 0 ]]
echo "ROM=$rom ID=$rom_id"
echo "ROM_LOOP_READONLY=YES"
echo "INNER_LOOP_READWRITE=YES"
mount -t squashfs -o ro "$rom" "$lower"
findmnt -M "$lower"
echo "SQUASHFS_MOUNTED=YES"
mount -t overlay \
    -o "lowerdir=$lower,upperdir=$data/upper,workdir=$data/work" \
    overlay "$merged"
# Keep marker bytes identical to A for a controlled comparison.
printf 'L07.05-F05.03.07-A persistence marker\n' > "$merged/marker"
hash=$(sha256sum "$merged/marker")
hash=${hash%% *}
echo "ONLINE_SHA256=$hash"
cmp "$merged/marker" "$data/upper/marker"
sync -f "$merged"
sync -f "$data"
sync -f "$boot"

echo "===== J01-J03 Original RAM management root ====="
for cmd in sh pivot_root mount umount cat readlink awk sleep losetup sync \
           sha256sum e2fsck debugfs stat; do
    install_bin "$ram" "$(command -v "$cmd")" "bin/$cmd"
done
cp "$recipe" "$ram/return.sh"
cp "$binary" "$ram/bin/resident-joint"
ln -s /proc/self/mounts "$ram/etc/mtab"
mknod "$ram/dev/null" c 1 3
for dev in "$outer" "$inner" "$rom"; do
    major=$(stat -c %t "$dev")
    minor=$(stat -c %T "$dev")
    mknod "$ram/dev/${dev##*/}" b "$((16#$major))" "$((16#$minor))"
done
mount -t proc proc "$ram/proc"
mount -t sysfs sysfs "$ram/sys"
# Keep the original RAM filesystem identity, not merely a new tmpfs.
ram_id=$(awk -v p="$ram" '$5==p {print $1}' /proc/self/mountinfo)
merged_id=$(awk -v p="$merged" '$5==p {print $1}' /proc/self/mountinfo)
[[ -n "$ram_id" && -n "$merged_id" && "$ram_id" != "$merged_id" ]]
export RAM_ID="$ram_id" MERGED_ID="$merged_id"
export HASH="$hash" INNER="$inner" OUTER="$outer" ROM="$rom"
export INNER_ID="$inner_id" OUTER_ID="$outer_id" ROM_ID="$rom_id" ROM_HASH="$rom_hash"
# Record mount IDs and parentage before the forward pivot.
cat "$ram/proc/self/mountinfo"
exec chroot "$ram" /bin/sh -ec '
    cd /
    /bin/pivot_root /sysroot /sysroot/run/initramfs
    cd /
    exec /run/initramfs/bin/resident-joint
'

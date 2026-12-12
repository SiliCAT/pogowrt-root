#!/bin/sh
# Runs only after the launcher creates a private mount namespace.
# Never run a native shutdown command; all executed aliases must be inert probes.
set -u
export LC_ALL=C
echo W02_ENTRY_INVENTORY
for n in reboot halt poweroff; do
    p=$(command -v "$n") || continue
    ls -l "$p"; readlink -f "$p"
    stat -L -c '%d:%i %n' "$p" /bin/busybox
done
echo W02_ENTRY_NATIVE_IDENTITY_BEFORE
stat -L -c '%d:%i %n' /sbin/procd /sbin/init /sbin/mount_root /bin/busybox
echo W02_ENTRY_NAMESPACE
readlink /proc/self/ns/mnt
readlink /proc/1/ns/mnt
d=$(mktemp -d /tmp/w02-entry.XXXXXX) || exit 2
# Scratch symlink bind: demonstrate target-following without touching real BusyBox.
mkdir "$d/scratch"
printf 'original\n' > "$d/scratch/target"
printf 'replacement\n' > "$d/scratch/source"
ln -s target "$d/scratch/alias"
rc=0
mount -o bind "$d/scratch/source" "$d/scratch/alias" || rc=$?
echo "W02_SYMLINK_BIND_RC=$rc"
cat "$d/scratch/target" "$d/scratch/alias"
if [ "$rc" = 0 ]; then
    umount "$d/scratch/target"
fi
echo W02_ENTRY_OVERLAY_CANDIDATE
for n in reboot halt poweroff; do
    p=$(command -v "$n") || exit 3
    if [ "$p" != "/sbin/$n" ]; then
        echo "W02_SHADOW_UNAVAILABLE path=$p"
        exit 0
    fi
done
mkdir "$d/upper" "$d/work"
# An inert script, deliberately not the actual ExitRD requester.
printf '#!/bin/sh\nprintf "W02_INERT_ALIAS %%s\\n" "$0"\n' > "$d/stub"
chmod 0755 "$d/stub"
for n in reboot halt poweroff; do cp "$d/stub" "$d/upper/$n"; done
rc=0
mount -t overlay overlay -o "lowerdir=/sbin,upperdir=$d/upper,workdir=$d/work" /sbin || rc=$?
echo "W02_SBIN_SHADOW_RC=$rc"
if [ "$rc" = 0 ]; then
    echo W02_ENTRY_NATIVE_IDENTITY_SHADOWED
    stat -L -c '%d:%i %n' /sbin/procd /sbin/init /sbin/mount_root /bin/busybox
    grep ' /sbin ' /proc/self/mountinfo
    for n in reboot halt poweroff; do
        if [ ! -L "/sbin/$n" ] && cmp -s "$d/stub" "/sbin/$n"; then
            "/sbin/$n"
        else
            echo "W02_ALIAS_NOT_EXECUTED identity=$n"
        fi
    done
    rc=0; umount /sbin || rc=$?
    echo "W02_SBIN_SHADOW_UMOUNT_RC=$rc"
fi
echo W02_ENTRY_NATIVE_IDENTITY_AFTER
stat -L -c '%d:%i %n' /sbin/procd /sbin/init /sbin/mount_root /bin/busybox
# All scratch files reside in live /tmp tmpfs. Namespace exit releases any remaining mounts.
echo W02_ENTRY_PROBE_END

# W02.06: mount before any child ELF binds. Upper/work remain in management RAM.
stage=w02-entry
entry_inventory() (
    cd "$1"
    for item in ./* ./.[!.]* ./..?*; do
        [ -e "$item" ] || [ -L "$item" ] || continue
        "$bb" stat -c 'W02_TREE %a %u %g %F %n' "$item"
        if [ -L "$item" ]; then
            printf 'W02_LINK %s %s\n' "$item" "$("$bb" readlink "$item")"
        elif [ -f "$item" ]; then
            "$bb" sha256sum "$item"
        elif [ -d "$item" ]; then
            echo "W02_DIRECTORY $item"
            "$bb" find "$item" -print
        fi
    done
)
echo W02_R2_ENTRY_TREE_BEFORE
entry_inventory /sysroot/sbin
# Admit the exact frozen aliases, never follow the link as a bind target.
for action in reboot halt poweroff; do
    [ -L "/sysroot/sbin/$action" ]
    [ "$("$bb" readlink "/sysroot/sbin/$action")" = ../bin/busybox ]
    [ ! -e "/storage/upper/p1-root/upper/sbin/$action" ]
    [ ! -L "/storage/upper/p1-root/upper/sbin/$action" ]
done
"$bb" mkdir /exitrd/entry-upper /exitrd/entry-work
for action in reboot halt poweroff; do
    {
        printf '#!/bin/sh\n'
        printf 'echo W02_R2_ENTRY_ROUTE action=%s\n' "$action"
        printf 'exec /.exitrd/exitrd/support/exitrd %s "$@"\n' "$action"
    } > "/exitrd/entry-upper/$action"
    "$bb" chmod 0755 "/exitrd/entry-upper/$action"
done
"$bb" mount -t overlay -o ro,lowerdir=/sysroot/sbin,upperdir=/exitrd/entry-upper,workdir=/exitrd/entry-work overlay /sysroot/sbin
entryid=$(mount_id /sysroot/sbin)
entrymm=$(mount_mm /sysroot/sbin)
mount_state /sysroot/sbin "$entryid" "$entrymm" overlay ro
printf '%s %s\n' "$entryid" "$entrymm" > /exitrd/entry.state
echo "W02_R2_ENTRY_MOUNT id=$entryid mm=$entrymm"
echo W02_R2_ENTRY_TREE_SHADOW
entry_inventory /sysroot/sbin

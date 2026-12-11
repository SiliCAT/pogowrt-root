#!/bin/sh
# Simulated running system, shell in actual OverlayFS.
set -eu
export PATH=/bin LC_ALL=C
[ "$$" -eq 1 ]
[ "$(cat /marker)" = 'L07.05-F05.03.07-A persistence marker' ]
[ -r /run/initramfs/proc/self/mountinfo ]
echo "===== P06.04 Forward pivot and live root ====="
cat /run/initramfs/proc/self/mountinfo
# Read mountinfo with shell builtins; no need to load a tool from the retained RAM.
seen_ram=0 seen_root=0
while read -r id parent dev r path rest; do
    if [ "$id" = "$RAM_ID" ] && [ "$path" = /run/initramfs ]; then seen_ram=1; fi
    if [ "$id" = "$MERGED_ID" ] && [ "$path" = / ]; then seen_root=1; fi
done < /run/initramfs/proc/self/mountinfo
[ "$seen_ram" = 1 ]
[ "$seen_root" = 1 ]
echo FORWARD_PIVOT=YES
echo ORIGINAL_RAM_RETAINED=YES
printf 'P06 live write after forward pivot\n' > /p06-live-marker
[ "$(cat /p06-live-marker)" = 'P06 live write after forward pivot' ]
echo LIVE_ROOT_WRITABLE=YES
# pivot_root tool from live lower; original RAM has /sysroot as empty put_old.
/bin/pivot_root /run/initramfs /run/initramfs/sysroot
cd /
exec /bin/sh /return.sh

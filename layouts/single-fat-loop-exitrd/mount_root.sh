#!/bin/sh
# Initial lifecycle adapter; native flash discovery not needed.
set -u
case "$#" in 0|1|2) ;; *) exit 2;; esac
case "${1-start}" in
    start) [ -z "${2-}" ] || exit 2 ;;
    done) [ "$#" -eq 1 ] || exit 2 ;;
    stop) [ "$#" -eq 1 ] || exit 2; exec /rom/sbin/mount_root "$@" ;;
    *) exit 2 ;;
esac
IFS=' ' read -r bi bm ri rm ui um li lm < /.exitrd/exitrd/storage.state || exit 1
for n in loop0 loop1; do
    case "$n" in
        loop0) expected=/.exitrd/storage/boot/openwrt/pogowrt.squashfs; ro=1; mm=$rm ;;
        loop1) expected=/.exitrd/storage/boot/openwrt/overlay.img; ro=0; mm=$um ;;
    esac
    IFS= read -r actual < "/sys/class/block/$n/loop/backing_file" || exit 1
    IFS= read -r actualro < "/sys/class/block/$n/ro" || exit 1
    IFS= read -r actualmm < "/sys/class/block/$n/dev" || exit 1
    printf 'EXITRD_MOUNT_ROOT_LOOP %s backing=%s ro=%s mm=%s\n' "$n" "$actual" "$actualro" "$actualmm"
    [ "$actual" = "$expected" ] && [ "$actualro" = "$ro" ] && [ "$actualmm" = "$mm" ] || exit 1
done
awk -v bi="$bi" -v bm="$bm" -v ri="$ri" -v rm="$rm" -v ui="$ui" -v um="$um" -v li="$li" -v lm="$lm" '
    function matchmount(id,mm,fs,mode) {return $1==id&&$3==mm&&$4=="/"&&$(i+1)==fs&&$6~("^"mode"(,|$)")&&$(i+3)~("^"mode"(,|$)")}
    {for(i=7;i<=NF;i++)if($i=="-")break
     if($5=="/"){l++;a=matchmount(li,lm,"overlay","rw")}
     if($5=="/.exitrd/storage/boot"){b++;c=matchmount(bi,bm,"vfat","rw")}
     if($5=="/rom"){r++;d=matchmount(ri,rm,"squashfs","ro")}
     if($5=="/overlay"){u++;e=matchmount(ui,um,"ext4","rw")}}
    END{exit !(l==1&&b==1&&r==1&&u==1&&a&&c&&d&&e)}
' /proc/self/mountinfo
rc=$?
echo "EXITRD_MOUNT_ROOT action=${1-start} rc=$rc"
exit "$rc"

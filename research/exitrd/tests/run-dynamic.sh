#!/usr/bin/env bash
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
[[ $(id -u) -eq 0 ]]
bin=$(realpath "$1"); plugin=$(realpath "$2"); out=$(realpath "$3")
here=$(cd "$(dirname "$0")" && pwd)
host_ns=$(readlink /proc/self/ns/mnt)
host_root=$(findmnt -n -M / -o SOURCE,FSTYPE)
failed=0
for mode in positive old-lib; do
    scratch=$(mktemp -d /dev/shm/exitrd-dynamic.XXXXXX)
    log="$out/dynamic-$mode.log"
    if timeout --kill-after=5s 60s unshare --mount --pid --fork --kill-child \
        --propagation private bash "$here/../experiments/setup-dynamic.sh" \
        "$scratch" "$bin" "$plugin" "$mode" "$host_ns" </dev/null >"$log" 2>&1; then rc=0; else rc=$?; fi
    cat "$log"
    echo "D_CASE=$mode RC=$rc"
    ok=1
    [[ "$rc" -eq 0 ]] || ok=0
    for marker in PID1_BEFORE=1 PID1_AFTER=1 WORKER_PIVOT_ROOT=YES \
        PID1_ROOT_CWD_UPDATED=YES PID1_RAM_EXE_SAME=YES OLDROOT_UNMOUNTED=YES \
        PID1_UNCHANGED=YES PID1_REEXECUTED=NO D_CASE_COMPLETE=YES \
        EXPLICIT_RAM_LOADER=YES NO_OLDROOT_FD=YES DSO_CALL_BEFORE=73 DSO_CALL_AFTER_PIVOT=73; do
        grep -Fxq "$marker" "$log" || ok=0
    done
    if [[ "$mode" == old-lib ]]; then
        grep -Fxq 'HELD_DSO_UMOUNT_RC=-1 ERRNO=16' "$log" || ok=0
        grep -Fxq OLDROOT_DSO_UNMAPPED=YES "$log" || ok=0
        grep -Fxq DSO_ORIGIN=OLDROOT "$log" || ok=0
    else
        grep -Fxq DSO_ORIGIN=RAM "$log" || ok=0
        grep -Fxq DSO_CALL_AFTER_UMOUNT=73 "$log" || ok=0
    fi
    if [[ "$ok" == 1 ]]; then
        echo "$mode CASE_RESULT=PASS"
        # Namespace gone; only the uniquely created scratch directory.
        rm -r -- "$scratch"
    else
        echo "$mode CASE_RESULT=FAIL scratch=$scratch"
        failed=$((failed+1))
    fi
done
[[ "$(readlink /proc/self/ns/mnt)" == "$host_ns" ]]
[[ "$(findmnt -n -M / -o SOURCE,FSTYPE)" == "$host_root" ]]
echo HOST_UNCHANGED=YES
[[ "$failed" == 0 ]]
echo '===== P03.06-D Completed ====='

#!/usr/bin/env bash
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
[[ $(id -u) -eq 0 ]]
bin=$(realpath "$1"); out=$(realpath "$2")
here=$(cd "$(dirname "$0")" && pwd)
host_ns=$(readlink /proc/self/ns/mnt)
host_root=$(findmnt -n -M / -o SOURCE,FSTYPE)
failed=0
for mode in positive old-fd; do
    scratch=$(mktemp -d /dev/shm/exitrd-p03.XXXXXX)
    log="$out/p03-$mode.log"
    if timeout --kill-after=5s 60s unshare --mount --pid --fork --kill-child \
        --propagation private bash "$here/../experiments/setup-p03.sh" \
        "$scratch" "$bin" "$mode" "$host_ns" </dev/null >"$log" 2>&1; then rc=0; else rc=$?; fi
    cat "$log"
    echo "P03_CASE=$mode RC=$rc"
    ok=1
    [[ "$rc" -eq 0 ]] || ok=0
    for marker in PID1_BEFORE=1 PID1_AFTER=1 WORKER_PIVOT_ROOT=YES \
        PID1_ROOT_CWD_UPDATED=YES PID1_RAM_EXE_SAME=YES OLDROOT_UNMOUNTED=YES \
        PID1_UNCHANGED=YES PID1_REEXECUTED=NO P03_CASE_COMPLETE=YES; do
        grep -Fxq "$marker" "$log" || ok=0
    done
    if [[ "$mode" == old-fd ]]; then
        grep -Fxq 'HELD_FD_UMOUNT_RC=-1 ERRNO=16' "$log" || ok=0
        grep -Fxq PID1_OLDROOT_FD_CLOSED=YES "$log" || ok=0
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
echo '===== P03.01-05 Completed ====='

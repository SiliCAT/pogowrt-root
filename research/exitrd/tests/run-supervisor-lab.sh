#!/usr/bin/env bash
# Explicit active research assertions, separate from build observations.
set -euo pipefail
export LC_ALL=C
bin=$(realpath -- "${1:?binary path required}")
out=${2:?output directory required}
[[ -x "$bin" ]]
mkdir -p "$out"
out=$(realpath -- "$out")
lab=$(mktemp -d "$out/cases.XXXXXX")
chmod 0755 "$lab"
echo "LAB=$lab"
host_ns=$(readlink /proc/self/ns/mnt)
host_root=$(findmnt -n -M / -o SOURCE,FSTYPE)
echo "HOST_MOUNT_NS=$host_ns"
echo "HOST_ROOT=$host_root"
priv=()
if [[ $(id -u) -ne 0 ]]; then priv=(sudo -n); fi
failed=0

run_case() {
    local name=$1 mode=$2 action=$3 expected_rc=$4 expected_action=$5
    local rc actual_ns item errors=0
    local log="$lab/$name.log" mock="$lab/$name.watchdog"
    echo "===== $name ====="
    if timeout --kill-after=3s 20s "${priv[@]}" unshare \
        --mount --pid --fork --kill-child --propagation private \
        "$bin" launch "$mock" "$mode" "$action" >"$log" 2>&1; then
        rc=0
    else
        rc=$?
    fi
    cat "$log"
    printf 'SUPERVISOR_RC=%s EXPECTED_RC=%s\n' "$rc" "$expected_rc"
    if [[ "$rc" != "$expected_rc" ]]; then
        echo "ASSERTION_FAILED=supervisor exit status"
        errors=$((errors+1))
    fi
    actual_ns=$(sed -n 's/^LAB_MOUNT_NS=//p' "$log")
    if [[ -z "$actual_ns" || "$actual_ns" == "$host_ns" ]]; then
        echo "ASSERTION_FAILED=mount namespace isolation"
        errors=$((errors+1))
    fi
    local -a expected=(
        'LAUNCHER_PID=1' 'SUPERVISOR_PID=1'
        'FD3_HANDOFF=YES' 'FD4_CLOEXEC=YES' 'FD5_EXPLICIT_CLOSE=YES'
        'WDTFD_INHERITED=YES' 'MOCK_WATCHDOG_REGULAR_FILE=YES'
        'FD4_CLOSED_AFTER_EXEC=YES' 'FD5_CLOSED_AFTER_EXEC=YES'
        'SIGCHLD_IGNORE_INHERITED=YES' 'SIGCHLD_RESTORED=YES'
        'WORKER_WDTFD_CLOSED=YES' 'WORKER_REAPED=YES'
        "REQUESTED_ACTION=$action" "SUPERVISOR_ACTION=$action"
        "MOCK_FINAL_ACTION=$expected_action"
    )
    case "$mode" in
        success) expected+=('WORKER_EXIT_RC=0' 'RESULT=SUCCESS');;
        error) expected+=('WORKER_EXIT_RC=7' 'RESULT=WORKER_FAILED');;
        timeout) expected+=('WORKER_BLOCKED=YES' 'WORKER_TIMEOUT=YES' 'WORKER_SIGNAL=9' 'RESULT=TIMEOUT');;
        signal) expected+=('WORKER_SIGNAL=9' 'RESULT=WORKER_FAILED');;
    esac
    for item in "${expected[@]}"; do
        if ! grep -Fxq -- "$item" "$log"; then
            printf 'ASSERTION_FAILED=missing %s\n' "$item"
            errors=$((errors+1))
        fi
    done
    if [[ "$mode" != timeout ]] && grep -Fxq 'WORKER_TIMEOUT=YES' "$log"; then
        echo "ASSERTION_FAILED=unexpected timeout"
        errors=$((errors+1))
    fi
    echo "--- Mock Watchdog Timeline ---"
    if [[ -r "$mock" ]]; then
        cat "$mock"
        if ! awk '
            !/^[0-9]+$/ { bad=1 }
            NR>1 && ($1-prev<1000 || $1-prev>2000) { bad=1 }
            { prev=$1 }
            END { exit !(NR>=3 && !bad) }
        ' "$mock"; then
            echo "ASSERTION_FAILED=mock timeline"
            errors=$((errors+1))
        fi
        if ! grep -Fxq "WDT_PING_COUNT=$(wc -l < "$mock" | tr -d '[:space:]')" "$log"; then
            echo "ASSERTION_FAILED=mock count mismatch"
            errors=$((errors+1))
        fi
    else
        echo "ASSERTION_FAILED=mock timeline unavailable"
        errors=$((errors+1))
    fi
    if [[ "$errors" -eq 0 ]]; then
        echo "$name CASE_RESULT=PASS"
    else
        echo "$name CASE_RESULT=FAIL errors=$errors"
        failed=$((failed+1))
    fi
}
run_case S01 success reboot   0 reboot
run_case S02 success halt     0 halt
run_case S03 success poweroff 0 poweroff
run_case S04 error   poweroff 20 NONE
run_case S05 timeout halt     21 NONE
run_case S06 signal  reboot   20 NONE

echo "===== Host Verification ====="
if [[ "$(readlink /proc/self/ns/mnt)" == "$host_ns" &&
      "$(findmnt -n -M / -o SOURCE,FSTYPE)" == "$host_root" ]]; then
    echo "HOST_UNCHANGED=YES"
else
    echo "HOST_UNCHANGED=NO"
    failed=$((failed+1))
fi
echo "FAILED_CASES_OR_HOST_CHECK=$failed"
echo "Retained evidence: $lab"
if [[ "$failed" -ne 0 ]]; then exit 1; fi
echo "===== F05.03.01-06 Completed ====="

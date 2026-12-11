#!/bin/sh
# Runs from procd respawnlate only after the sysinit runqueue completes.
set -eu
export PATH=/bin:/sbin:/usr/bin:/usr/sbin LC_ALL=C
exec >/dev/console 2>&1
trap 'echo N_AUDIT_FAILED=YES; kill -TERM 1; while :; do sleep 1; done' EXIT
mode=$(cat /lab/mode)
[ -f /tmp/lab-sysinit ]
echo "N_RUNNING_CASE=$mode"
echo '===== system / service ubus ====='
ubus -t 5 list
ubus -t 5 call system info
ubus -t 5 call service list '{"name":"ubus"}'
echo '===== Start controlled managed service ====='
ubus -t 5 call service set '{"name":"labprobe","instances":{"main":{"command":["/bin/busybox","sleep","60"]}}}'
i=0
pid=
while [ "$i" -lt 15 ]; do
    ubus -t 5 call service list '{"name":"labprobe"}' > /tmp/lab-service.json
    cat /tmp/lab-service.json
    running=$(jsonfilter -i /tmp/lab-service.json -e '@.labprobe.instances.main.running')
    if [ "$running" = true ]; then
        pid=$(jsonfilter -i /tmp/lab-service.json -e '@.labprobe.instances.main.pid')
        [ -n "$pid" ] && break
    fi
    sleep 1
    i=$((i+1))
done
case "$pid" in ''|*[!0-9]*) exit 1;; esac
[ "$pid" -gt 1 ]
awk '$1=="PPid:" && $2==1 {ok=1} END{exit !ok}' "/proc/$pid/status"
echo N_SERVICE_STARTED=YES
# The managed service is running; write through the live merged root.
printf 'N08 persistent ARMv5 marker\n' > /n08-marker
cmp /n08-marker /.lab-runtime/storage/upper/upper/n08-marker
sha256sum /n08-marker /.lab-runtime/storage/upper/upper/n08-marker
echo N08_PERSISTENT_WRITE=YES
echo '===== PID1 reference observation ====='
for f in exe root cwd; do
    printf '%s -> ' "$f"; readlink "/proc/1/$f"
    /.lab-runtime/bin/audit-maps stat "/proc/1/$f"
done
tr '\000' ' ' < /proc/1/cmdline; echo
cat /proc/1/status
cat /proc/1/maps
cat /proc/1/mountinfo
echo '===== PID1 file descriptors ====='
for f in /proc/1/fd/*; do
    n=${f##*/}
    printf 'FD %s -> ' "$n"
    readlink "$f" || echo 'unavailable (raced)'
    cat "/proc/1/fdinfo/$n" || echo 'fdinfo unavailable (raced)'
    /.lab-runtime/bin/audit-maps stat "$f"
done
for f in /proc/1/smaps_rollup /proc/meminfo /proc/net/unix /proc/net/netlink; do
    echo "===== $f ====="
    cat "$f" || echo 'unavailable'
done
echo '===== RAM file occupancy ====='
du -sk /.lab-runtime/bin /.lab-runtime/sbin /.lab-runtime/lib
echo '===== PID1 mapped ELF identities ====='
/.lab-runtime/bin/audit-maps "$mode"
echo '===== Stop controlled managed service ====='
ubus -t 5 call service delete '{"name":"labprobe"}'
i=0
while kill -0 "$pid" 2>/dev/null && [ "$i" -lt 15 ]; do sleep 1; i=$((i+1)); done
if kill -0 "$pid" 2>/dev/null; then exit 1; fi
echo N_SERVICE_STOPPED=YES
ubus -t 5 call service list '{"name":"labprobe"}'
echo N_AUDIT_COMPLETE=YES
/.lab-runtime/bin/n07-helper watch-targets
trap - EXIT
exec /.lab-runtime/bin/n07-helper idle

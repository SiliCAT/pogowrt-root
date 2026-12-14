#!/bin/sh
set -eu
export PATH=/bin:/sbin:/usr/bin:/usr/sbin LC_ALL=C
exec >/dev/console 2>&1
trap 'echo PHR_AUDIT_ERROR; while :; do sleep 5; done' EXIT
[ -f /tmp/phr-sysinit ]
echo PHR_RUNNING
cat /proc/1/stat
readlink /proc/1/exe
readlink /proc/1/ns/pid
cat /proc/sys/kernel/random/boot_id
ubus -t 5 call system info
ubus -t 5 call service set '{"name":"phrprobe","instances":{"main":{"command":["/bin/busybox","sleep","180"]}}}'
i=0
pid=
while [ "$i" -lt 15 ]; do
    ubus -t 5 call service list '{"name":"phrprobe"}' > /tmp/phr-service.json
    cat /tmp/phr-service.json
    if [ "$(jsonfilter -i /tmp/phr-service.json -e '@.phrprobe.instances.main.running')" = true ]; then
        pid=$(jsonfilter -i /tmp/phr-service.json -e '@.phrprobe.instances.main.pid')
        [ -n "$pid" ] && break
    fi
    sleep 1
    i=$((i+1))
done
case "$pid" in ''|*[!0-9]*) exit 1;; esac
[ "$pid" -gt 1 ]
printf '%s\n' "$pid" > /tmp/phr-service.pid
echo "PHR_SERVICE_STARTED pid=$pid"
echo PHR_REQUEST_REBOOT
trap - EXIT
kill -TERM 1
while :; do sleep 5; done

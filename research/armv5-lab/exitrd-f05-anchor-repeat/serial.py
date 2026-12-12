#!/usr/bin/env python3
"""Native serial admin session; exact F05 delivery; no guest-side hooks."""
import os, re, selectors, subprocess, sys, time
from pathlib import Path
out=Path(sys.argv[1])
p=subprocess.Popen(sys.argv[2:],stdin=subprocess.PIPE,stdout=subprocess.PIPE,
                   stderr=subprocess.STDOUT,bufsize=0)
sel=selectors.DefaultSelector()
sel.register(p.stdout,selectors.EVENT_READ)
deadline=time.monotonic()+480
data=bytearray()
state=0
timed_out=False
cycle=os.environ["CYCLE"]
if cycle=="1":
    marker_cmd=(
        "[ ! -e /exitrd-native-marker ] && [ ! -L /exitrd-native-marker ] && "
        "printf '%s\\n' 'ExitRD F05.06 native marker' > /exitrd-native-marker && "
        "printf '%s%s\\n' F05_ FIRST_MARKER_WRITTEN && "
    )
elif cycle=="2":
    marker_cmd=(
        "[ \"$(cat /exitrd-native-marker)\" = 'ExitRD F05.06 native marker' ] && "
        "cmp /exitrd-native-marker /overlay/p1-root/upper/exitrd-native-marker && "
        "printf '%s%s\\n' F05_ PRIOR_MARKER_READ && "
        "[ ! -e /exitrd-repeat-marker ] && [ ! -L /exitrd-repeat-marker ] && "
        "printf '%s\\n' 'ExitRD F05.08 second cycle' > /exitrd-repeat-marker && "
        "cmp /exitrd-repeat-marker /overlay/p1-root/upper/exitrd-repeat-marker && "
        "printf '%s%s\\n' F05_ SECOND_MARKER_WRITTEN && "
    )
else:
    raise SystemExit("invalid cycle")
# Split marker literals so a terminal echo cannot satisfy the marker gate.
cmd=(
    "i=0; while ! logread | grep -q 'procd: - init complete -'; do "
    "i=$((i+1)); [ \"$i\" -lt 120 ] || break; sleep 1; done; "
    "if logread | grep -q 'procd: - init complete -' && "
    + marker_cmd +
    "cmp /exitrd-native-marker /overlay/p1-root/upper/exitrd-native-marker && [ ! -e /sbin/exitrd ] && [ ! -L /sbin/exitrd ]; then "
    "printf '%s%s\\n' F05_ ADMIN_READY; "
    "if /.exitrd/exitrd/support/exitrd reboot; then printf '%s%s\\n' F05_ ADMIN_EXIT; exit; fi; fi; "
    "printf '%s%s\\n' F05_ ADMIN_FAILED; exit"
)
def consume(chunk):
    data.extend(chunk)
    sys.stdout.buffer.write(chunk)
    sys.stdout.buffer.flush()
def send(label,command):
    print("HOST_F05_SEND "+label,flush=True)
    p.stdin.write(command)
    p.stdin.flush()
try:
    while time.monotonic()<deadline:
        for key,_ in sel.select(0.5):
            chunk=os.read(key.fd,65536)
            if chunk: consume(chunk)
            else: sel.unregister(key.fileobj)
        if p.poll() is not None: break
        if state==0 and b"Please press Enter to activate this console." in data:
            send("activate",b"\n")
            state=1
        if state==1 and re.search(rb"root@[^\r\n#]+# *",data):
            send("administrator",cmd.encode()+b"\n")
            state=2
    else:
        timed_out=True
finally:
    if p.poll() is None:
        timed_out=True
        p.terminate()
        try: p.wait(timeout=10)
        except subprocess.TimeoutExpired: p.kill();p.wait()
    consume(p.stdout.read())
    sel.close()
print(f"HOST_F05_RESULT state={state} timeout={int(timed_out)} qemu_rc={p.returncode}",flush=True)
markers=[
    b"EXITRD_STAGE2_CRC32C_READY",b"EXITRD_T02_FORWARD_PIVOT",
    b"EXITRD_NATIVE_INIT_EXEC",b"procd: - init -",b"F05_ADMIN_READY",
    b"EXITRD_REQUEST_HANDOFF pid=",b"EXITRD_REVERSE_PIVOT",
    b"EXITRD_MAPS_AND_CONSOLE_CONTINUOUS",b"EXITRD_OLDROOT_RELEASED",
    b"EXITRD_LOOP_DETACHED dev=/dev/loop0",b"EXITRD_LOOP_DETACHED dev=/dev/loop1",
    b"EXITRD_LOOP_STATUS dev=/dev/loop0 rc=-1 errno=6",
    b"EXITRD_LOOP_STATUS dev=/dev/loop1 rc=-1 errno=6",
    b"EXITRD_STORAGE_RELEASED",b"EXITRD_PHASE=NATIVE_REQUESTED",
    b"reboot: Restarting system"]
variant=os.environ["VARIANT"]
if variant=="B":
    markers.insert(markers.index(b"EXITRD_T02_FORWARD_PIVOT"),b"EXITRD_WRAPPER_BIND_READY")
    markers.insert(markers.index(b"EXITRD_REVERSE_PIVOT"),b"EXITRD_WRAPPER_MOVED")
markers.insert(markers.index(b"EXITRD_WRAPPER_BIND_READY"),b"EXITRD_STATIC_ANCHORS_READY")
idx=markers.index(b"F05_ADMIN_READY")
markers[idx:idx]=([b"F05_FIRST_MARKER_WRITTEN"] if cycle=="1" else
                 [b"F05_PRIOR_MARKER_READ",b"F05_SECOND_MARKER_WRITTEN"])
pos=[data.find(x) for x in markers]
# Request handoff and lock acquisition may race; require both independently.
ok=(state==2 and not timed_out and p.returncode==0
    and all(i>=0 for i in pos) and all(a<b for a,b in zip(pos,pos[1:]))
    and b"F05_ADMIN_EXIT" in data and b"EXITRD_LOCK_ACQUIRED" in data
    and b"EXITRD_TASK_RESIDUAL=0" in data
    and not any(x in data for x in (b"F05_ADMIN_FAILED",b"EXITRD_NO_NATIVE_REQUEST",b"EXITRD_EXIT_BLOCKED",b"EXITRD_BOOTSTRAP_ERROR",b"EXITRD_STAGE2_ERROR",b"EXITRD_FAILED=")))
for marker,i in zip(markers,pos):
    print(f"F05_MARKER offset={i} {marker.decode()}",flush=True)
print("F05_SERIAL_GATE="+("PASS" if ok else "FAIL"),flush=True)
sys.exit(0 if ok else 1)

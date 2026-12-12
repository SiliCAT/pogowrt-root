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
# Each complete ash command must fit well below the observed truncation.
# Advance only on a real, standalone output marker, not terminal echo.
steps=[]
def checked(label, condition, suffix):
    command=(
        f"if {condition}; then printf '%s%s\\n' F05_ {suffix}; "
        "else printf '%s%s\\n' F05_ ADMIN_FAILED; fi"
    )
    steps.append((label,command,("F05_"+suffix).encode()))
checked("native-ready",
        "i=0; while ! logread | grep -q 'procd: - init complete -'; do "
        "i=$((i+1)); [ \"$i\" -lt 120 ] || break; sleep 1; done; "
        "logread | grep -q 'procd: - init complete -'",
        "NATIVE_INIT_READY")
if cycle=="1":
    checked("first-marker-write",
            "[ ! -e /exitrd-native-marker ] && [ ! -L /exitrd-native-marker ] && "
            "printf '%s\\n' 'ExitRD F05.06 native marker' > /exitrd-native-marker",
            "FIRST_MARKER_WRITTEN")
elif cycle=="2":
    checked("prior-marker-read",
            "[ \"$(cat /exitrd-native-marker)\" = 'ExitRD F05.06 native marker' ] && "
            "cmp /exitrd-native-marker /overlay/p1-root/upper/exitrd-native-marker",
            "PRIOR_MARKER_READ")
    checked("second-marker-write",
            "[ ! -e /exitrd-repeat-marker ] && [ ! -L /exitrd-repeat-marker ] && "
            "printf '%s\\n' 'ExitRD F05.08 second cycle' > /exitrd-repeat-marker",
            "SECOND_MARKER_WRITTEN")
    checked("second-marker-compare",
            "cmp /exitrd-repeat-marker /overlay/p1-root/upper/exitrd-repeat-marker",
            "SECOND_MARKER_VERIFIED")
else:
    raise SystemExit("invalid cycle")
checked("administrator-ready",
        "cmp /exitrd-native-marker /overlay/p1-root/upper/exitrd-native-marker && "
        "[ ! -e /sbin/exitrd ] && [ ! -L /sbin/exitrd ]",
        "ADMIN_READY")
steps.append(("reboot",
    "if /.exitrd/exitrd/support/exitrd reboot; then printf '%s%s\\n' F05_ ADMIN_EXIT; exit; fi; "
    "printf '%s%s\\n' F05_ ADMIN_FAILED; exit",b"F05_ADMIN_EXIT"))
for label,command,marker in steps:
    size=len(command.encode())
    if not 0<size<=320 or "\n" in command or marker.decode() in command:
        raise SystemExit(f"unsafe serial command {label}: {size} bytes")
    print(f"HOST_F05_COMMAND {label} bytes={size}",flush=True)
step=0
offset=0
def line_match(marker,start):
    return re.search(rb"(?:^|[\r\n])"+re.escape(marker)+rb"[\r\n]",data[start:])
def line_seen(marker,start):
    return line_match(marker,start) is not None
def acknowledged(marker,start,final):
    match=line_match(marker,start)
    if match is None:
        return False
    # Do not send the next command until ash has returned to its prompt.
    return final or re.search(rb"root@[^\r\n#]+# *",data[start+match.end():]) is not None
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
            label,command,_=steps[0]
            offset=len(data)
            send(label,command.encode()+b"\n")
            state=2
        if state==2:
            if line_seen(b"F05_ADMIN_FAILED",offset):
                print("HOST_F05_ADMIN_FAILED step="+steps[step][0],flush=True)
                break
            if acknowledged(steps[step][2],offset,step==len(steps)-1):
                print("HOST_F05_ACK "+steps[step][0],flush=True)
                step+=1
                if step==len(steps):
                    state=3
                else:
                    label,command,_=steps[step]
                    offset=len(data)
                    send(label,command.encode()+b"\n")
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
if state==2 and step==len(steps)-1 and line_seen(steps[step][2],offset):
    print("HOST_F05_ACK "+steps[step][0],flush=True)
    step+=1
    state=3
print(f"HOST_F05_RESULT state={state} steps={step}/{len(steps)} timeout={int(timed_out)} qemu_rc={p.returncode}",flush=True)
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
markers[idx:idx]=([b"F05_NATIVE_INIT_READY",b"F05_FIRST_MARKER_WRITTEN"] if cycle=="1" else
                 [b"F05_NATIVE_INIT_READY",b"F05_PRIOR_MARKER_READ",b"F05_SECOND_MARKER_WRITTEN",b"F05_SECOND_MARKER_VERIFIED"])
pos=[data.find(x) for x in markers]
# Request handoff and lock acquisition may race; require both independently.
ok=(state==3 and step==len(steps) and not timed_out and p.returncode==0
    and all(i>=0 for i in pos) and all(a<b for a,b in zip(pos,pos[1:]))
    and b"F05_ADMIN_EXIT" in data and b"EXITRD_LOCK_ACQUIRED" in data
    and b"EXITRD_TASK_RESIDUAL=0" in data
    and not any(x in data for x in (b"F05_ADMIN_FAILED",b"EXITRD_NO_NATIVE_REQUEST",b"EXITRD_EXIT_BLOCKED",b"EXITRD_BOOTSTRAP_ERROR",b"EXITRD_STAGE2_ERROR",b"EXITRD_FAILED=")))
for marker,i in zip(markers,pos):
    print(f"F05_MARKER offset={i} {marker.decode()}",flush=True)
print("F05_SERIAL_GATE="+("PASS" if ok else "FAIL"),flush=True)
sys.exit(0 if ok else 1)

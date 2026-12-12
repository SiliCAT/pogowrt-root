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
fault=os.environ["FAULT"]
if cycle!="1" or fault!="after-wrapper": raise SystemExit("invalid rollback control")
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
checked("inject-proc-target",
        "[ ! -e /.exitrd/live-proc ] && [ ! -L /.exitrd/live-proc ] && : > /.exitrd/live-proc",
        "FAULT_READY")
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
maintenance_query_sent=False
observed=False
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
        if state==3 and not maintenance_query_sent and line_seen(b"EXITRD_MAINT_READY",offset):
            send("maintenance-status",b"status\n")
            maintenance_query_sent=True
        if maintenance_query_sent and line_seen(b"EXITRD_MAINT_QUERY_END status",offset) and len(re.findall(rb"EXITRD_MAINTENANCE_ALIVE n=\d+",data))>=2:
            observed=True
            break
    else:
        timed_out=True
finally:
    host_stop=p.poll() is None
    if host_stop:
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
# F05.10: five ordinary moves, ten ELF moves, one wrapper before /proc.
# Verify rollback of every successful move, not merely the failure reason.
def snapshot_mounts(label):
    begin=data.find(("===== EXITRD "+label+" BEGIN").encode())
    end=data.find(("===== EXITRD "+label+" END").encode(),begin)
    if begin<0 or end<0: raise ValueError("missing snapshot "+label)
    part=bytes(data[begin:end])
    start=part.find(b"===== /proc/1/mountinfo =====")
    if start<0: raise ValueError("missing PID1 mountinfo "+label)
    lines=part[start:].splitlines()[1:]
    rows={}
    for line in lines:
        if line.startswith(b"====="): break
        fields=line.split()
        if len(fields)>6 and fields[0].isdigit() and fields[1].isdigit():
            rows.setdefault(fields[4],[]).append((fields[0],fields[1],fields[2],fields[3]))
    return rows
reason=b"proc move"
expected_count=16
rollback=re.findall(rb"EXITRD_OP rollback-MS_MOVE (\S+) rc=(-?\d+) errno=(\d+)",data)
moves=re.findall(rb"EXITRD_OP MS_MOVE (\S+) rc=0 errno=0",data)
identity_ok=False
fat_ok=False
try:
    pre=snapshot_mounts("T07_CONTROLLED_ENTRY")
    post=snapshot_mounts("BLOCKED_BEFORE_PIVOT")
    fat=b"/.exitrd/storage/boot"
    manager=b"/.exitrd"
    keys=set(moves)|{b"/sbin/mount_root",b"/proc",b"/",fat,manager}
    identity_ok=all(k in pre and k in post and pre[k]==post[k] for k in keys)
    source=re.findall(rb"EXITRD_BOOT_SOURCE dev=\S+ mm=(\d+:\d+) mount_id=(\d+)",data)
    fat_ok=(len(source)==1 and len(pre.get(fat,[]))==1
            and len(pre.get(manager,[]))==1
            and pre[fat][0][0]==source[0][1]
            and pre[fat][0][2]==source[0][0]
            and pre[fat][0][1]==pre[manager][0][0]
            and pre.get(fat)==post.get(fat)
            and pre.get(manager)==post.get(manager)
            and b"/boot" not in pre and b"/boot" not in post
            and b"/boot" not in moves and fat not in moves
            and not any(dst==fat for dst,_,_ in rollback))
    print(f"F05_10_RETAINED_FAT_ROLLBACK_IDENTITY={int(fat_ok)}",flush=True)
    for k in sorted(keys):
        print(f"F05_ROLLBACK_IDENTITY {k.decode()} before={pre.get(k)} after={post.get(k)}",flush=True)
except ValueError as exc:
    print("F05_ROLLBACK_OBSERVATION_ERROR "+str(exc),flush=True)
specific=(b"EXITRD_WRAPPER_MOVED" in data and b"EXITRD_OP MS_MOVE /proc rc=-1 " in data
          and len(rollback)>0 and rollback[0][0]==b"/.exitrd/kept-elf/mount-root-wrapper")
ok=(state==3 and step==len(steps) and not timed_out and observed and host_stop
    and specific and identity_ok and fat_ok and len(moves)==expected_count
    and len(rollback)==expected_count and all(rc==b"0" and e==b"0" for _,rc,e in rollback)
    and line_seen(b"EXITRD_EXIT_BLOCKED reason="+reason,0)
    and b"EXITRD_NO_NATIVE_REQUEST phase=COMMIT_PRE_PIVOT pivoted=0" in data
    and b"EXITRD_MAINTENANCE chroot_rc=0" in data
    and b"EXITRD_MAINT_STATUS phase=COMMIT_PRE_PIVOT pivoted=0" in data
    and b"native_request=not_sent" in data
    and not any(x in data for x in (b"EXITRD_REVERSE_PIVOT",b"EXITRD_STORAGE_RELEASED",
                                     b"EXITRD_PHASE=NATIVE_REQUESTED",b"reboot: Restarting system",
                                     b"EXITRD_BOOTSTRAP_ERROR",b"EXITRD_STAGE2_ERROR",
                                     b"F05_ADMIN_FAILED")))
print(f"F05_ROLLBACK_RESULT fault={fault} observed={int(observed)} host_stop={int(host_stop)} moves={len(moves)} rollback={len(rollback)} expected={expected_count} identity_ok={int(identity_ok)}",flush=True)
print("F05_10_ROLLBACK_GATE="+("EXPECTED_BLOCK" if ok else "FAIL"),flush=True)
sys.exit(0 if ok else 1)

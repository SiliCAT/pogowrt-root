#!/usr/bin/env python3
"""Independent serial/QMP observations; deliberately distinguish guest action and host teardown."""
import json, os, re, selectors, socket, subprocess, sys, time
from pathlib import Path

out = Path(sys.argv[1])
case = sys.argv[2]
action = {"A":"reboot","B":"halt","C":"poweroff","D":"poweroff","E":"reboot",
          "F":"reboot","G":"halt","H":"poweroff"}[case]
qmp_path = str(out / "qmp.sock")
p = subprocess.Popen(sys.argv[3:] + ["-qmp", "unix:"+qmp_path+",server=on,wait=off"],
                     stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, bufsize=0)
sel = selectors.DefaultSelector()
sel.register(p.stdout, selectors.EVENT_READ, "serial")
data = bytearray()
qbuf = bytearray()
qmp = None
qready = False
qevents = []
qmp_log = (out/"qmp.jsonl").open("w")
start = time.monotonic()
deadline = start + 480
teardown = "guest_exit"
state = 0
step = 0
offset = 0
terminal_at = None
terminal_kind = None
steps = []
def checked(label, command, suffix):
    steps.append((label, "if "+command+"; then printf '%s%s\\n' W02_ "+suffix+
                  "; else printf '%s%s\\n' W02_ ADMIN_FAILED; fi", ("W02_"+suffix).encode()))
def observed(label, command, suffix):
    steps.append((label, command+"; r=$?; echo W02_"+label+"_RC=$r; printf '%s%s\\n' W02_ "+suffix,
                  ("W02_"+suffix).encode()))
checked("native-ready","i=0; while ! logread | grep -q 'procd: - init complete -'; do i=$((i+1)); [ \"$i\" -lt 120 ] || break; sleep 1; done; logread | grep -q 'procd: - init complete -'","NATIVE_READY")
checked("marker","[ ! -e /exitrd-native-marker ] && printf '%s\\n' 'ExitRD F05.06 native marker' > /exitrd-native-marker && cmp /exitrd-native-marker /overlay/p1-root/upper/exitrd-native-marker","MARKER_READY")
observed("inventory","for n in reboot halt poweroff; do p=$(command -v \"$n\"); ls -l \"$p\"; readlink -f \"$p\"; done","INVENTORY_END")
if case=="D":
    for name in ("exitrd","exit-transaction"):
        for i,args in enumerate(("", "bad", "reboot extra", "REBOOT", "--force")):
            cmd="/.exitrd/exitrd/support/"+name+" "+args
            checked(name+"-invalid-"+str(i),cmd+"; r=$?; [ \"$r\" = 2 ] && [ ! -e /.exitrd/exitrd/transaction.lock ]",
                    name.replace("-","_").upper()+"_INVALID_"+str(i))
    checked("lock-refusal","mkdir /.exitrd/exitrd/transaction.lock && { /.exitrd/exitrd/support/exit-transaction poweroff; r=$?; rmdir /.exitrd/exitrd/transaction.lock; [ \"$r\" = 1 ]; }","LOCK_REFUSED")
    checked("bad-storage-state","cat /.exitrd/exitrd/storage.state; printf 'invalid\\n' > /.exitrd/exitrd/storage.state","BAD_STATE_READY")
if case=="E":
    observed("entry-probe","/.exitrd/storage/boot/w02-entry-launcher","ENTRY_PROBE_RETURNED")
if case in "FGH":
    command=action+"; printf '%s%s\\n' W02_ NATIVE_COMMAND_RETURNED; exit"
    final_marker=b"W02_NATIVE_COMMAND_RETURNED"
else:
    command="if /.exitrd/exitrd/support/exitrd "+action+"; then printf '%s%s\\n' W02_ ADMIN_EXIT; exit; fi; printf '%s%s\\n' W02_ ADMIN_FAILED; exit"
    final_marker=b"W02_ADMIN_EXIT"
steps.append(("request-"+action,command,final_marker))
for label,command,marker in steps:
    if len(command.encode())>320 or "\n" in command or marker.decode() in command:
        raise SystemExit("unsafe serial command: "+label)
def line_seen(marker,offset=0):
    return re.search(rb"(?:^|[\r\n])"+re.escape(marker)+rb"[\r\n]",data[offset:]) is not None
def send(label,command):
    print("W02_HOST_SEND "+label,flush=True)
    p.stdin.write(command)
    p.stdin.flush()
def consume(chunk):
    data.extend(chunk)
    sys.stdout.buffer.write(chunk)
    sys.stdout.buffer.flush()
def qlog(obj):
    qmp_log.write(json.dumps({"host_elapsed":round(time.monotonic()-start,3),"qmp":obj})+"\n")
    qmp_log.flush()
def qsend(obj):
    qlog({"host_send":obj})
    qmp.sendall((json.dumps(obj)+"\n").encode())
try:
    while time.monotonic()<deadline:
        if qmp is None and Path(qmp_path).exists():
            s=socket.socket(socket.AF_UNIX,socket.SOCK_STREAM)
            try:
                s.connect(qmp_path)
                qmp=s
                qmp.setblocking(False)
                sel.register(qmp,selectors.EVENT_READ,"qmp")
            except OSError:
                s.close()
        for key,_ in sel.select(0.25):
            if key.data=="serial":
                chunk=os.read(key.fd,65536)
                if chunk: consume(chunk)
                else: sel.unregister(key.fileobj)
            else:
                try: chunk=qmp.recv(65536)
                except BlockingIOError: continue
                if not chunk:
                    sel.unregister(qmp)
                    continue
                qbuf.extend(chunk)
                while b"\n" in qbuf:
                    line,_,rest=qbuf.partition(b"\n")
                    qbuf[:]=rest
                    if not line.strip(): continue
                    obj=json.loads(line)
                    qlog(obj)
                    if "QMP" in obj:
                        qsend({"execute":"qmp_capabilities","id":"cap"})
                    if obj.get("id")=="cap" and "return" in obj: qready=True
                    if "event" in obj: qevents.append(obj)
        if p.poll() is not None: break
        if state==0 and b"Please press Enter to activate this console." in data:
            send("activate",b"\n");state=1
        if state==1 and re.search(rb"root@[^\r\n#]+# *",data):
            label,command,_=steps[0];offset=len(data)
            send(label,command.encode()+b"\n");state=2
        if state==2:
            if line_seen(b"W02_ADMIN_FAILED",offset):
                teardown="admin_precondition_failed";break
            marker=steps[step][2]
            match=re.search(rb"(?:^|[\r\n])"+re.escape(marker)+rb"[\r\n]",data[offset:])
            if match and (step==len(steps)-1 or re.search(rb"root@[^\r\n#]+# *",data[offset+match.end():])):
                print("W02_HOST_ACK "+steps[step][0],flush=True)
                step+=1
                if step==len(steps): state=3
                else:
                    label,command,_=steps[step];offset=len(data)
                    send(label,command.encode()+b"\n")
        # These markers are emitted by the guest kernel/controller, never by sent commands.
        observed=None
        if b"Power off not available: System halted instead" in data: observed="poweroff_fallback_halt"
        elif b"reboot: System halted" in data: observed="kernel_halt"
        elif b"reboot: Power down" in data: observed="kernel_powerdown"
        elif case=="D" and b"EXITRD_MAINTENANCE_ALIVE" in data: observed="failure_maintenance"
        if observed and terminal_at is None:
            terminal_at=time.monotonic();terminal_kind=observed
        if terminal_at is not None and time.monotonic()-terminal_at>=8:
            teardown="host_after_"+terminal_kind
            break
    else:
        teardown="host_deadline"
finally:
    if p.poll() is None:
        if qready:
            try: qsend({"execute":"quit","id":"host-quit"})
            except OSError: p.terminate()
        else: p.terminate()
        try: p.wait(timeout=10)
        except subprocess.TimeoutExpired: p.kill();p.wait()
    consume(p.stdout.read())
    if qmp:
        qmp.settimeout(0.2)
        try:
            while True:
                chunk=qmp.recv(65536)
                if not chunk: break
                qbuf.extend(chunk)
        except OSError: pass
        for line in qbuf.splitlines():
            try:
                obj=json.loads(line);qlog(obj)
                if "event" in obj: qevents.append(obj)
            except ValueError: pass
        qmp.close()
    qmp_log.close()
    sel.close()
markers=[b"EXITRD_REQUEST_HANDOFF pid=",b"EXITRD_LOCK_ACQUIRED",b"EXITRD_ACTION=",
         b"EXITRD_TASK_RESIDUAL=0",b"EXITRD_REVERSE_PIVOT",b"EXITRD_MAPS_AND_CONSOLE_CONTINUOUS",
         b"EXITRD_OLDROOT_RELEASED",b"EXITRD_LOOP_DETACHED dev=/dev/loop0",
         b"EXITRD_LOOP_DETACHED dev=/dev/loop1",b"EXITRD_STORAGE_RELEASED",
         b"EXITRD_PHASE=NATIVE_REQUESTED",b"native-reboot-signal",b"native-halt-signal",
         b"native-poweroff-signal",b"EXITRD_NO_NATIVE_REQUEST",b"EXITRD_MAINTENANCE_ALIVE",
         b"reboot: Restarting system",b"reboot: System halted",b"reboot: Power down",
         b"Power off not available: System halted instead"]
result={"case":case,"action":action,"teardown":teardown,"terminal_kind":terminal_kind,
        "qemu_rc":p.returncode,"steps_ack":step,"steps_total":len(steps),"qmp_ready":qready,
        "qmp_events":qevents,"marker_offsets":{m.decode():data.find(m) for m in markers}}
(out/"serial-observations.json").write_text(json.dumps(result,indent=2)+"\n")
print("W02_SERIAL_OBSERVATIONS "+json.dumps(result),flush=True)

#!/usr/bin/env python3
"""Send only fixed observation queries upon actual guest prompt. Preserve QEMU RC."""
import os
import selectors
import subprocess
import sys
import time

limit=float(sys.argv[1])
case=sys.argv[2]
commands=[] if case=="M00" else [
    "help","status","mounts","loops","processes","pid1","memory",
    "request-reboot","status;help","x"*80,"status"
]
p=subprocess.Popen(sys.argv[3:],stdin=subprocess.PIPE,stdout=subprocess.PIPE,
                   stderr=subprocess.STDOUT,bufsize=0)
sel=selectors.DefaultSelector()
sel.register(p.stdout,selectors.EVENT_READ)
deadline=time.monotonic()+limit
pending=b""
sent=0
timed_out=False
def log(s):
    print(s,flush=True)
def consume(chunk):
    global pending,sent
    sys.stdout.buffer.write(chunk)
    sys.stdout.buffer.flush()
    pending+=chunk
    while b"\n" in pending:
        line,pending=pending.split(b"\n",1)
        if line.strip()==b"EXITRD_MAINT_PROMPT" and sent<len(commands):
            cmd=commands[sent]
            log("HOST_SERIAL_SEND index=%d command=%s"%(sent+1,cmd))
            try:
                p.stdin.write((cmd+"\n").encode())
                p.stdin.flush()
            except BrokenPipeError:
                log("HOST_SERIAL_INPUT_CLOSED")
                sent=len(commands)
                return
            sent+=1
    # bound partial-line memory even if guest emits no newline
    if len(pending)>65536:
        pending=pending[-65536:]
try:
    while True:
        if time.monotonic()>=deadline:
            log("HOST_SERIAL_TIMEOUT")
            timed_out=True
            p.terminate()
            break
        events=sel.select(min(0.5,max(0,deadline-time.monotonic())))
        if events:
            data=os.read(p.stdout.fileno(),65536)
            if not data:break
            consume(data)
    if timed_out:
        try:p.wait(timeout=10)
        except subprocess.TimeoutExpired:p.kill();p.wait()
    else:p.wait(timeout=10)
    # Drain final output without issuing more commands.
    data=p.stdout.read()
    if data:
        sys.stdout.buffer.write(data);sys.stdout.buffer.flush()
finally:
    if p.poll() is None:
        p.kill();p.wait()
    sel.close()
log("HOST_SERIAL_SENT=%d planned=%d qemu_return=%d"%(sent,len(commands),p.returncode))
sys.exit(124 if timed_out else (128-p.returncode if p.returncode<0 else p.returncode))

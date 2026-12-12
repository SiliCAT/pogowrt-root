#!/usr/bin/env python3
"""Characterize a second boot of the unchanged F05.06 artifact; no repair."""
import hashlib, os, selectors, subprocess, sys, time
from pathlib import Path
out=Path(sys.argv[1])
image=out/"lab-fat.img"
def sha(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f,"sha256").hexdigest()
before=(out/"second-fat-before.sha256").read_text().split()[0]
if sha(image)!=before:
    raise SystemExit("second boot input changed after first-cycle inspection")
p=subprocess.Popen(sys.argv[2:],stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,
                   stderr=subprocess.STDOUT,bufsize=0)
sel=selectors.DefaultSelector()
sel.register(p.stdout,selectors.EVENT_READ)
deadline=time.monotonic()+90
data=bytearray()
def consume(chunk):
    data.extend(chunk)
    sys.stdout.buffer.write(chunk)
    sys.stdout.buffer.flush()
try:
    while time.monotonic()<deadline:
        for key,_ in sel.select(0.5):
            chunk=os.read(key.fd,65536)
            if chunk: consume(chunk)
            else: sel.unregister(key.fileobj)
        if p.poll() is not None or b"EXITRD_STAGE2_ERROR" in data or b"EXITRD_BOOTSTRAP_ERROR" in data or b"EXITRD_NATIVE_INIT_EXEC" in data:
            break
finally:
    host_stop=p.poll() is None
    if host_stop:
        p.terminate()
        try: p.wait(timeout=10)
        except subprocess.TimeoutExpired: p.kill();p.wait()
    consume(p.stdout.read())
    sel.close()
after=sha(image)
print(f"F05_REPEAT_HOST_STOP={int(host_stop)} qemu_rc={p.returncode}",flush=True)
print(f"F05_REPEAT_FAT_BEFORE={before} AFTER={after}",flush=True)
# This is a negative characterization, not repeat-boot acceptance.
ok=(host_stop and b"EXITRD_STAGE2_ERROR stage=prepare-handoff rc=" in data
    and b"EXITRD_STAGE2_CAPABILITIES_READY" in data
    and b"EXITRD_LOOP_ATTACHED dev=/dev/loop0" in data
    and b"EXITRD_LOOP_ATTACHED dev=/dev/loop1" in data
    and b"EXITRD_T02_FORWARD_PIVOT" not in data and b"EXITRD_NATIVE_INIT_EXEC" not in data)
print("F05_REPEAT_CHARACTERIZATION="+("EXPECTED_BLOCK" if ok else "UNEXPECTED_RESULT"),flush=True)
sys.exit(0 if ok else 1)

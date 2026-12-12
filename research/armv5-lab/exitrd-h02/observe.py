#!/usr/bin/env python3
"""Bounded startup-only observer; never signal a guest reboot."""
import hashlib, os, selectors, subprocess, sys, time
from pathlib import Path
out=Path(sys.argv[1])
case=sys.argv[2]
positive=case in ("A","B")
expected={"C":"prepare-loop","D":"prepare-filesystems","E":"prepare-loop","F":"prepare-crc32c"}
p=subprocess.Popen(sys.argv[3:],stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,
                   stderr=subprocess.STDOUT,bufsize=0)
sel=selectors.DefaultSelector()
sel.register(p.stdout,selectors.EVENT_READ)
deadline=time.monotonic()+240
data=bytearray()
observed=False
def consume(chunk):
    data.extend(chunk)
    sys.stdout.buffer.write(chunk)
    sys.stdout.buffer.flush()
try:
    while time.monotonic()<deadline:
        for key,_ in sel.select(0.5):
            chunk=os.read(key.fd,65536)
            if chunk:
                consume(chunk)
            else:
                sel.unregister(key.fileobj)
        if positive:
            markers=(
                b"H02_ADAPTER_HANDOFF",
                b"EXITRD_EARLY_CRC32C_READY",b"EXITRD_EARLY_CAPABILITIES_READY",
                b"EXITRD_BOOTSTRAP_SWITCH_ROOT",b"EXITRD_STAGE2_CRC32C_READY",
                b"EXITRD_STAGE2_CAPABILITIES_READY",b"EXITRD_LOOP_ATTACHED dev=/dev/loop0",
                b"EXITRD_LOOP_ATTACHED dev=/dev/loop1",b"EXITRD_LIVE_CONSOLE_READY",
                b"EXITRD_T02_FORWARD_PIVOT",b"EXITRD_NATIVE_INIT_EXEC",b"procd: - init -")
            pos=[data.find(x) for x in markers]
            observed=all(i>=0 for i in pos) and all(x<y for x,y in zip(pos,pos[1:]))
        else:
            observed=("EXITRD_BOOTSTRAP_ERROR stage="+expected[case]+" rc=").encode() in data
        if observed or p.poll() is not None:
            break
finally:
    # Explicit host termination, not a clean guest shutdown.
    if p.poll() is None:
        p.terminate()
        try: p.wait(timeout=10)
        except subprocess.TimeoutExpired: p.kill();p.wait()
    consume(p.stdout.read())
    sel.close()
print(f"H02_HOST_STOP observed={int(observed)} qemu_rc={p.returncode}",flush=True)
before=(out/"fat-before.sha256").read_text().split()[0]
with (out/"lab-fat.img").open("rb") as f:
    after=hashlib.file_digest(f,"sha256").hexdigest()
print(f"H02_FAT_BEFORE={before} AFTER={after}",flush=True)
if positive:
    ok=observed and b"EXITRD_BOOTSTRAP_ERROR" not in data and b"EXITRD_STAGE2_ERROR" not in data
else:
    ok=(observed and before==after and b"EXITRD_BOOTSTRAP_SWITCH_ROOT" not in data
        and b"EXITRD_STAGE2_CAPABILITIES_READY" not in data
        and b"H02_ADAPTER_HANDOFF" in data)
    if case=="E": ok=ok and b"H02_PRELOADED_LOOP_ONE_ROLE" in data
    if case=="F":
        ok=(ok and b"H02_CRC32C_PROVIDER_OMITTED" in data
            and b"EXITRD_EARLY_FS ext4 registered" in data
            and b"EXITRD_EARLY_CRC32C_READY" not in data
            and b"EXITRD_EARLY_CAPABILITIES_READY" not in data)
print(f"H02_STARTUP_GATE={'PASS' if ok else 'FAIL'}",flush=True)
sys.exit(0 if ok else 1)

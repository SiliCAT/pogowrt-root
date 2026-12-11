#!/usr/bin/env python3
"""Independent observations; never convert differences into workflow gates."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import stat

def sha(p):
    with p.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()

def observe(root, entries):
    result = []
    for e in entries:
        p = root / e["path"].lstrip("/")
        row = {"path": e["path"], "expected": {k:e[k] for k in ("kind","mode","size","sha256","target") if k in e}}
        try:
            s = p.lstat()
            actual = {"mode": stat.S_IMODE(s.st_mode)}
            if stat.S_ISLNK(s.st_mode):
                actual.update(kind="symlink", target=os.readlink(p))
            elif stat.S_ISREG(s.st_mode):
                actual.update(kind=e["kind"] if e["kind"] != "symlink" else "regular", size=s.st_size, sha256=sha(p))
            else:
                actual.update(kind="other")
            row["actual"] = actual
        except OSError as ex:
            row["unavailable"] = str(ex)
        result.append(row)
    return result

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--a", type=Path, required=True)
    p.add_argument("--b", type=Path, required=True)
    p.add_argument("--root", type=Path, required=True)
    a = p.parse_args()
    m = json.loads((a.a/"manifest.json").read_text())
    entries = m["entries"]
    reference = ["/sbin/init","/sbin/procd","/lib/libc.so","/lib/libgcc_s.so.1",
        "/lib/libubox.so.20260213","/lib/libubus.so.20251202","/lib/libblobmsg_json.so.20260213",
        "/lib/libjson_script.so.20260213","/usr/lib/libjson-c.so.5.4.0","/usr/lib/libudebug.so"]
    actual = sorted(e["path"] for e in entries if e["kind"]=="elf" and "residency" in e["roles"])
    report = {
        "reference_residency_entities": sorted(reference), "observed_residency_entities": actual,
        "reference_only": sorted(set(reference)-set(actual)), "observed_only": sorted(set(actual)-set(reference)),
        "archives": [{"name": n, "sha256": sha(d/"runtime.tar.gz"), "bytes": (d/"runtime.tar.gz").stat().st_size} for n,d in (("A",a.a),("B",a.b))],
        "manifests": [{"name": n, "sha256": sha(d/"manifest.json")} for n,d in (("A",a.a),("B",a.b))],
        "residency_bytes": sum(e["size"] for e in entries if e["kind"]=="elf" and "residency" in e["roles"]),
        "payload_regular_bytes": sum(e.get("size",0) for e in entries),
        "source_observation": observe(a.root,entries), "bundle_observation": observe(a.a/"root",entries),
        "scope": "Host-side extracted source and bundle observations; no actual OverlayFS or ARM runtime execution."
    }
    print(json.dumps(report,indent=2,sort_keys=True))
if __name__ == "__main__":
    main()

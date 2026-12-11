#!/usr/bin/env python3
"""Offline ARM ELF closure from one extracted root, never host ldd."""
import collections
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess
import sys

src = Path(sys.argv[1]).resolve(strict=True)
out = Path(sys.argv[2]).resolve()
runtime = out / "runtime"
runtime.mkdir(exist_ok=False)
(runtime / "sbin").mkdir()
(runtime / "lib").mkdir()
reports = out / "elf-reports"
reports.mkdir()
records = []
physical = {}
by_alias = {}
processed = set()
todo = collections.deque()

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def resolve_in_root(name):
    # Absolute symlinks are interpreted inside the extracted root, never host /.
    pending = collections.deque(PurePosixPath(name).parts)
    done = []
    nlinks = 0
    while pending:
        part = pending.popleft()
        if part in ("/", "", "."):
            continue
        if part == "..":
            if not done:
                raise RuntimeError(f"path escaped source root: {name}")
            done.pop()
            continue
        candidate = src.joinpath(*done, part)
        if candidate.is_symlink():
            nlinks += 1
            if nlinks > 40:
                raise RuntimeError(f"symlink loop: {name}")
            dest = PurePosixPath(os.readlink(candidate))
            if dest.is_absolute():
                done = []
            pending.extendleft(reversed(dest.parts))
        else:
            done.append(part)
    p = src.joinpath(*done)
    if not p.is_file():
        raise FileNotFoundError(str(p))
    return p

def read_elf(p):
    raw = subprocess.check_output(
        ["readelf", "-W", "-h", "-l", "-d", "-A", str(p)],
        text=True, env={**os.environ, "LC_ALL": "C"})
    # These are active eligibility checks for the target experiment,
    # not a verdict emitted by the independent observation report.
    for pat in (r"Class:\s+ELF32", r"Machine:\s+ARM\s*$",
                r"Data:.*little endian", r"Flags:.*Version5 EABI"):
        if not re.search(pat, raw, re.M):
            raise RuntimeError(f"unexpected ELF identity: {p} / {pat}")
    if re.search(r"Flags:.*hard-float ABI", raw):
        raise RuntimeError(f"hard-float ELF not admitted: {p}")
    if re.search(r"\((?:RPATH|RUNPATH)\)", raw):
        raise RuntimeError(f"RPATH/RUNPATH needs explicit resolution: {p}")
    deps = re.findall(r"\(NEEDED\).*?\[([^\]]+)\]", raw)
    interp = re.search(r"Requesting program interpreter: ([^\]]+)\]", raw)
    return raw, deps, interp.group(1) if interp else None

def add(path, dest):
    p = resolve_in_root(path)
    digest = sha(p)
    dest = PurePosixPath(dest)
    target = runtime.joinpath(*dest.parts)
    if dest in by_alias:
        if by_alias[dest] != digest:
            raise RuntimeError(f"conflicting alias {dest}")
        return p
    if p in physical:
        target.symlink_to(os.path.relpath(runtime / physical[p], target.parent))
    else:
        shutil.copy2(p, target)
        physical[p] = str(dest)
    by_alias[dest] = digest
    records.append({"requested": path, "resolved": "/" + str(p.relative_to(src)),
                    "runtime": str(dest), "sha256": digest,
                    "bytes": p.stat().st_size, "symlink": target.is_symlink()})
    if p not in processed:
        raw, deps, interp = read_elf(p)
        processed.add(p)
        report = reports / (f"{len(processed):02d}-{p.name}.txt")
        report.write_text(raw)
        print(f"ELF={p.relative_to(src)} INTERP={interp} NEEDED={','.join(deps)}")
        for dep in deps:
            todo.append(dep)
        if interp:
            if not interp.startswith("/lib/") or not interp.endswith(".so.1"):
                raise RuntimeError(f"unexpected interpreter {interp}")
            add(interp, "lib/" + PurePosixPath(interp).name)
    return p

app = add("/sbin/procd", "sbin/procd")
raw, deps, interp = read_elf(app)
if not interp or not re.fullmatch(r"/lib/ld-musl-arm\.so\.1", interp):
    raise RuntimeError(f"unexpected ARM soft-float musl interpreter: {interp}")
while todo:
    name = todo.popleft()
    if not re.fullmatch(r"[A-Za-z0-9_.+-]+", name) or name in (".", ".."):
        raise RuntimeError(f"unsupported dependency name: {name}")
    candidates = []
    for directory in ("/lib", "/usr/lib", "/usr/local/lib"):
        path = directory + "/" + name
        try:
            p = resolve_in_root(path)
        except FileNotFoundError:
            continue
        candidates.append((path, p))
    if not candidates:
        raise RuntimeError(f"missing dependency {name}")
    if len({sha(p) for _, p in candidates}) != 1:
        raise RuntimeError(f"ambiguous dependency {name}: {candidates}")
    add(candidates[0][0], "lib/" + name)

# Retain native loader alias and libc SONAME without duplicating identical source inode paths.
assert sha(runtime / "sbin/procd") == sha(app)
assert (runtime / interp.lstrip("/")).is_file()
(out / "closure.json").write_text(json.dumps(records, indent=2) + "\n")
with (out / "runtime-files.tsv").open("w") as f:
    f.write("runtime\tsource\tbytes\tsha256\tsymlink\n")
    for row in records:
        f.write("\t".join(str(row[k]) for k in ("runtime","resolved","bytes","sha256","symlink")) + "\n")
print((out / "runtime-files.tsv").read_text(), end="")
print(f"PHYSICAL_ELF_FILES={len(physical)}")
print(f"PHYSICAL_ELF_BYTES={sum(p.stat().st_size for p in physical)}")
print(f"RUNTIME_ALIASES={len(records)}")
print("N02_CLOSURE_PREPARED=YES")
print("N04_CANDIDATE_FILESET_PREPARED=YES")

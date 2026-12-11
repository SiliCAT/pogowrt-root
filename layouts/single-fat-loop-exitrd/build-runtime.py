#!/usr/bin/env python3
"""Host-side ARMv5 musl runtime bundle generator. No target ELF execution."""
import argparse
import collections
import gzip
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import subprocess
import tarfile

SCHEMA = 1
RESIDENCY = ("/sbin/init", "/sbin/procd")
TOOLS = ("/bin/busybox", "/bin/sh")

def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()

def component(s):
    if not re.fullmatch(r"[A-Za-z0-9_.+-]+", s) or s in (".", ".."):
        raise ValueError("unsupported path component: " + repr(s))
    return s

class Root:
    """Resolve symlinks within target root, never with host realpath semantics."""
    def __init__(self, directory):
        self.root = Path(directory).resolve(strict=True)

    def resolve(self, path):
        if not path.startswith("/"):
            raise ValueError("expected absolute guest path: " + path)
        pending = collections.deque(path.split("/"))
        parts = []
        aliases = {}
        hops = 0
        while pending:
            part = pending.popleft()
            if part in ("", "."):
                continue
            if part == "..":
                if not parts:
                    raise ValueError("path escapes guest root: " + path)
                parts.pop()
                continue
            component(part)
            p = self.root.joinpath(*parts, part)
            st = p.lstat()
            guest = "/" + "/".join(parts + [part])
            if stat.S_ISLNK(st.st_mode):
                hops += 1
                if hops > 40:
                    raise ValueError("symlink loop: " + path)
                if pending:
                    raise ValueError("directory symlinks not supported: " + guest)
                target = os.readlink(p)
                if not target or any(c in target for c in "\r\n\t"):
                    raise ValueError("unsupported link: " + guest)
                aliases[guest] = target
                if target.startswith("/"):
                    parts = []
                pending.extendleft(reversed(target.split("/")))
                continue
            if pending and not stat.S_ISDIR(st.st_mode):
                raise ValueError("non-directory parent: " + guest)
            parts.append(part)
        result = "/" + "/".join(parts)
        p = self.root.joinpath(*parts)
        if not stat.S_ISREG(p.lstat().st_mode):
            raise ValueError("not a regular target ELF: " + result)
        return result, aliases

    def file(self, path):
        return self.root / path.lstrip("/")

    def search_paths(self, interp):
        # musl ld-musl-ARCH.path, no environment overrides.
        arch = re.fullmatch(r"/lib/ld-musl-(arm)\.so\.1", interp)
        if not arch:
            raise ValueError("unsupported PT_INTERP: " + interp)
        config = "/etc/ld-musl-" + arch.group(1) + ".path"
        # Include actual configured search path as a runtime input, if present.
        p = self.file(config)
        if not os.path.lexists(p):
            return ["/lib", "/usr/local/lib", "/usr/lib"], None
        resolved, aliases = self.resolve(config)
        if aliases:
            raise ValueError("symlinked musl path config not supported")
        raw = self.file(resolved).read_text(encoding="ascii")
        dirs = [d for d in re.split(r"[:\n]", raw) if d]
        if not dirs or any(not d.startswith("/") or any(x in (".", "..") for x in d.split("/")) for d in dirs):
            raise ValueError("unsupported musl search config")
        for d in dirs:
            for c in d.split("/"):
                if c:
                    component(c)
        return dirs, resolved

def elf_info(path):
    env = dict(os.environ, LC_ALL="C")
    out = subprocess.check_output(["readelf", "-W", "-h", "-l", "-d", "-A", str(path)], text=True, env=env, stderr=subprocess.STDOUT)
    def field(name):
        m = re.search(r"^\s*" + re.escape(name) + r":\s*(.+)$", out, re.M)
        return m.group(1).strip() if m else ""
    flags = field("Flags")
    cpu = re.search(r"Tag_CPU_arch:\s*(\S+)", out)
    # The interpreter / libc may omit ARM attributes; absence is recorded.
    if field("Class") != "ELF32" or "little endian" not in field("Data") or field("Machine") != "ARM":
        raise ValueError("not ARM ELF32 little-endian: " + str(path))
    if "Version5 EABI" not in flags or "hard-float ABI" in flags or "Tag_ABI_VFP_args: VFP registers" in out:
        raise ValueError("unsupported ARM ABI: " + str(path))
    if cpu and cpu.group(1) not in ("v4", "v4T", "v5T", "v5TE", "v5TEJ"):
        raise ValueError("unsupported CPU arch attribute: " + str(path))
    if re.search(r"\((RPATH|RUNPATH)\)", out):
        raise ValueError("RPATH/RUNPATH outside initial resolver scope: " + str(path))
    interpreters = re.findall(r"\[Requesting program interpreter: ([^\]]+)\]", out)
    if len(interpreters) > 1:
        raise ValueError("multiple interpreters")
    return {
        "class": field("Class"), "data": field("Data"), "machine": field("Machine"),
        "flags": flags, "cpu_arch": cpu.group(1) if cpu else None,
        "interp": interpreters[0] if interpreters else None,
        "needed": re.findall(r"\(NEEDED\).*?\[([^\]]+)\]", out),
    }

def build(root, image, dest):
    if dest.exists():
        raise ValueError("output must be a new directory")
    dest.mkdir(parents=True)
    payload = dest / "root"
    payload.mkdir()
    tree = Root(root)
    entries, cache = {}, {}
    dirs, config = tree.search_paths("/lib/ld-musl-arm.so.1")

    def add(path, role, kind, target=None, info=None):
        if path not in entries:
            p = tree.file(path)
            mode = stat.S_IMODE(p.lstat().st_mode)
            item = {"path": path, "kind": kind, "mode": mode, "roles": []}
            if kind == "symlink":
                item["target"] = target
            else:
                if mode & 0o7000:
                    raise ValueError("special mode not supported: " + path)
                item.update(size=p.stat().st_size, sha256=digest(p))
                if info is not None:
                    item["elf"] = info
            entries[path] = item
        if role not in entries[path]["roles"]:
            entries[path]["roles"].append(role)

    def resolve_needed(name):
        component(name)
        for d in dirs:
            candidate = d.rstrip("/") + "/" + name
            if os.path.lexists(tree.file(candidate)):
                # A malformed earlier candidate is a construction error,
                # not a reason to silently select a different library.
                tree.resolve(candidate)
                return candidate
        raise ValueError("unresolved DT_NEEDED: " + name)

    visited = set()
    def visit(path, role):
        real, aliases = tree.resolve(path)
        for alias, target in aliases.items():
            add(alias, role, "symlink", target)
        if real not in cache:
            cache[real] = elf_info(tree.file(real))
        info = cache[real]
        add(real, role, "elf", info=info)
        key = (real, role)
        if key in visited:
            return
        visited.add(key)
        if info["interp"]:
            if info["interp"] != "/lib/ld-musl-arm.so.1":
                raise ValueError("unsupported interpreter " + info["interp"])
            visit(info["interp"], role)
        for name in info["needed"]:
            visit(resolve_needed(name), role)

    for p in RESIDENCY:
        visit(p, "residency")
    for p in TOOLS:
        visit(p, "tool")
    if config:
        add(config, "loader-config", "config")
    for path, item in sorted(entries.items()):
        item["roles"].sort()
        target = payload / path.lstrip("/")
        target.parent.mkdir(parents=True, exist_ok=True)
        if item["kind"] == "symlink":
            target.symlink_to(item["target"])
        else:
            shutil.copyfile(tree.file(path), target)
            target.chmod(item["mode"])
    manifest = {
        "schema": SCHEMA, "scope": "ARMv5 musl; declared ELF dependency closure only",
        "source": {"sha256": digest(image), "bytes": image.stat().st_size},
        "entrypoints": {"residency": list(RESIDENCY), "tool": list(TOOLS)},
        "library_search": dirs, "loader_config": config,
        "entries": [entries[p] for p in sorted(entries)],
    }
    (dest / "manifest.json").write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n")
    # Simple machine-readable files for the future early-boot verifier.
    # Absolute paths here denote guest paths; SHA list is relative to root.
    (dest / "files.sha256").write_text("".join(
        f'{e["sha256"]}  {e["path"][1:]}\n' for e in manifest["entries"] if "sha256" in e))
    (dest / "aliases.tsv").write_text("".join(
        f'{e["path"]}\t{e["target"]}\n' for e in manifest["entries"] if e["kind"] == "symlink"))
    (dest / "residency.list").write_text("".join(
        e["path"] + "\n" for e in manifest["entries"] if e["kind"] == "elf" and "residency" in e["roles"]))
    # Host-only construction: deterministic archive, no host uid/gid/mtime.
    archive = dest / "runtime.tar.gz"
    with archive.open("wb") as raw, gzip.GzipFile(filename="", mode="wb", fileobj=raw, mtime=0) as gz:
        with tarfile.open(fileobj=gz, mode="w", format=tarfile.PAX_FORMAT, dereference=False) as tar:
            def normalized(t):
                t.uid = t.gid = 0
                t.uname = t.gname = ""
                t.mtime = 0
                if t.isdir():
                    t.mode = 0o755
                return t
            for name in ("manifest.json", "files.sha256", "aliases.tsv", "residency.list", "root"):
                tar.add(dest / name, arcname=name, filter=normalized)
    print(json.dumps({"archive_sha256": digest(archive), "entries": len(entries), "source": manifest["source"]}, sort_keys=True))

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--root", type=Path, required=True, help="fresh extraction of --image")
    p.add_argument("--image", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    a = p.parse_args()
    build(a.root, a.image, a.out)

if __name__ == "__main__":
    main()

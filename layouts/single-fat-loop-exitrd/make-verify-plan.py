#!/usr/bin/env python3
"""Translate a trusted v1 manifest into a bounded target-side identity plan."""
import argparse
import json
from pathlib import Path
import re

def path_ok(p):
    if not isinstance(p,str) or not re.fullmatch(r"/[A-Za-z0-9_.+-]+(?:/[A-Za-z0-9_.+-]+)*",p) or any(c in (".","..") for c in p.split("/")):
        raise ValueError("unsupported guest path: "+repr(p))
    return p

def plan(m):
    if m["schema"] != 1:
        raise ValueError("unsupported manifest schema")
    entries = {}
    for e in m["entries"]:
        p = path_ok(e["path"])
        if p in entries or e["kind"] not in ("elf","config","symlink"):
            raise ValueError("duplicate or unsupported entry")
        entries[p] = e
    rows = {}
    def add(p,kind,mode=0):
        p = path_ok(p)
        row = (kind,mode,p)
        if p in rows and rows[p] != row:
            raise ValueError("conflicting plan: "+p)
        rows[p] = row
    for p,e in entries.items():
        add(p,"L" if e["kind"]=="symlink" else "F",e["mode"])
    config = "/etc/ld-musl-arm.path"
    if m["loader_config"] is None:
        add(config,"A")
    elif m["loader_config"] != config or config not in entries:
        raise ValueError("unsupported loader config")
    dirs = [path_ok(d) for d in m["library_search"]]
    # Reject symlink/non-directory search prefixes even where no library is present.
    for d in dirs:
        add(d,"D")
    for e in entries.values():
        if e["kind"] != "elf":
            continue
        for name in e["elf"]["needed"]:
            if not re.fullmatch(r"[A-Za-z0-9_.+-]+",name) or name in (".",".."):
                raise ValueError("unsupported needed name")
            for d in dirs:
                p = d+"/"+name
                if p in entries:
                    break
                add(p,"A")
            else:
                raise ValueError("unresolved manifest dependency "+name)
    return [rows[p] for p in sorted(rows)]

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("manifest",type=Path)
    a=p.parse_args()
    for kind,mode,path in plan(json.loads(a.manifest.read_text())):
        print(f"{kind}\t{mode:o}\t{path}")

if __name__=="__main__":
    main()

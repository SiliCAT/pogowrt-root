#!/usr/bin/env python3
"""F05.10 isolated source transform: retain FAT below the RAM management root."""
import hashlib
import json
from pathlib import Path
import sys

src, image, runtime = map(Path, sys.argv[1:4])
def sha(p):
    with p.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()

def edit(name, pairs):
    path = src / name
    s = path.read_text()
    for old, new, n in pairs:
        if s.count(old) != n:
            raise SystemExit(f"{name}: expected {n} matches for {old!r}, found {s.count(old)}")
        s = s.replace(old, new)
    path.write_text(s)

edit("stage2-layout.sh", [
    ("for p in .exitrd boot; do", "for p in .exitrd; do", 1),
    ("for p in .exitrd boot rom overlay dev proc sys tmp; do",
     "for p in .exitrd rom overlay dev proc sys tmp; do", 1),
    ('"$bb" mount -o move /storage/boot /sysroot/boot\n', "", 1),
    ('mount_state /sysroot/boot "$bootid" "$bootmm" vfat rw',
     'mount_state /storage/boot "$bootid" "$bootmm" vfat rw', 1),
])
edit("transaction.c", [
    ('move_one("/boot","/.exitrd/storage/boot",0)||', "", 1),
])
edit("mount_root.sh", [
    ("expected=/boot/openwrt/", "expected=/.exitrd/storage/boot/openwrt/", 2),
    ('$5=="/boot"', '$5=="/.exitrd/storage/boot"', 1),
])
edit("exit-release.h", [
    ('require_mount("/boot",', 'require_mount("/.exitrd/storage/boot",', 1),
])
manifest = runtime / "manifest.json"
assert json.loads(manifest.read_text())["source"] == {
    "sha256": sha(image), "bytes": image.stat().st_size}
assert sha(image) == "322f31850a71fc2a83b45076a08520f5d42f1762957435932b35f4b783c72f9a"
edit("build-layout.sh", [
    ("4851770a17246d2336e2e4c62de232404a0e6d8c39375041b6649fe177521f5d", sha(image), 3),
    ("77c7a1ece2a7626b6ba68172da6db1cdc54c46603d01aff37a4f9e194a779c34", sha(runtime / "runtime.tar.gz"), 1),
    ("dd33c3f3b297406152d819968b6aa1700932414be968cb7cdb6efbcb30d6d32e", sha(manifest), 1),
    ("F05.09 nonpersistent engineering candidate.", "F05.10 retained-FAT research candidate.", 1),
    ("Requires immutable /.exitrd and /boot directories", "Requires immutable /.exitrd directory", 1),
])

#!/usr/bin/env python3
"""Compare extracted trees; only two new static directories are permitted."""
import hashlib, os, stat, sys
from pathlib import Path
def inventory(root):
    entries, links = {}, {}
    def walk(p, key):
        s=p.lstat()
        kind=stat.S_IFMT(s.st_mode)
        item={"mode":s.st_mode,"uid":s.st_uid,"gid":s.st_gid,
              "mtime":s.st_mtime_ns,
              "xattrs":{n:os.getxattr(p,n,follow_symlinks=False).hex()
                        for n in os.listxattr(p,follow_symlinks=False)}}
        if stat.S_ISREG(kind):
            with p.open("rb") as f:
                item["hash"]=hashlib.file_digest(f,"sha256").hexdigest()
            item["size"]=s.st_size
        elif stat.S_ISLNK(kind): item["target"]=os.readlink(p)
        elif stat.S_ISCHR(kind) or stat.S_ISBLK(kind): item["rdev"]=s.st_rdev
        entries[key]=item
        if stat.S_ISDIR(kind):
            for child in sorted(p.iterdir()): walk(child,key.rstrip("/")+"/"+child.name)
        else:
            links.setdefault((s.st_dev,s.st_ino),[]).append(key)
    walk(root,"/")
    return entries,sorted(sorted(v) for v in links.values() if len(v)>1)
a,al=inventory(Path(sys.argv[1]))
b,bl=inventory(Path(sys.argv[2]))
new=set(b)-set(a)
assert new=={"/.exitrd","/boot"}, new
assert not set(a)-set(b)
for p in sorted(new):
    s=b[p]
    assert s["mode"]==stat.S_IFDIR|0o755 and s["uid"]==s["gid"]==0 and not s["xattrs"],(p,s)
    print("ANCHOR_ADDED",p,s)
# Root directory mtime can change when its children change; all other
# observed root attributes and existing path metadata are compared.
print("ANCHOR_ROOT_MTIME",a["/"].pop("mtime"),b["/"].pop("mtime"))
for p in a:
    assert a[p]==b[p],(p,a[p],b[p])
assert al==bl,"hardlink groups differ"
for p in ("/dev","/rom","/overlay","/proc","/sys","/tmp"):
    assert stat.S_ISDIR(b[p]["mode"]),p
assert stat.S_ISCHR(b["/dev/console"]["mode"]) and b["/dev/console"]["rdev"]==os.makedev(5,1)
print(f"ANCHOR_TREE_GATE=PASS existing_paths={len(a)} hardlink_groups={len(al)}")

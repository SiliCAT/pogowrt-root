#!/usr/bin/env python3
"""Host-only static-anchor variant, built from already-tested B transform."""
import hashlib, json, sys
from pathlib import Path
src, image, runtime=map(Path,sys.argv[1:4])
def digest(p):
    with p.open("rb") as f: return hashlib.file_digest(f,"sha256").hexdigest()
def replace(s,a,b):
    if s.count(a)!=1: raise SystemExit("anchor mismatch: "+a)
    return s.replace(a,b)
p=src/"stage2-layout.sh"
s=p.read_text()
old='[ ! -e /sysroot/.exitrd ] && [ ! -L /sysroot/.exitrd ] || exit 1\nfor p in .exitrd boot rom overlay dev proc sys tmp; do safe_dir "/sysroot/$p"; done'
new='''# Immutable RootFS mountpoint contract: no generated persistent interfaces.
# Reject upper conflicts; never create, delete or migrate historical objects.
for p in .exitrd boot; do
    [ -d "/storage/rom/$p" ] && [ ! -L "/storage/rom/$p" ] || exit 1
    [ ! -e "/storage/upper/p1-root/upper/$p" ] && [ ! -L "/storage/upper/p1-root/upper/$p" ] || exit 1
    for item in "/sysroot/$p"/* "/sysroot/$p"/.[!.]* "/sysroot/$p"/..?*; do
        [ ! -e "$item" ] && [ ! -L "$item" ] || exit 1
    done
done
for p in .exitrd boot rom overlay dev proc sys tmp; do
    [ -d "/sysroot/$p" ] && [ ! -L "/sysroot/$p" ] || exit 1
done
echo EXITRD_STATIC_ANCHORS_READY'''
s=replace(s,old,new)
s=replace(s,'''if [ ! -c /sysroot/dev/console ]; then
    [ ! -e /sysroot/dev/console ]
    "$bb" mknod /sysroot/dev/console c 5 1
    "$bb" chmod 0600 /sysroot/dev/console
fi''','[ -c /sysroot/dev/console ] || exit 1')
p.write_text(s)
manifest=json.loads((runtime/"manifest.json").read_text())
assert manifest["source"]=={"sha256":digest(image),"bytes":image.stat().st_size}
# Rebind build-time pins to this new immutable input. No target-side
# relaxation or old-state/version selection; archived rendered build source.
p=src/"build-layout.sh"
s=p.read_text()
for old,new,count in [
 ("aaa183cb110590bbaeec9d1a8288e4754c9d0a16b679f7427a084cb7a3b61629",digest(image),3),
 ("e8191fb45cefd0caa2309e6b748d91c48908dd4fa012383c412a026582f48c0a",digest(runtime/"runtime.tar.gz"),1),
 ("347eb1e34a6e8dc5a400b11b4ca99108708fcff5f97d2979f2dfe4358c2a633c",digest(runtime/"manifest.json"),1)]:
    assert s.count(old)==count,(old,s.count(old))
    s=s.replace(old,new)
p.write_text(s)

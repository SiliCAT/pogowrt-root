#!/usr/bin/env python3
"""Host-only, fail-closed exact source edits of the F05.06 frozen layout."""
import sys
from pathlib import Path
root=Path(sys.argv[1])
variant=sys.argv[2]
if variant not in ("A","B"): raise SystemExit("invalid variant")
def replace(text,old,new):
    if text.count(old)!=1: raise SystemExit("source anchor mismatch: "+old)
    return text.replace(old,new)
p=root/"stage2-layout.sh"
s=p.read_text()
s=replace(s,'[ ! -e /sysroot/.exitrd ] && [ ! -L /sysroot/.exitrd ]','[ ! -e /sysroot/.exitrd ] && [ ! -L /sysroot/.exitrd ] || exit 1')
s=replace(s,'# Install an explicit administrator entry; never replace an unrelated path.\n[ ! -e /sysroot/sbin/exitrd ] && [ ! -L /sysroot/sbin/exitrd ]\n"$bb" ln -s /.exitrd/exitrd/support/exitrd /sysroot/sbin/exitrd','# No persistent administrator entry; use the direct RAM path.\n[ ! -e /sysroot/sbin/exitrd ] && [ ! -L /sysroot/sbin/exitrd ] || exit 1')
if variant=="B":
    s=replace(s,'[ ! -e /sysroot/sbin/.mount_root.exitrd-new ] && [ ! -L /sysroot/sbin/.mount_root.exitrd-new ]\n"$bb" cp "$support/mount_root" /sysroot/sbin/.mount_root.exitrd-new\n"$bb" chmod 0755 /sysroot/sbin/.mount_root.exitrd-new\n"$bb" mv -f /sysroot/sbin/.mount_root.exitrd-new /sysroot/sbin/mount_root','''# Use the existing native file as the mount target; no upper copy.
"$bb" mount -o bind "$support/mount_root" /sysroot/sbin/mount_root
[ "$("$bb" stat -L -c '%d:%i' "$support/mount_root")" = "$("$bb" stat -L -c '%d:%i' /sysroot/sbin/mount_root)" ] || exit 1
echo EXITRD_WRAPPER_BIND_READY''')
    t=root/"transaction.c"
    c=t.read_text()
    old='    if(tasks(0,0)!=0||now()-start>180.0){free(before);return blocked("late residual or budget");}'
    new='''    /* Extra transient file bind, not an ELF residency role. Move through the
     * existing reversible mount transaction after service convergence. */
    if(!same(sid("/sbin/mount_root"),sid("/.exitrd/exitrd/support/mount_root")) ||
       move_one("/sbin/mount_root","/.exitrd/kept-elf/mount-root-wrapper",1)) {
        free(before);return blocked("wrapper mount move");
    }
    if(!same(sid("/.exitrd/kept-elf/mount-root-wrapper"),sid("/.exitrd/exitrd/support/mount_root"))) {
        free(before);return blocked("wrapper mount identity");
    }
    puts("EXITRD_WRAPPER_MOVED");
'''+old
    t.write_text(replace(c,old,new))
p.write_text(s)

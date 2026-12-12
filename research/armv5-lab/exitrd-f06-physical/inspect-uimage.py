#!/usr/bin/env python3
"""Observe exact embedded archive in frozen lio-uImage, not a rebuilt root tree."""
import argparse
import hashlib
import lzma
from pathlib import Path
import stat
import struct
import sys
import zlib

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "scripts"))
from reporting import Report, ObservationUnavailable

CPIO_BYTES=14715904
CPIO_SHA="78fecf8870353d6499957abcee14f2164c906ec5b9d45dae813b1b0614a40338"

def sha(data):
    return hashlib.sha256(data).hexdigest()

def entries(data):
    pos=0
    result={}
    while pos+110<=len(data):
        h=data[pos:pos+110]
        if h[:6] not in (b"070701",b"070702"):
            raise ObservationUnavailable("Invalid newc header")
        fields=[int(h[6+i*8:14+i*8],16) for i in range(13)]
        mode,uid,gid,length,ns=fields[1],fields[2],fields[3],fields[6],fields[11]
        pos+=110
        if not 1<=ns<=4096 or pos+ns>len(data) or data[pos+ns-1]!=0:
            raise ObservationUnavailable("Invalid newc name")
        name=data[pos:pos+ns-1].decode().removeprefix("./").lstrip("/")
        pos=(pos+ns+3)&~3
        if pos+length>len(data):
            raise ObservationUnavailable("Truncated entry")
        body=data[pos:pos+length]
        pos=(pos+length+3)&~3
        if name=="TRAILER!!!":
            return result
        row={"mode":f"{stat.S_IMODE(mode):04o}","type":stat.filemode(mode)[0],
             "uid":uid,"gid":gid,"bytes":length}
        if stat.S_ISREG(mode):
            row["sha256"]=sha(body)
        if stat.S_ISLNK(mode):
            row["target"]=body.decode()
        result[name]=row
    raise ObservationUnavailable("No newc trailer")

def find_archive(payload):
    magic=b"\xfd7zXZ\x00"
    off=0
    while (i:=payload.find(magic,off))>=0:
        off=i+1
        try:
            dec=lzma.LZMADecompressor(format=lzma.FORMAT_XZ,memlimit=128*1024*1024)
            raw=dec.decompress(payload[i:],max_length=64*1024*1024)
            if not dec.eof: continue
        except lzma.LZMAError:
            continue
        # Match the exact archived byte range and digest from original build.
        # Filter on trailer near end; avoids hashing every embedded newc entry.
        j=0
        while (start:=raw.find(b"070701",j))>=0:
            j=start+1
            end=start+CPIO_BYTES
            if end>len(raw): break
            if b"TRAILER!!!" not in raw[max(start,end-1024):end]: continue
            candidate=raw[start:end]
            if sha(candidate)==CPIO_SHA:
                return candidate,{"xz_offset":i,"archive_offset":start,"kernel_bytes":len(raw)}
    raise ObservationUnavailable("Exact embedded CPIO not recovered from supported XZ streams")

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("uimage",type=Path)
    ap.add_argument("out",type=Path)
    args=ap.parse_args()
    args.out.mkdir(parents=True,exist_ok=True)
    r=Report()
    data=args.uimage.read_bytes()
    r.add("uImage SHA256","cb27d9ccc3982fc660b361b0de1efded18993cc510b8119fce1c6b89d678077c",sha(data))
    if len(data)<64:
        raise RuntimeError("Truncated uImage")
    header=data[:64]
    magic,hcrc,ts,size,load,entry,dcrc,osid,arch,kind,comp,name=struct.unpack(">7I4B32s",header)
    payload=data[64:64+size]
    r.add("uImage header/payload CRC32",{"header":f"{hcrc:08x}","payload":f"{dcrc:08x}","size":size},
          {"magic":f"{magic:08x}","header":f"{zlib.crc32(header[:4]+bytes(4)+header[8:]):08x}",
           "payload":f"{zlib.crc32(payload):08x}","size":len(payload),"compression":comp})
    result=r.observe("Embedded CPIO",{"bytes":CPIO_BYTES,"sha256":CPIO_SHA},
                     lambda:find_archive(payload),
                     lambda v:{"bytes":len(v[0]),"sha256":sha(v[0]),**v[1]})
    if result is None:
        r.add("Early file inventory","Actual embedded archive",unavailable_reason="Exact archive unavailable")
        r.emit()
        return
    archive,offsets=result
    (args.out/"initramfs.cpio").write_bytes(archive)
    inv=r.observe("Early path inventory","Parse newc entries",lambda:entries(archive),lambda x:len(x))
    if inv is not None:
        import json
        (args.out/"early-inventory.json").write_text(json.dumps(inv,indent=2,sort_keys=True)+"\n")
        for p in ["sbin/sd-init","bin/busybox","bin/sh","sbin/insmod","sbin/modprobe","sbin/kmodloader","lib/ld-musl-arm.so.1"]:
            r.add(p,"Record actual file or link",inv.get(p),"Not in archive" if p not in inv else None)
        for name in ["loop","ext4","jbd2","mbcache","crc32c_generic"]:
            paths={p:v for p,v in inv.items() if p.startswith("lib/modules/") and p.rsplit("/",1)[-1]==name+".ko"}
            r.add("Module "+name,"Record file if modular",paths)
        r.add("Board compatible string in uImage","cloudengines,pogoplugv4",b"cloudengines,pogoplugv4\0" in payload)
    r.emit()

if __name__=="__main__":
    main()

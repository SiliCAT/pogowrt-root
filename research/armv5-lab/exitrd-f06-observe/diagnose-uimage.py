#!/usr/bin/env python3
"""Read-only F06.02 O01-O06 diagnostic against the frozen physical uImage."""
import argparse
import hashlib
import json
import lzma
from pathlib import Path
import re
import stat
import struct
import zlib

IMAGE_SHA = "cb27d9ccc3982fc660b361b0de1efded18993cc510b8119fce1c6b89d678077c"
CPIO_BYTES = 14715904
CPIO_SHA = "78fecf8870353d6499957abcee14f2164c906ec5b9d45dae813b1b0614a40338"
SD_INIT_SHA = "5f4969f661c758c627143b22f8738c818ee0dc038e3fa23b21d311fa1bbb02b7"
XZ_MAGIC = b"\xfd7zXZ\x00"
NEWC = re.compile(b"07070[12]")
HEX = re.compile(b"[0-9a-fA-F]{104}")
MAX_RAW = 128 * 1024 * 1024
MAX_HASHES = 2048

def sha(data):
    return hashlib.sha256(data).hexdigest()

def align4(n):
    return (n + 3) & ~3

def entry(data, pos, origin):
    h = data[pos:pos+110]
    if len(h) != 110 or h[:6] not in (b"070701", b"070702") or not HEX.fullmatch(h[6:]):
        raise ValueError("invalid newc header at %d" % pos)
    fields = [int(h[6+i*8:14+i*8], 16) for i in range(13)]
    ino, mode, uid, gid, nlink, mtime, size, dmaj, dmin, rmaj, rmin, ns, check = fields
    name_end = pos + 110 + ns
    if not 1 <= ns <= 4096 or name_end > len(data):
        raise ValueError("invalid name size")
    name_bytes = data[pos+110:name_end]
    name_part, sep, name_pad = name_bytes.partition(b"\0")
    if not sep or not name_part or any(name_pad):
        raise ValueError("invalid name terminator or padding")
    name = name_part.decode("utf-8", "surrogateescape")
    body_start = origin + align4(name_end-origin)
    end = body_start + size
    nxt = origin + align4(end-origin)
    if nxt > len(data):
        raise ValueError("truncated body")
    if any(data[name_end:body_start]) or any(data[end:nxt]):
        raise ValueError("nonzero entry padding")
    body = memoryview(data)[body_start:end]
    if h[:6] == b"070702" and sum(body) & 0xffffffff != check:
        raise ValueError("newc CRC mismatch")
    if name == "TRAILER!!!":
        if size:
            raise ValueError("nonempty trailer")
        return name, None, nxt
    if stat.S_IFMT(mode) not in (stat.S_IFREG, stat.S_IFDIR, stat.S_IFLNK, stat.S_IFCHR, stat.S_IFBLK, stat.S_IFIFO, stat.S_IFSOCK):
        raise ValueError("invalid file type")
    clean = name.removeprefix("./").lstrip("/") or "."
    if ".." in clean.split("/"):
        raise ValueError("parent path in archive")
    row = {"path": clean, "mode": "%04o" % stat.S_IMODE(mode), "type": stat.filemode(mode)[0],
           "uid": uid, "gid": gid, "bytes": size, "ino": ino, "nlink": nlink,
           "dev": [dmaj, dmin], "rdev": [rmaj, rmin], "header_offset": pos}
    if stat.S_ISREG(mode):
        row["sha256"] = sha(body)
    if stat.S_ISLNK(mode):
        row["target"] = bytes(body).decode("utf-8", "surrogateescape")
    return name, row, nxt

def segment(data, start):
    rows = []
    pos = start
    while pos < len(data):
        name, row, pos = entry(data, pos, start)
        if row is None:
            return pos, rows
        rows.append(row)
    raise ValueError("missing TRAILER!!!")

def inventory(data):
    pos = 0
    segments = []
    rows = []
    while pos < len(data):
        while pos < len(data) and data[pos] == 0:
            pos += 1
        if pos == len(data):
            break
        if pos % 4:
            raise ValueError("unaligned archive start")
        end, items = segment(data, pos)
        segments.append({"start": pos, "end": end, "entries": len(items)})
        for item in items:
            item["segment"] = len(segments)-1
        rows.extend(items)
        pos = end
    if not segments:
        raise ValueError("no newc segments")
    return segments, rows

def offsets(data, magic):
    pos = 0
    while (i := data.find(magic, pos)) >= 0:
        yield i
        pos = i + 1

def scan_raw(raw, length, digest, row):
    hits = list(NEWC.finditer(raw))
    row["newc_magic_count"] = len(hits)
    row["first_magic_offsets"] = [m.start() for m in hits[:32]]
    candidates = []
    covered = -1
    hashes = 0
    exact = None
    tested = set()
    def try_hash(start):
        nonlocal hashes
        if start < 0 or start + length > len(raw) or start in tested or hashes >= MAX_HASHES:
            return False
        tested.add(start)
        hashes += 1
        return sha(memoryview(raw)[start:start+length]) == digest
    for m in hits:
        start = m.start()
        # A structurally parsed segment skips its interior only for the diagnostic
        # inventory, not for the independent exact-hash search.
        try:
            name, item, _ = entry(raw, start, start)
        except (ValueError, UnicodeError):
            continue
        if try_hash(start):
            exact = start
            break
        if start < covered:
            continue
        try:
            end, items = segment(raw, start)
        except (ValueError, UnicodeError) as exc:
            if len(candidates) < 32:
                candidates.append({"start": start, "first_name": name, "error": str(exc)})
            continue
        covered = end
        pad_end = end
        while pad_end < len(raw) and raw[pad_end] == 0:
            pad_end += 1
        # Test leading zero padding up to one cpio block, without requiring
        # TRAILER!!! to fall near the expected archive end.
        for pad in range(4, min(512, start)+1, 4):
            if any(raw[start-pad:start]):
                break
            if try_hash(start-pad):
                exact = start-pad
                break
        if len(candidates) < 32:
            candidates.append({"start": start, "first_name": name, "trailer_end": end,
                               "segment_bytes": end-start, "following_zero_bytes": pad_end-end,
                               "entries": len(items), "first_paths": [x["path"] for x in items[:6]],
                               "sd_init": [x for x in items if x["path"] == "sbin/sd-init"]})
        if exact is not None:
            break
    row["structural_candidates"] = candidates
    row["exact_hash_attempts"] = hashes
    row["hash_budget_exhausted"] = hashes >= MAX_HASHES
    if exact is not None:
        row["exact_offset"] = exact
        return raw[exact:exact+length]
    return None

def scan(payload, length, digest):
    report = []
    matches = []
    for off in offsets(payload, XZ_MAGIC):
        row = {"xz_offset": off}
        report.append(row)
        try:
            # 128 MiB dictionary plus decoder overhead can exceed a 128 MiB
            # memory limit. Record failures explicitly; retain bounded output.
            dec = lzma.LZMADecompressor(format=lzma.FORMAT_XZ, memlimit=512*1024*1024)
            raw = dec.decompress(payload[off:], max_length=MAX_RAW)
            row.update(raw_bytes=len(raw), eof=dec.eof, needs_input=dec.needs_input)
            if not dec.eof:
                row["error"] = "output limit or incomplete stream"
                continue
            row.update(compressed_bytes=len(payload)-off-len(dec.unused_data), raw_sha256=sha(raw))
        except lzma.LZMAError as exc:
            row["error"] = str(exc)
            continue
        archive = scan_raw(raw, length, digest, row)
        if archive is not None:
            matches.append((off, row["exact_offset"], archive))
    return report, matches

def self_test():
    def record(name, mode, body=b""):
        name = name.encode()+b"\0"
        f = [1, mode, 0, 0, 1, 0, len(body), 0, 0, 0, 0, len(name), 0]
        h = b"070701"+b"".join(("%08x"%x).encode() for x in f)+name
        return h+b"\0"*(-len(h)%4)+body+b"\0"*(-len(body)%4)
    first = record("sbin/sd-init", stat.S_IFREG|0o755, b"test")+record("TRAILER!!!", 0)
    second = record("dev", stat.S_IFDIR|0o755)+record("TRAILER!!!", 0)
    archive = b"\0"*4+first+b"\0"*2048+second+b"\0"*2048
    payload = XZ_MAGIC+b"invalid"+lzma.compress(b"fake kernel\0\0"+archive+b"end", check=lzma.CHECK_CRC32)
    report, matches = scan(payload, len(archive), sha(archive))
    assert len(report) == 2 and "error" in report[0] and len(matches) == 1
    assert matches[0][2] == archive
    segs, rows = inventory(archive)
    assert len(segs) == 2 and rows[0]["path"] == "sbin/sd-init"
    assert not scan(payload, len(archive), "0"*64)[1]
    print("F06_OBSERVE_FIXTURE=PASS (bad XZ, padding, multi-newc, digest mismatch)")

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("image", nargs="?", type=Path)
    ap.add_argument("out", nargs="?", type=Path)
    ap.add_argument("--self-test", action="store_true")
    args = ap.parse_args()
    if args.self_test:
        self_test()
        return 0
    out = args.out
    out.mkdir(parents=True, exist_ok=True)
    data = args.image.read_bytes()
    if sha(data) != IMAGE_SHA or len(data) < 64:
        raise SystemExit("frozen image identity mismatch")
    h = data[:64]
    magic, hcrc, ts, size, load, entry_addr, dcrc, osid, arch, kind, comp, name = struct.unpack(">7I4B32s", h)
    payload = data[64:64+size]
    if (magic != 0x27051956 or len(payload) != size or
        zlib.crc32(h[:4]+bytes(4)+h[8:]) != hcrc or zlib.crc32(payload) != dcrc):
        raise SystemExit("uImage header/payload CRC mismatch")
    streams, matches = scan(payload, CPIO_BYTES, CPIO_SHA)
    report = {"image_sha256": IMAGE_SHA, "payload_bytes": size, "header_compression": comp,
              "expected_archive_bytes": CPIO_BYTES, "expected_archive_sha256": CPIO_SHA,
              "streams": streams, "exact_matches": [{"xz_offset": x[0], "archive_offset": x[1]} for x in matches],
              "status": "EXACT_UNIQUE" if len(matches) == 1 else "OBSERVATION_UNAVAILABLE"}
    if len(matches) == 1:
        archive = matches[0][2]
        try:
            segs, rows = inventory(archive)
            report["segments"] = segs
            report["entries"] = len(rows)
            sd = [x for x in rows if x["path"] == "sbin/sd-init"]
            report["sd_init"] = sd
            report["board_compatible_in_payload"] = b"cloudengines,pogoplugv4\0" in payload
            if len(sd) != 1 or sd[0].get("sha256") != SD_INIT_SHA or sd[0]["mode"] != "0755":
                raise ValueError("sd-init identity mismatch")
            (out/"initramfs.cpio").write_bytes(archive)
            (out/"early-inventory.json").write_text(json.dumps(rows, indent=2)+"\n")
            # GNU cpio stops at the first trailer; extract each verified segment.
            parts = out/"segments"
            parts.mkdir()
            for i, s in enumerate(segs):
                (parts/("%04d.cpio"%i)).write_bytes(archive[s["start"]:s["end"]])
        except (ValueError, UnicodeError) as exc:
            report["status"] = "INVENTORY_UNAVAILABLE"
            report["inventory_error"] = str(exc)
    (out/"diagnostic.json").write_text(json.dumps(report, indent=2)+"\n")
    print(json.dumps(report, indent=2))
    return 0 if report["status"] == "EXACT_UNIQUE" else 2

if __name__ == "__main__":
    raise SystemExit(main())

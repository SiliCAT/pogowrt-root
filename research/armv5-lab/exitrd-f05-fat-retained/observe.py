#!/usr/bin/env python3
"""Require same FAT identity across bootstrap, live mount, reverse and release."""
import re
import sys
from pathlib import Path
s = Path(sys.argv[1]).read_text(errors="replace").replace("\r", "")
source = re.findall(r"EXITRD_BOOT_SOURCE dev=\S+ mm=(\d+:\d+) mount_id=(\d+)", s)
assert len(source) == 1, source
mm, mid = source[0]
live = re.findall(r"EXITRD_MOUNT_ID path=/\.exitrd/storage/boot id=(\d+) mm=(\d+:\d+) fs=vfat vfs=(\S+) super=(\S+)", s)
post = re.findall(r"EXITRD_MOUNT_ID path=/storage/boot id=(\d+) mm=(\d+:\d+) fs=vfat vfs=(\S+) super=(\S+)", s)
assert live and post, (live, post)
for row in live + post:
    assert row[:2] == (mid, mm) and row[2].split(",")[0] == row[3].split(",")[0] == "rw", row
for image in ("pogowrt.squashfs", "overlay.img"):
    assert re.search(r"EXITRD_MOUNT_ROOT_LOOP loop[01] backing=/\.exitrd/storage/boot/openwrt/" + re.escape(image) + r" ro=", s), image
    assert re.search(r"EXITRD_LOOP_RELEASE dev=/dev/loop[01] backing=/storage/boot/openwrt/" + re.escape(image) + r" inode=", s), image
assert not re.search(r"EXITRD_OP MS_MOVE /boot\b", s)
assert "EXITRD_STORAGE_RELEASED" in s
print(f"F05_10_FAT_IDENTITY_GATE=PASS id={mid} mm={mm} live={len(live)} reverse={len(post)}")

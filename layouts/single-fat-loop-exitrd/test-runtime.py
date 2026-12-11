#!/usr/bin/env python3
"""Host-side unit tests of the construction program; not firmware acceptance."""
import importlib.util
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import hashlib

spec = importlib.util.spec_from_file_location("builder", Path(__file__).with_name("build-runtime.py"))
builder = importlib.util.module_from_spec(spec)
spec.loader.exec_module(builder)

class Construction(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.base = Path(self.tmp.name)
        self.root = self.base / "source"
        for name in ("bin","sbin","lib","usr/lib","etc"):
            (self.root/name).mkdir(parents=True)
        for p in ("bin/busybox","sbin/init","sbin/procd","lib/libc.so","usr/lib/liba.so.2"):
            (self.root/p).write_bytes(p.encode())
        (self.root/"bin/sh").symlink_to("/bin/busybox")
        (self.root/"lib/ld-musl-arm.so.1").symlink_to("libc.so")
        (self.root/"usr/lib/liba.so").symlink_to("liba.so.2")
        self.image = self.base / "image"
        self.image.write_bytes(b"fixture")

    def fake_elf(self, p):
        interp = "/lib/ld-musl-arm.so.1" if p.name in ("init","procd","busybox") else None
        needed = ["libc.so","liba.so"] if p.name in ("init","procd") else (["libc.so"] if p.name=="busybox" else [])
        return {"interp":interp,"needed":needed}

    def test_closure_and_reproducibility(self):
        with patch.object(builder,"elf_info",side_effect=self.fake_elf):
            a,b = self.base/"A",self.base/"B"
            builder.build(self.root,self.image,a)
            builder.build(self.root,self.image,b)
        self.assertEqual((a/"runtime.tar.gz").read_bytes(), (b/"runtime.tar.gz").read_bytes())
        self.assertEqual((a/"residency.list").read_text().splitlines(),
            ["/lib/libc.so","/sbin/init","/sbin/procd","/usr/lib/liba.so.2"])
        self.assertEqual((a/"root/bin/sh").readlink().as_posix(),"/bin/busybox")
        self.assertEqual((a/"root/usr/lib/liba.so").readlink().as_posix(),"liba.so.2")
        self.assertNotIn("/bin/busybox",(a/"residency.list").read_text())
        self.assertIn("/bin/sh\t/bin/busybox",(a/"aliases.tsv").read_text())

    def test_missing_dependency(self):
        (self.root/"usr/lib/liba.so").unlink()
        with patch.object(builder,"elf_info",side_effect=self.fake_elf):
            with self.assertRaisesRegex(ValueError,"unresolved DT_NEEDED"):
                builder.build(self.root,self.image,self.base/"A")

    def test_root_relative_link_and_escape(self):
        r = builder.Root(self.root)
        self.assertEqual(r.resolve("/bin/sh")[0],"/bin/busybox")
        (self.root/"bin/escape").symlink_to("../../outside")
        with self.assertRaisesRegex(ValueError,"escapes guest root"):
            r.resolve("/bin/escape")

    def test_link_loop_and_directory_link(self):
        (self.root/"lib/a").symlink_to("b")
        (self.root/"lib/b").symlink_to("a")
        with self.assertRaisesRegex(ValueError,"symlink loop"):
            builder.Root(self.root).resolve("/lib/a")
        (self.root/"link").symlink_to("/lib")
        with self.assertRaisesRegex(ValueError,"directory symlinks"):
            builder.Root(self.root).resolve("/link/libc.so")

    def test_elf_scope(self):
        header = """  Class: ELF32
  Data: 2's complement, little endian
  Machine: ARM
  Flags: 0x5000200, Version5 EABI, soft-float ABI
  Tag_CPU_arch: v5TE
      [Requesting program interpreter: /lib/ld-musl-arm.so.1]
  0x00000001 (NEEDED) Shared library: [libc.so]
"""
        with patch.object(builder.subprocess,"check_output",return_value=header):
            self.assertEqual(builder.elf_info(Path("fixture"))["needed"],["libc.so"])
        for altered in (header.replace("v5TE","v7"),header.replace("soft-float","hard-float"),header+"\n(RUNPATH) [/opt/lib]"):
            with patch.object(builder.subprocess,"check_output",return_value=altered):
                with self.assertRaises(ValueError):
                    builder.elf_info(Path("fixture"))

if __name__ == "__main__":
    unittest.main()

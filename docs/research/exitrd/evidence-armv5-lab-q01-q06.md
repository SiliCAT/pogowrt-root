# ARMv5 Generic Laboratory Q01–Q06 实测归档

源码 [5a344cc](https://github.com/SiliCAT/pogowrt-root/commit/5a344cc81831e54290571798be7127691aba99a4)，2026-12-11 UTC。Q01–02 [run 48729595219](https://github.com/SiliCAT/pogowrt-root/actions/runs/48729595219)，job149795395956 success。linux-6.12.71.tar.xz SHA256 143e8bc76cc41f831b51aa5e75819bed55bed41f299d35922820f1d2d2b02600 OK。GCC13.3.0 Ubuntu13.3.0-6ubuntu2~24.04，binutils2.42 (2.42-4ubuntu2.11)，gcc-arm-linux-gnueabi meta4:13.2.1-2ubuntu1。所有 fragment requested/actual 一致，modules=n、ARM_MULTI_V5=y、ARCH_VERSATILE=y、Overlay/Loop/FAT/EXT4/SquashFS XZ ARM/PCI/SCSI/PL011/cgroups等=y。

| 文件 | bytes | SHA256 |
|---|---:|---|
| zImage |4117864|7d815690bd2ac8bb1e6294a522de938b1c76982d00ff8634a1c6fd830a020405|
| versatile-pb.dtb |9080|c206bc0262f5573d19b640473b989c6b72a35b3171c70ff33add562e951cd216|
| config |未记录|96afc2f7ce47e095fe26d054569ef9274da8247e15f0fa6971aef369515291be|

kernelrelease 6.12.71-armv5lab，LE zImage，DTB v17。Artifact [16494149501](https://github.com/SiliCAT/pogowrt-root/actions/runs/48729595219/artifacts/16494149501) 4128967B ZIP SHA256 7ea024db513bdd7df7673501a7e01a11be7da6da564aab5fce175342aa73ca88，到期2027-01-10T06:40:05Z；证据 [16493519922](https://github.com/SiliCAT/pogowrt-root/actions/runs/48729595219/artifacts/16493519922) 4144887B ZIP 9a2150e19c850a58e01d822bcde1157fb379f765f26377a11f95fe729790df03。

Q03–06 [run 48730598881](https://github.com/SiliCAT/pogowrt-root/actions/runs/48730598881)，job149798714413 success，固定 kernel run48729595219 包内全部 SHA OK。QEMU8.2.2 Debian1:8.2.2+ds-0ubuntu1.20。Guest ARM926EJ-S rev5 ARMv5TEJ、armv5tejl、Versatile PB、128MiB；Memory120260K/131072K available（early boot, not runtime）。Run /init as init process，Q03_PID1_BOOTED=YES。原版 BusyBox SHA256 331291f77995d721b43bd7b295714291bd9f900b98988c89cb2b4fd21cc71bde，musl 1b0117422bd4d0aa27eee4633e11d1b682b12f10f2fd98ae0748aa332da326ee，Host/Guest 一致。musl --list libgcc_s.so.1/libc.so，Q04_ORIGINAL_BUSYBOX_EXECUTED=YES。loop-lab SHA256 6a66ca8738f28f1ffb86f02d35d9c1d961c65b04bb2b5b8f6c4ff109302ea1b4。

SCSI /dev/sda 131072 sectors 64MiB；rootfs1, dev15, proc16, sys17，FAT18 RW、SquashFS19 RO loop0 inode3 flags1、EXT420 RW loop1 inode4 flags0、overlay23 RW，均 parent1。marker 写入，Overlay/EXT4 VFS/SB RO 成功，普通卸载，两个 loop detach poll1，FAT VFS/SB RO、正常卸载，最终仅 rootfs/dev/proc/sys。Guest reboot syscall SCSI cache sync / reboot: Restarting system，QEMU_RC=0；FAT fsck RC0 3files39129/129022 clusters，EXT4 e2fsck RC0 15/4096 files1295/4096 blocks，offline marker ARMv5 QEMU platform admission marker；原 SquashFS SHA256 6e7b504e77ef2f9cf076b5b10aa36304eb9e5faa330daf98eeb7ba9b6fbe6bdf 及 cmp 一致。最终 EXT4 SHA a29bd0c7288a8c5dffb80b4c9a43115e5a27344e10eeabf5c78dd09656ebd8a8，FAT SHA 150009bb3ae12bae3a284661f6c4125659093230245cae97b5a47e4cd087ea6c。Q06_OFFLINE_INTEGRITY=YES。Artifact [16493184296](https://github.com/SiliCAT/pogowrt-root/actions/runs/48730598881/artifacts/16493184296) 25832653B ZIP SHA256 d029abb9a2a21f09319a2f0a1b75b120903c2340064b28084cdc0cfbdc92605f，到期2027-01-10T06:44:52Z。依据日志/metadata，未独立下载复算；platform workflow 已实际核对 kernel 包。

非阻断观察：ALSA backend fail，vpb_sic_write bad offset0x2c，DT cycles fixed，BusyBox 无参数 applet not found（head pipeline 掩盖前端退出；其他 applet 执行成功），虚拟 NOR flash refused suspend，Kernel memory protection not selected。不是生产内核。Q01–06 平台验收，不含 procd、双向 pivot、USB/Orion WDT；下一阶段 N05–06 原版 procd A/B。

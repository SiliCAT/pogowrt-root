# P03.07 N01–N04 原版 ARM procd 实测归档

[Run 48725911214](https://github.com/SiliCAT/pogowrt-root/actions/runs/48725911214)，commit [681a172](https://github.com/SiliCAT/pogowrt-root/commit/681a172be90194ee2a5541a7d56248b5bbfb4c7a)，2026-12-11 UTC。8 Job success；N Job 149783252189，Linux7.0.0-1018-aws x86_64。官方 image SHA256 71c27ef16c98be8dbe649b4d77b207313235a87e815e1d4cbc6af6eb3498b079、manifest SHA256 65e6c4b53b44a84837df1be890cf83a8c1526dfab0e52b10eb99b4ccf77fa7e9 均 OK。tar sysupgrade-cloudengines_pogoplugv4/{CONTROL,kernel,root}；root.squashfs SHA256 6e7b504e77ef2f9cf076b5b10aa36304eb9e5faa330daf98eeb7ba9b6fbe6bdf，superblock filesystem size3256206 bytes，XZ ARM BCJ，block262144，1114 inodes，2026-03-03。DISTRIB_RELEASE25.12.0, REVISION r32713-f919e7899d, TARGET kirkwood/generic, ARCH arm_xscale, TAINTS空。manifest procd2026.02.20~2881a59f-r1，libc1.2.5-r5，libubox20260213 2026.02.13~1aa36ee7-r1，libubus20251202 2025.12.02~3cc98db1-r1，libudebug2026.01.16~875e1a7a。installed 数据库存在未解析；未比对实机 ELF。

| Runtime | bytes | SHA256 |
|---|---:|---|
| sbin/procd |83869|8cdb52b93c4a70d138e4fd397f9e3e6a2ad8268c6257790be9c8ffd4a104f45a|
| lib/ld-musl-arm.so.1 |570047|1b0117422bd4d0aa27eee4633e11d1b682b12f10f2fd98ae0748aa332da326ee|
| lib/libubox.so.20260213 |53309|ec8494ea526a034b8b59313874ee4b2d2c2945a1ff27d16cff79bf549712a2b2|
| lib/libubus.so.20251202 |20566|7fe5b6a88c49ea5b4e7672bae637469db267cd8bf8268d7db04390a3ec908750|
| lib/libjson-c.so.5 |57382|f7d49a8d120f34e5f9fcf31e8ae5cf9d9f941683bfcd9aca2d802f1136ac0b87|
| lib/libblobmsg_json.so.20260213 |8194|3bbe9ad472216efb734431f739943e87d2cae4e410bffc808e20e86c3d28d082|
| lib/libjson_script.so.20260213 |12297|3d9836bfd822c4ed32de5d1be9d60a74de973568a56683e61e4db0ddd89e22dc|
| lib/libudebug.so |8217|5a934b0faf59260d5acdfff91692e4b1e7e4f038b0c48288032906293b8c171d|
| lib/libgcc_s.so.1 |53250|42824dbef14a7b99b1d07346e4066cabec640a89aca59b13f72f957c9525e4f1|

9物理文件867131 bytes，10路径含 libc.so -> ld-musl-arm.so.1；du -sk892KiB。ELF32 ARM LE EABI5、非明确 hard float，PT_INTERP /lib/ld-musl-arm.so.1，8 DT_NEEDED 名称均解析。QEMU user 8.2.2 Debian 1:8.2.2+ds-0ubuntu1.20，ARM926 chroot UID/GID65534，--list RC0，libc.so 与 loader 同地址0x400000。PROCD_MAIN_NOT_REQUESTED=YES；仅初始闭包，不是完整 Runtime/RSS/真实 PID1。原七 Job 日志均回归成功，既有二进制 SHA 不变，FAT RO 四次32 rw、J4 0 ro。Artifact [16491643953](https://github.com/SiliCAT/pogowrt-root/actions/runs/48725911214/artifacts/16491643953)，10158123B，tar SHA256 009d8a8cab1ecf843618f3d9ee2c0016ca830809983e984531e7f3915db9fb1a，ZIP SHA256 9299e5fd8a135f0cc8fdf903adc1c71a536e27e2167250ea4e245dc81e90494d，到期2027-01-10T06:08:57Z。依据实际日志/metadata，未独立下载复算或验证发布签名。下一阶段先 QEMU System Mode ARMv5 通用平台准入 Q01–Q06，再 N05–N08。

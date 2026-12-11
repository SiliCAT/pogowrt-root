# P03.06-D — 动态链接 RAM Residency 实测归档

[Run 48724054690](https://github.com/SiliCAT/pogowrt-root/actions/runs/48724054690)，源码 [4aea934](https://github.com/SiliCAT/pogowrt-root/commit/4aea9347c294b77682bfd1d2a64b5b3444f6311d)，2026-12-11 UTC。七 Job success。D Job149777161199，Linux7.0.0-1020-azure、GCC13.3.0。D01–06 positive/old-lib 两 case RC0；D_CASE_COMPLETE、HOST_UNCHANGED=YES。

原 PT_INTERP /lib64/ld-linux-x86-64.so.2，DT_NEEDED libc.so.6，最高 GLIBC_2.34。显式 RAM loader 成功，/proc/1/exe 指向 /exitrd/lib/ld-runtime.so，pivot 后 /lib/ld-runtime.so。应用、loader、libc 的 maps dev00:33 inode6/8/9；各 case 内地址不变。positive DSO dev00:33 inode7，调用前、pivot 后、旧根普通卸载后均返回73；PID1 不重新 exec。old-lib 在 fork 之后仅父 dlopen 旧根 DSO dev00:34 inode24；pivot 后 /oldroot/lib/libprobe.so，NO_OLDROOT_FD=YES（已检查的 FD），普通 umount -1 errno16；dlclose 后映射实际消失，普通卸载成功，PID1 不 exec。两组最终 tmpfs298/proc302，旧 overlay301 消失。FD1/2 仍为实验日志，非完全自包含硬件运行。glibc 本测试 DSO 的 dlclose 行为不可推广到 musl。

| 物理对象 | SHA256 |
|---|---|
| ELF 21896B | c8421a0d065321188d169f4aa94ec3ef920acccc31e2858f8f84fe4f8c85f543 |
| Loader | 5fc0940888e9d2e1a00e66d6b1a559c36364ee867683652e1074fa576952cc3f |
| libc | 755a371e86cc9f564ab54f66140747700fb0a103f698f659f2060f707897e09a |
| DSO 15120B | 690ed7ec4a93f5d96e3674dcc4457b9d7a892a271d893861d6e49dcd6c1d56d8 |

两组文件 du -sk 2352KiB，tmpfs 上限32MiB，非进程内存。两个 ELF 0755、未 strip。原六 Job 均回归成功，J1/J2/J3/J3B mount RC32 rw、J4 RC0 ro 再现，四个既有 C 产物 SHA256 不变。B kernel7.0.0-1018-aws，其余主要实验7.0.0-1020-azure。

[Artifact 16491356644](https://github.com/SiliCAT/pogowrt-root/actions/runs/48724054690/artifacts/16491356644)，44907B，tar.gz SHA256 d9337ea0d2e382fc98278949f9cc5f9649730f3dacd259dbce2958c6b1f8fa0c，ZIP SHA256 c81305422ab59ebcccd412b254bc32b01b2ce599a8319baf6f8bc6ffbf767bdd，2027-01-10T05:53:31Z 到期。依据日志与元数据，未独立下载重算。正式收尾 D01–06，转入原版 procd/ARMv5 musl 输入审核；未验证真实 procd、硬件 watchdog、正常 OpenWrt 服务与真实关机。

# P03 / P06 — 并行机制实测归档

[Run 48720641659](https://github.com/SiliCAT/pogowrt-root/actions/runs/48720641659)，源码 [c367157](https://github.com/SiliCAT/pogowrt-root/commit/c3671576dcc699906cf3ece36e1ce09d8c2cf723)，2026-12-11 UTC。五个 Job 均 success。依据 Job 日志和 Artifact 元数据，未独立下载重新计算。

## P03.01–05
Job 149765930936，Linux 7.0.0-1020-azure x86_64，GCC 13.3.0。positive、old-fd 两 case RC=0，CASE_RESULT=PASS，PID1_BEFORE/AFTER=1，PIVOT_CALLER_PID=11，WORKER_PIVOT_ROOT=YES，PID1_ROOT_CWD_UPDATED=YES，PID1_RAM_EXE_SAME=YES，OLDROOT_UNMOUNTED=YES，PID1_REEXECUTED=NO。负对照仅 PID1 FD3 指向 /oldroot/marker；普通 umount -1 errno16，父关闭 FD3 后普通 umount 成功。映射地址未变，设备 00:34 inode5，路径 /exitrd/bin/resident → /bin/resident；最终 tmpfs mount149 与 proc264，overlay263 消失。FD0 /dev/null、FD1/2 外部实验日志、同步 pipe（非完全 RAM 自包含）。HOST_UNCHANGED=YES。
静态 glibc ELF64 x86-64，799544 bytes，0755、未 strip，SHA256 cd3db644d49ffa26c38c76c6e464b0d4883dba6062256ae3f12a4710719589bb。
[Artifact 16490555703](https://github.com/SiliCAT/pogowrt-root/actions/runs/48720641659/artifacts/16490555703)，370582 bytes；tar.gz c1c650188f6a4554e30a3a1d68f5642ded82068b3490c0d74f82bb649f2bdaca；ZIP f81a72cce30602308b9877d277e2852c66a496c41af862e34ba0d6de0d56f92f。

## P06.01–02
Job 149765930520，Linux 7.0.0-1020-azure。tmpfs lower/upper 普通 umount 后合并根仍可读取、修改及新建文件，最终正常卸载，P06_HIDDEN_RC=0。仅验证隐藏挂载与内部引用，不是跨断电持久化。

## P06.03–05
RAM mount330 在存储之前创建；FAT331 (loop0, backing 8 0:27)，EXT4332 (loop1, backing 3 7:0)，SquashFS390 (loop2, backing 4 7:0)，OverlayFS408、proc409、sys410 起初 parent330。正向 pivot 后 overlay408 为 /，RAM330 位于 /run/initramfs；三个存储挂载 parent 仍330。反向 pivot 后 RAM330 恢复 /，overlay408 为 /sysroot，三个存储挂载回到 /storage/boot、upper、rom，均 parent330。ORIGINAL_RAM_ID_RESTORED=YES，STORAGE_SIBLING_TOPOLOGY=YES，NO_STORAGE_MOUNT_MOVE=YES，OLDROOT_UNMOUNTED=YES，三个 Loop 均 poll=1 实际解除，FAT_READONLY=YES，最终仅 RAM330/proc409/sys410。NAMESPACE_RC=0，HOST_UNCHANGED=YES，Cleanup OK。
FAT64MiB，EXT416MiB，SquashFS1159168 bytes，gzip，128KiB block，SHA256 908bb9f97723fa77e40fb9336283a22eaf76860a20c7b180c799282ea578613b 前后一致。EXT4 e2fsck RC0，16/4096 files，1296/4096 blocks；marker SHA256 48300e3d1b640691d8c5f10a9939744ba2ee39ae60a8139f58f294a57dcb5dd1。正向 pivot 后新写入的 p06-live-marker 离线 debugfs 核对成功；FAT fsck RC0，3 files，35033/129022 clusters，无 dirty bit 报告。
[Artifact 16489817773](https://github.com/SiliCAT/pogowrt-root/actions/runs/48720641659/artifacts/16489817773)，25927 bytes；tar.gz 092005caf6934f328975c39c86fc7cc5a1c87d1bb584f0cdcd512694f7999722；ZIP bc0bfab4ab0fd307b7b0e39e4c202ed6e046c77d9b514e0f8fc51ce861ac5e95。两个 Artifact 至 2027-01-10 UTC。

原 S01–06、A/B 全通过，原二进制 SHA256 不变。A kernel 7.0.0-1018-aws，其余主要实验 7.0.0-1020-azure。P06 实际为 PID1 shell 双向 pivot + exec；P03 为静态原型，无真实 procd。两者尚未联合；J01–08 后续验证。64MiB 是 RAM tmpfs 容量上限，非实测 RAM footprint。实际启动从 kernel rootfs switch_root、动态原版 procd、系统服务、硬件 watchdog、ARMv5 与故障策略尚待验证。

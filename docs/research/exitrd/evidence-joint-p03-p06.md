# J01–J08 — 联合机制与 FAT RO 五阶段实测

[Run 48722064098](https://github.com/SiliCAT/pogowrt-root/actions/runs/48722064098)，源码 [3b55546](https://github.com/SiliCAT/pogowrt-root/commit/3b555463238a47b757590324534aaba8afca5167)，2026-12-11 UTC，六 Job success。Job 149770618187，Linux 7.0.0-1020-azure x86_64，GCC13.3.0，namespace mnt:[4026532316]。FAT64MiB loop0 backing 4 0:27；EXT416MiB loop1 3 7:0；SquashFS loop2 4 7:0。

RAM mount420 在存储前创建；FAT442、EXT4443、SquashFS444、OverlayFS447、proc448、sys449 初始 parent420。正向 pivot 后 overlay447 为 /、RAM420 为 /run/initramfs；PID1 从 /run/initramfs/bin/resident-joint 执行并写入 marker。子 PID443 反向 pivot 后 RAM420 恢复为 /，overlay447 为 /sysroot；其余存储均恢复为 RAM 的兄弟挂载。PID1 root/cwd 同步更新，三次 maps 地址、exe dev00:33 inode49、heap、stack 不变。PID1_REEXECUTED=NO；PID1_WAIT worker RC0，JOINT_COMPLETE=YES。FD0/1/2 为外部实验 pipe/log，其他为同步 pipe。无 storage MS_MOVE，无 lazy/force，三个 Loop 实际解除均 poll1。最终仅 RAM420、proc448、sys449，NAMESPACE_RC=0、HOST_UNCHANGED=YES、Cleanup OK。

| FAT RO 观察 | mount RC | VFS/SB |
|---|---:|---|
| J1 两内层 Loop 绑定，overlay/upper 已 RO | 32 | rw/rw |
| J2 旧根已卸载 | 32 | rw/rw |
| J3 RO Loop 已解除 | 32 | rw/rw |
| J3B EXT4 已卸载但 RW Loop 仍绑定 | 32 | rw/rw |
| J4 RW Loop 实际解除 | 0 | ro/ro |

前四次 mount 报 mount point is busy；32 是命令退出码，不是 errno。该连续对照支持 RW backing 引用为本拓扑的直接障碍，不是所有环境的普遍充分必要条件。Overlay/EXT4 先 RO 成功不等于 FAT RO。FAT fsck RC0，3 files、35033/129022 clusters，无 dirty bit 报告；EXT4 e2fsck RC0，16/4096 files、1296/4096 blocks。marker SHA256 48300e3d1b640691d8c5f10a9939744ba2ee39ae60a8139f58f294a57dcb5dd1；新增 p06-live-marker 离线内容一致。SquashFS 1159168 bytes、gzip、128KiB block，整镜像 SHA256 2e389f9b6702d51439b12f7b3434c76796d6185e86fea88bb125df38df190152 前后一致。

pid1-joint 静态 glibc ELF64 x86-64，799640 bytes，0755，未 strip，SHA256 550fccf3e12e8aac8d4288951129aa113bafa2230f4a3c8347dc01d0c04b2411。
[Artifact 16490851553](https://github.com/SiliCAT/pogowrt-root/actions/runs/48722064098/artifacts/16490851553)，379523 bytes，tar.gz SHA256 8e676a3d508c2c88fc314dd5ed9fa7cc2d8697505be503ab4e5b17b22b347aa3，ZIP SHA256 8f5e084c8bde8e634797d31572d3be36fd2883982cf9c69d6daa28abb3bc50d0，有效至 2027-01-10 UTC；来自日志及元数据，未独立下载重算。

S01–06、A/B、P03、P06 均回归通过，原三种 C 二进制 SHA256 不变。A/P03 使用 7.0.0-1018-aws，其他主要 Job 7.0.0-1020-azure。J 组仅静态 PID1 模拟，不包含真实 watchdog、原版 procd、真实服务或 ARMv5。首选继续 P03.06-D 动态链接实验；保留原 ExitRD Supervisor 后备方案。

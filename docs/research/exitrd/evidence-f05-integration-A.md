# F05.03.07-A — 联合回归实测归档

[Run 48712454099](https://github.com/SiliCAT/pogowrt-root/actions/runs/48712454099)，2026-12-11 UTC（美国东部 2026-12-10 夜间），源码 [ed786e4](https://github.com/SiliCAT/pogowrt-root/commit/ed786e459ffd37b8d6c6dd849bd2cc4a7ee26d82)。两个独立 Job 均 success。数据来自实际 Job 日志及 Artifact 元数据，未独立下载重算。

## 原 S01–S06 回归

Job 149738878442；六组 CASE_RESULT=PASS，所有 WDT_MAX_GAP_MS=1002，HOST_UNCHANGED=YES，FAILED_CASES_OR_HOST_CHECK=0。原 supervisor-lab 22000 bytes，SHA256 d89e4b4637f84811ebb6a2cf271c37ef2f880056e7332023bdfc8df9ce36471b，与首轮一致。[Artifact 16486173052](https://github.com/SiliCAT/pogowrt-root/actions/runs/48712454099/artifacts/16486173052)，23979 bytes。

## A01–A12 联合实验

Job 149738878727，Ubuntu Runner Linux 7.0.0-1020-azure amd64，GCC 13.3.0，util-linux 2.39.3，e2fsprogs 1.47.0，fsck.fat 4.2。宿主根 /dev/sda1 ext4，Mount NS mnt:[4026531832]；实验 mnt:[4026532219]。临时镜像 /dev/shm/exitrd-integration-A.R4Y1e8，64 MiB FAT、16 MiB EXT4（4 KiB blocks）、tmpfs lower。OUTER=/dev/loop0 backing ID=4 0:27；INNER=/dev/loop1 ID=3 7:0。临时资源已清理。

| 项目 | 实测 |
|---|---|
| PID1 launcher → supervisor | 均 PID=1；PRE_EXEC_EXE=/oldroot/bin/supervisor-integrated，POST_EXEC_EXE=/bin/supervisor-integrated |
| FD3/4/5 | MOCK_ON_RAM_ROOT=YES，WDTFD_INHERITED=YES；旧根 FD4/5 均关闭 |
| SIGCHLD | IGNORE_INHERITED=YES，RESTORED=YES |
| 挂载转移 | FAT ID302、EXT4 ID303、tmpfs lower ID304 从 /oldroot 移到新根，ID 不变 |
| 旧 OverlayFS ID307 | 双层 RO；普通 umount 成功，OLDROOT_UNMOUNTED=YES |
| EXT4、RW Loop | EXT4_UNMOUNTED=YES，INNER_LOOP_DETACHED=YES，poll=1 |
| FAT | FAT_READONLY=YES；正常卸载，OUTER_LOOP_DETACHED=YES，poll=1 |
| EXT4 离线检查 | e2fsck -f -n RC=0，15/4096 files，1295/4096 blocks |
| FAT 离线检查 | fsck.vfat -v -n RC=0，2 files，32769/129022 clusters |
| 最终挂载 | RAM tmpfs ID308、proc ID384、sysfs ID393，FINAL_RAM_ONLY=YES |
| Worker | WORKER_WDTFD_CLOSED=YES、WORKER_STORAGE_COMPLETE=YES、WORKER_REAPED=YES、WORKER_EXIT_RC=0 |
| 最终动作 | RESULT=SUCCESS，MOCK_FINAL_ACTION=poweroff，NAMESPACE_RC=0 |
| 外部 | MOCK_TIMELINE_VERIFIED=YES，HOST_UNCHANGED=YES，Cleanup OK |

在线、旧根及离线 marker SHA256：48300e3d1b640691d8c5f10a9939744ba2ee39ae60a8139f58f294a57dcb5dd1。
模拟时间戳 0、1001、2001、3002 ms，WDT_PING_COUNT=4，WDT_MAX_GAP_MS=1001。主要覆盖人为 3 秒等待，实际存储操作很快，不证明长时间真实 I/O 阻塞期间的硬件喂狗能力。第一次轮询确认不等于精确 detach 延迟。

联合 Supervisor 22152 bytes（比独立原型 +152 bytes），0755，ELF64 x86-64 PIE，未 strip，仅 libc.so.6，最高 GLIBC_2.34。
二进制 SHA256 be4b94c0a94075e7c5adde65d20233ca6591327bd676fb8179ccbde19eebf75b。
tar.gz SHA256 6cb9ff150d0f0b29d0f22da8228c59e3247040e3a478c12d99fd2bc1e7fe71e8。
[Artifact 16486537583](https://github.com/SiliCAT/pogowrt-root/actions/runs/48712454099/artifacts/16486537583)，26368 bytes，ZIP SHA256 c9ca8a34fc3a9aa477ef2d1a3b4ebee8ae106db19ffdc592784133434e1a11ff，有效至 2027-01-10 UTC。

A 正式收尾。未实际验证真实 SquashFS RO Loop、物理 USB、procd 交接、真实 watchdog、其他服务或 namespace 引用、正式失败策略及 ARMv5 实机关机。B 组独立替换 lower；原 Supervisor、A、S01–S06 保留。

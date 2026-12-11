# F05.03.07-B — SquashFS 双 Loop 联合回归实测归档

[Run 48714247633](https://github.com/SiliCAT/pogowrt-root/actions/runs/48714247633)，源码 [3c3b866](https://github.com/SiliCAT/pogowrt-root/commit/3c3b866478d55f9f252a5a2afeb1e50b4609105c)，2026-12-11 UTC（美国东部 2026-12-10 夜间）。三个独立 Job 均 success。依据实际 Job 日志和 Artifact 元数据，未独立下载重算。

## B01–B12 实测

Job 149744750344，Linux 7.0.0-1020-azure x86_64，GCC 13.3.0，util-linux 2.39.3，mksquashfs 4.6.1，e2fsprogs 1.47.0，fsck.fat 4.2。mksquashfs 路径及版本采集 RC=0，无新增软件包。宿主 /dev/nvme0n1p1 ext4，mount namespace mnt:[4026531832]；实验 mnt:[4026532317]。临时目录 /dev/shm/exitrd-integration-B.M9ezqn，已清理。

| 对象 | 实测 |
|---|---|
| 外层 FAT | 64 MiB，loop0，backing ID=4 0:27 |
| EXT4 overlay.img | 16 MiB，loop1，ID=3 7:0，ro=0 |
| SquashFS lower.squashfs | 1085440 bytes，loop2，ID=4 7:0，ro=1，gzip，128 KiB block，3 files、9 directories |
| PID1 | LAUNCHER_PID=1、SUPERVISOR_PID=1；PRE_EXEC_EXE=/oldroot/bin/supervisor-integrated，POST_EXEC_EXE=/bin/supervisor-integrated |
| FD / signals | FD3 RAM mock 保留，旧根 FD4/5 关闭，SIGCHLD 恢复 |
| 挂载转移 | FAT ID430、EXT4 ID431、SquashFS ID432，从 /oldroot 移到新根，ID 不变；SquashFS 双层 RO、dev_t 匹配 |
| 旧 OverlayFS ID435 | OLDROOT_UNMOUNTED=YES，普通 umount |
| 内层 RO/RW Loop | SQUASHFS_UNMOUNTED=YES、ROM_LOOP_DETACHED=YES；EXT4_UNMOUNTED=YES、INNER_LOOP_DETACHED=YES；均 poll=1 |
| FAT | FAT_READONLY=YES，正常卸载，OUTER_LOOP_DETACHED=YES，poll=1 |
| 最终 mountinfo | tmpfs ID436、proc ID437、sysfs ID438，FINAL_RAM_ONLY=YES |
| Worker / supervisor | WORKER_STORAGE_COMPLETE=YES、WORKER_REAPED=YES、WORKER_EXIT_RC=0、RESULT=SUCCESS、MOCK_FINAL_ACTION=poweroff |
| 外部独立检查 | NAMESPACE_RC=0、MOCK_TIMELINE_VERIFIED=YES、HOST_UNCHANGED=YES、Cleanup OK |

八项新增断言均在日志出现：ROM_LOOP_READONLY、INNER_LOOP_READWRITE、SQUASHFS_MOUNTED、SQUASHFS_OLDROOT_RO、SQUASHFS_MOVED_RO、SQUASHFS_UNMOUNTED、ROM_LOOP_DETACHED、SQUASHFS_SHA256_MATCH，值均 YES。

SquashFS 前后整文件 SHA256 cb2e83117820eabd213dcfc752c6eb4986c3b2263f9bab8c3b02441e88807ae4。EXT4 marker 在线、旧根及离线 SHA256 48300e3d1b640691d8c5f10a9939744ba2ee39ae60a8139f58f294a57dcb5dd1（与 A 相同）。e2fsck -f -n RC=0，15/4096 files、1295/4096 blocks。FAT fsck -v -n RC=0，3 files、34889/129022 clusters，无 dirty bit 报告。SquashFS 哈希一致仅说明镜像字节未改变，不是完整文件系统扫描。

模拟 keepalive 实际时间戳 0、1001、2002、3003 ms，4 次，最大间隔 1001ms。主要覆盖人为 3 秒等待，不能视为长时间真实 I/O 阻塞或硬件喂狗的保证。poll=1 仅说明首次检查时已解除，不是精确时延测量。

## A 与 S01–S06 回归

A Job 149744750653：相同报告内核 7.0.0-1020-azure，A01–A12 完成，FAT/EXT4 RC=0，marker SHA256 一致，4 次 mock ping，最大间隔 1002 ms。A/B 的 Supervisor 产物相同：22152 bytes、0755、ELF64 PIE、未 strip、仅 libc.so.6、最高 GLIBC_2.34；SHA256 be4b94c0a94075e7c5adde65d20233ca6591327bd676fb8179ccbde19eebf75b，与上轮 A 一致。

S Job 149744750698：S01–S06 全 PASS，19 次 mock ping，各 case 最大间隔 1001 ms，HOST_UNCHANGED=YES，FAILED_CASES_OR_HOST_CHECK=0。supervisor-lab 22000 bytes，SHA256 d89e4b4637f84811ebb6a2cf271c37ef2f880056e7332023bdfc8df9ce36471b，连续三轮相同。

## 交付指纹

| 对象 | Artifact ID | 字节数 | tar.gz SHA256 | ZIP SHA256 |
|---|---:|---:|---|---|
| S | 16487630697 | 26659 | 1ff824c0e90013495e6c8ebded715ed8908f003392486adeb370c51b76184719 | 3f7c3068db72a2b2bcfb5377e49e6aa6d84595f5800c0a98ce9c718e21fb395a |
| A | 16487427489 | 28830 | b952957a99c4bda916ea8aa4abba7541458bc35377acdf337d193a6feabd9eb0 | 0755017064ac7d8f426614496aa4a164e5b2ffd1029c866c1fc87c15b29ab2aa |
| B | 16487915088 | 28878 | 89540fb1e5308f23d3c3acbbc2046b03f059abb2000d92d6bd132147716c90fc | eafc981ec16458ab7873620e9910294186051a8da6590c293d54996bd2f783b8 |

[B Artifact](https://github.com/SiliCAT/pogowrt-root/actions/runs/48714247633/artifacts/16487915088)，有效至 2027-01-10 UTC。F05.03 正式收尾；正式 procd、ARMv5、真实 watchdog、物理 USB、真实服务及其他 namespace 引用、故障策略仍待验证。

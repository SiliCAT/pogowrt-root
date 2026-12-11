# F05.03.01–06 — 首轮 GitHub Actions 实测归档

运行时间：2026-12-11 04:05:52–04:06:23 UTC（美国东部 2026-12-10 23:05–23:06）。[Run 48710649372](https://github.com/SiliCAT/pogowrt-root/actions/runs/48710649372)，Job 149732809947，源码 [84e8fd4](https://github.com/SiliCAT/pogowrt-root/commit/84e8fd47d3775df4fb6c8d08453ec0db89ff63c6)。R01–R05 全部完成，工作流结论 success。以下为 Job 日志整理，并非独立下载 Artifact 后重算。

Runner Ubuntu 24.04.5 LTS，Linux 7.0.0-1018-aws x86_64，GCC 13.3.0，util-linux 2.39.3，内存 15701 MiB，available 14820 MiB，/tmp 所在 ext4 剩余 88 GiB。sudo -n true RC=0，cc、unshare、pivot_root、losetup、FAT/EXT4 工具存在；loop-control 与 loop0–7 可见，vfat/ext4/squashfs/overlay 注册。Mount/PID namespace 已主动验证；底层存储及 pivot_root 尚未在此 Runner 执行。

| Case | Worker | Supervisor RC | 模拟动作 | 实际 mock 时间戳 ms | 最大间隔 ms |
|---|---|---:|---|---|---:|
| S01 | RC=0 | 0 | reboot | 0,1001,2002 | 1001 |
| S02 | RC=0 | 0 | halt | 0,1001,2002 | 1001 |
| S03 | RC=0 | 0 | poweroff | 0,1002,2003 | 1002 |
| S04 | RC=7 | 20 | NONE | 0,1001,2003 | 1002 |
| S05 | timeout, signal 9 | 21 | NONE | 0,1001,2002,3004 | 1002 |
| S06 | signal 9 | 20 | NONE | 1,1002,2003 | 1001 |

所有 case 均 CASE_RESULT=PASS，LAUNCHER_PID=1、SUPERVISOR_PID=1、WDTFD_INHERITED=YES、FD4/5_CLOSED_AFTER_EXEC=YES、SIGCHLD_IGNORE_INHERITED=YES、SIGCHLD_RESTORED=YES、WORKER_WDTFD_CLOSED=YES、WORKER_REAPED=YES。HOST_UNCHANGED=YES，FAILED_CASES_OR_HOST_CHECK=0。19 次模拟 ping，最大间隔 1002ms，仅本轮观察，不是硬件实时保证。S05 模拟 pause，不是 D 状态。实验 PID1 可以退出，正式系统不可。

产物 ELF64 x86-64 PIE，22000 bytes、0755、not stripped；仅 libc.so.6，interpreter /lib64/ld-linux-x86-64.so.2，最高 GLIBC_2.34。SHA256 d89e4b4637f84811ebb6a2cf271c37ef2f880056e7332023bdfc8df9ce36471b。
tar.gz SHA256 ec44d0728a2b7c609887aaf3b159b6de14d5f2bdd777c1327b9944040c6a8117。
[Artifact 16485915484](https://github.com/SiliCAT/pogowrt-root/actions/runs/48710649372/artifacts/16485915484)，18281 bytes，ZIP SHA256 dc77aa58dcb57a4b4095256fd0cfc20b6583cfc2cbf64305adfba35a804676bd，有效至 2027-01-10 UTC。未独立下载复核，也未在 Sandbox01 执行该二进制。

后续 F05.03.07-A 联合 F04 tmpfs lower；B 独立替换为 SquashFS RO Loop。原 S01–S06 底本继续冻结。

## F05.02 补充（此前实机与 Linux 6.12.71 源码）

sysfs watchdog0 仅 dev/device/subsystem/uevent；/proc/config.gz 不可用；watchdog handle_boot_enabled=Y、open_timeout=0、stop_on_reboot=-1；FD3 flags 02400001、mnt_id 22、ino24 保持。Linux stable v6.12.71 [orion_wdt.c](https://github.com/gregkh/linux/blob/v6.12.71/drivers/watchdog/orion_wdt.c) 注册 MAGICCLOSE、get_timeleft、stop 和 platform .shutdown；nowayout、heartbeat 模块参数权限 0；日志 Initial timeout 25 sec 无 nowayout 后缀，若目标驱动未改变该日志逻辑，支持初始化 nowayout=false 的推断。不能当作实机直接读取。[watchdog_core.c](https://github.com/gregkh/linux/blob/v6.12.71/drivers/watchdog/watchdog_core.c) stop_on_reboot=-1 不覆盖驱动；[watchdog_dev.c](https://github.com/gregkh/linux/blob/v6.12.71/drivers/watchdog/watchdog_dev.c) sysfs 属性受 CONFIG_WATCHDOG_SYSFS 控制，open_timeout 是启动首次用户空间接管等待期限。候选策略保留 WDTFD、持续喂狗直至内核正常停机回调；未实机验证，未读取真实 timeout 或 timeleft，未打开或停止硬件 watchdog。

# P03.08.01–05 — PogoPlug V4 Watchdog 与原 Layout 实机基线

日期：2026-12-11；独立 USB 实验机，非生产机。根据用户提供的串口采集、观测程序输出及 GitHub 构建记录整理；不包含完整原始串口日志。冻结的是已取得的正常运行及正常 reboot 基线，不是完整 ExitRD 验收。

## 1. 固定输入

- PogoPlug V4 / Feroceon ARMv5TE / 128 MiB；U-Boot 2017.07-tld-1；Linux 6.12.71，OpenWrt 25.12.0 r32713-f919e7899d。
- 固件来源 [48757046846](https://github.com/SiliCAT/pogowrt-root/actions/runs/48757046846)，rootfs 组装 [48826882184](https://github.com/SiliCAT/pogowrt-root/actions/runs/48826882184)，两者项目提交 6cb642edc9c16acf5101f0d5a451b0a323481a85。实机版本和启动日志相符；未独立核验设备上固件文件 SHA256。
- 原 Layout single-fat-loop/init v0.1，Git blob 42c3349ab9b22f36d1343cc7d4687f76d4aaf35e，本地与仓库 MD5 2cbf5e034475258f3c246da8d9369a66。USB 2.0 BOT，BOOT FAT /dev/sda1，loop0 RO SquashFS，loop1 RW EXT4 overlay.img，合并 OverlayFS；无 ExitRD。
- U-Boot 从 USB 导入 uEnv.txt，MMC 不可用时回退 USB，pogowrt.boot=usb。MMC 正常启动及 USB3/UAS 尚未验证。
- 观测工具源码提交 [7c75fbb](https://github.com/SiliCAT/pogowrt-root/commit/7c75fbb0bdd65734196f493b80c52732e528a0eb)，构建 [48836325431](https://github.com/SiliCAT/pogowrt-root/actions/runs/48836325431)，job150163972985 success；[artifact16550388448](https://github.com/SiliCAT/pogowrt-root/actions/runs/48836325431/artifacts/16550388448)。ELF32 ARM EABI5 v5TE static，484432 bytes，SHA256 e1104248bf5febc5b0c8752f6c1852da625ea655250589f212cd3b520734f0fc，实机 sha256sum -c OK。

## 2. P03.08.01–03

Orion WDT 初始 timeout 25s；构建 CONFIG_WATCHDOG=y、CONFIG_ORION_WATCHDOG=y、CONFIG_WATCHDOG_NOWAYOUT=n、CONFIG_WATCHDOG_SYSFS=n。/proc/config.gz 不可用。handle_boot_enabled=Y、open_timeout=0、stop_on_reboot=-1（参数不覆盖驱动默认行为）。ubus system watchdog 空对象查询返回 running/30/5/magicclose false。

PID1 /sbin/procd，root/cwd /；FD3 -> /watchdog，flags 02400001（octal，CLOEXEC/LARGEFILE/WRONLY），mnt_id22，fsdev20（十进制），ino24，rdev10:130。当前 /dev tmpfs ID23 fsdev21，watchdog node inode30，同 rdev10:130；watchdog0 rdev252:0。Console FD0/1/2 指向 ID23 inode37 rdev5:1。ID22 不在当前 mountinfo；与原版 procd initd/early、preinit WDTFD 继承、plug/coldplug 的 MNT_DETACH 后新建 /dev 机制吻合。不是 ExitRD 主动实施 lazy umount，也不能仅凭快照证明旧挂载生命周期的每一个事件。两轮采样和 rdev 扫描只发现 PID1 FD3；LVM preinit 曾报告继承 FD3，正式运行未见持续继承。另有内核 watchdogd 线程。

PID1 FD7 -> /tmp/shm/udebug.BDccCK (deleted)，mnt_id24 ino23；同 inode 两段 rwxs 映射 84+64=148 KiB（映射长度，不等于 RSS）。完整环境须保留或独立验证 /tmp 迁移及 udebug 引用；不能照搬 N08 最小实验的 /tmp bind 卸载。当前 /dev/pts、sysfs 下 cgroup2/debugfs/bpf 与 ujail/ntpd 等实际服务也须纳入研究。

## 3. P03.08.04

tracefs 路径、debugfs/tracing 和 __tracepoint_watchdog_ping 未观察到；kallsyms 有 watchdog_ping、__watchdog_ping、orion_wdt_ping、orion_wdt_get_timeleft、orion_wdt_shutdown。现有可用观测路线为 pidfd_open(1) + pidfd_getfd(3)，每次采样复制同一打开文件描述并核对身份，GET ioctl 后释放自身引用；无设备 reopen、无 SET、无主动喂狗、无 ptrace attach。不得与关机或 watchdog 配置变更并发。

实机 GETSUPPORT Orion Watchdog options=0x00008180 firmware=0（SETTIMEOUT、MAGICCLOSE、KEEPALIVEPING）；GETTIMEOUT=25s；16 次 GETTIMELEFT 如下：

|sample|monotonic seconds|timeleft seconds|
|---:|---:|---:|
|0|1977.920|20|
|1|1978.920|24|
|2|1979.920|23|
|3|1980.920|22|
|4|1981.921|21|
|5|1982.921|20|
|6|1983.921|24|
|7|1984.921|23|
|8|1985.922|22|
|9|1986.922|21|
|10|1987.922|20|
|11|1988.922|24|
|12|1989.923|23|
|13|1990.923|22|
|14|1991.923|21|
|15|1992.923|20|

注：上表时间戳以原始输出为准，具体为 1977.920、1978.920、1979.920、1980.920、1981.921、1982.921、1983.921、1984.921、1985.922、1986.922、1987.922、1988.922、1989.922、1990.923、1991.923、1992.923。三次重载后采样间隔 5.001s / 5.001s。程序 RC0，前后 ubus 状态及 FD3 身份相同。秒级采样不能直接识别每次重载调用者或证明关机期间喂狗。

确认用户态报告30s与内核实际25s不一致；固定源码中 procd watchdog_init 忽略 SETTIMEOUT 返回值，Orion max_timeout 由计数器/时钟确定，Watchdog Core 拒绝超界值。结合167MHz 时钟和初始25s，30s 请求被拒绝是强支持的解释，未直接捕获 ioctl 返回码。理论常规阻塞裕量约20s（25-5），不是安全保证、不是 K 脚本或全部关机总时限；另考虑抖动、同步 I/O、原生 K run_timeout15s/cancel_timeout10s。暂不补丁、不更改 Watchdog 配置。

## 4. P03.08.05

普通 reboot，观测器已经退出，网络物理断开；持久化 IP 172.16.16.183/24，UCI 无 pending changes，避免与生产 LIO 172.16.16.1 冲突。K90umount -> ../init.d/umount，v0.1 Layout wrapper。

- 2218.063672 网络停止首个可见时间戳。
- root 转 RO RC0，2219.774641 EXT4 loop1 remount RO，RC0；verify root/upper RO，FAT 仍 RW。
- 原版通用卸载：tmpfs busy / can't remount tmpfs read-only / can't remount /dev/sda1 read-only；mountinfo 与 sysfs backing_file 不再可读，两个 Loop 解除均未证实；返回码1，增强失败标记0。
- 2222.988810 SCSI cache sync；2222.995026 reboot: Restarting system；可见窗口4.931354s，不是完整 reboot 调用时长。随后 U-Boot、USB 加载和 OpenWrt 串口登录成功，未见异常 watchdog reset；没有直接跟踪每次喂狗或 Orion shutdown callback。
- 重启后 FAT 再报 Volume was not properly unmounted。首次启动前即有警告，不能断言本轮新损坏，也无离线 fsck；与 N08 RW Loop 对照一致但实机未证明唯一原因。
- 重启后 IP 172.16.16.183/24 保持，ubus running/30/5/false，FD3 path/flags/mnt_id/inode 数字同前（不同启动周期不能据此视为同一内核对象）。

## 5. 后续工程化准入

P03.08.01–04 观测完成，05 正常 reboot 对照完成；06–08 待 ExitRD 联合试验。保留原 Layout A，不在原 Layout 上修补关机。下一步 F07.01 先研究全量原生 init -> preinit -> procd 的启动闭包：N08 stage2 直接显式 loader 启动 procd，使用 -R/-I 精简实验服务队列，不能直接用于真实 OpenWrt。读取实机 /sbin/init/procd、loader 链接、库及原生 K 队列，记录实际映射来源；比较 RAM loader wrapper 与 RAM 文件 bind/move 候选，先验证原版 preinit 与 WDTFD 传递、进程身份、服务启动及完整 ELF maps，不提前实施反向切根。研究 /tmp udebug、/dev/pts、proc/sys 子挂载、其他 mount namespace、ubusd 无 respawn 的真实约束，K90 协同与失败后仍可能继续原生 reboot 的问题。独立实验 Layout 候选名 single-fat-loop-exitrd，尚未创建。先 QEMU 回归，再部署物理机；FAT/EXT4 离线检查及 clean baseline 在正式 F07 存储对照前完成，不在已挂载源设备上修复。无 procd/内核补丁优先，不预判异常策略、独立 feeder 或停狗方案。

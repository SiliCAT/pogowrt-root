# F06.01 — 物理 Watchdog 专项：既有机制与必要性审计

日期：2026-12-12。前置 F05.10.01–05 与 F05.09.03 已收尾。此处为源码和既有实测证据审核，不是新增实机测试。保持无补丁、原生机制优先，不预设独立 feeder、停止 watchdog、修改 timeout、额外常驻进程或绕过原生关机的必要性。

## 1. 已有实机证据

依据 [P03.08 实机基线](evidence-p03-08-physical-watchdog.md)：独立 PogoPlug V4 USB2 BOT 实验机，Linux 6.12.71 / OpenWrt 25.12.0，旧 single-fat-loop。CONFIG_ORION_WATCHDOG=y、NOWAYOUT=n、WATCHDOG_SYSFS=n。PID1 FD3 指向已脱离可见挂载树的旧字符设备节点，rdev10:130；当前 /dev 节点不同 inode，同 rdev。仅 PID1 持有的结论限当时扫描。既有 observer 通过 pidfd_getfd 复制打开文件描述，GETSUPPORT/GETTIMEOUT/GETTIMELEFT，采样后立即关闭副本，不 reopen 不 SET 不喂狗。16次采样：实际 timeout25s、剩余约20–24s、约5s重载；ubus 显示30/5/magicclose false。软件报告与内核实际 timeout 不等。未验证关机喂狗连续性、停狗安全性或当前实验机是否仍同一配置。旧 Layout 正常 reboot 可见约4.93s、未见异常重启，但 FAT 不干净且未证明全部 Loop 解除。非新版 ExitRD 证据。

## 2. 源码分析

- 正式 transaction.c 仍让原生 procd 保持 PID1，执行外部 K 脚本（跳过 K90umount）、通过 ubus 收敛服务、迁移挂载、反向切根和 release_layout；存储释放成功后才 kill(1,SIGTERM)。没有 watchdog FD 主动关闭、重新打开、独立 feeder 或修改 timeout 的业务。现有 PID1 maps/console 连续性验收不是 watchdog 连续性验收。exit-services.h 的 run_script 同步 waitpid 发生在控制器而非 PID1；这不等于 PID1 必然阻塞相同时间，也不证明其 uloop 永远可调度。120/180秒预算是部分业务的检查条件，不是内核阻塞 I/O 的强制超时。
- 固定上游 procd 2881a59f304326cf0a71c849738d052ba317b4cb 的 watchdog.c：由 uloop 定时回调 write X；已有 FD 时不重新 open，支持 WDTFD；默认30秒/5秒；SETTIMEOUT 返回值未在初始化调用处检查；软件 timeout 不必等于硬件。state.c 的 STATE_SHUTDOWN 执行 shutdown 脚本和 sync，STATE_HALT 同步 kill/sync/sleep/perform_halt；最终段并非正常事件循环，不能假设定时回调继续执行。来源 https://github.com/openwrt/procd/blob/2881a59f304326cf0a71c849738d052ba317b4cb/watchdog.c 与同提交 state.c。未逐项核对 OpenWrt 打包补丁及实际二进制，仍须完成。
- Linux 上游 v6.12 orion_wdt.c：max_timeout 根据计数器和时钟计算，驱动 shutdown 回调调用 orion_wdt_stop；见 https://github.com/torvalds/linux/blob/v6.12/drivers/watchdog/orion_wdt.c 。精确 v6.12.71 文件本次未成功取得，未审全部 OpenWrt 内核补丁，不能将 v6.12 源码推断当作目标机回调实测。驱动 shutdown 回调即便存在，也不能保护进入该回调之前的超时窗口。
- [F03b B01](evidence-f03b-regression.md) 在无真实 Orion WDT 的 QEMU 中，限速写入负载 fdatasync 26.948s，converge/commit32.232s；控制器耗时大于25秒不等于 PID1 停喂超过25秒。正常 F05.10.05 内部计时15.266s 同样不构成安全裕量证明。关键是最长实际未喂狗间隔，而不是事务总耗时。25-5≈20秒仅是理想无抖动的估算剩余预算。

## 3. 分阶段最小研究计划

F06.01 当前源码与历史证据审计完成（精确目标补丁与物理输入核验未闭环）。F06.02 首先在独立实验机仍运行旧 Layout 且稳定时，复用已验收 observer（Artifact16550388448，程序 SHA256 e1104248bf5febc5b0c8752f6c1852da625ea655250589f212cd3b520734f0fc）。先确认 uname、版本、PID1 exe、FD3 identity、ubus 当前状态和实际内核 timeout，采样退出后核对 FD。现有工具仅限稳定运行，不得与 shutdown 或 watchdog 配置变化并发，不自动在后台运行。若观察失败就记录真实错误，不 reopen 设备。先独立审核实际 kernel/early initramfs 的 module closure、BusyBox applets 与节点；旧实机基线不足以准入新 ExitRD。

F06.03 设计可观察性：区分正常事件循环、服务收敛与慢 I/O、反向切根和存储释放、最终原生请求之后、失败维护五个窗口。优先核对是否有只读内核 trace 能直接观察 ping；此前实机未观察到 tracefs/watchdog tracepoint，不预设可用。若缺失，另行设计仅实验构建的短时 GETTIMELEFT/FD 身份检查点及串口单调时间观察，不把既有15秒 observer 塞进事务、不让观察进程阻塞残余任务归零、不长期持有额外 watchdog FD。离散样本仅能提供部分证据，不能证明完整最大间隔。物理运行入口、恢复介质与离线 clean baseline 必须独立批准和验收后才执行 ExitRD 实机测试。

F06.04 正常路径先尝试保持原生 procd 喂狗的设计，不人为超时、不断喂、不禁用 watchdog；物理存储慢 I/O 对照和失败维护只在明确风险、隔离介质、有串口及恢复能力并单独批准后进行。若已有机制足够，保持零新增运行机制；若实测不足，先定位停止喂狗的阶段及原因，再评估最小必要策略及其对 watchdog 原本故障检测职责的影响。不可把独立喂狗进程无限维持失败系统作为默认结论。不得将仅在 QEMU 中验证过的 maintenance 无限等待当作真实硬件保证。

F07 物理完整生命周期、离线 FAT/EXT4 一致性和重复启动另行验收。当前不修改源码、不解除 QEMU guard、不改变 kernel/procd/sd-init、不改生产机、不合并 main。后续物理步骤待实际实验机和精确介质输入确认。旧共享 exit-release.h 等历史工作流依赖、长期 Artifact 保存仍待独立工程处理。

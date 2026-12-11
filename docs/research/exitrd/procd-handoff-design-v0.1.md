# F05.04 — procd Handoff 设计契约 v0.1（候选）

范围：F05.04.01–02 精确源码审核，F05.04.03–05 候选设计及待验证约束。尚未编写补丁、未编译、未实机执行；不修改现有 init、工作流或正式 procd。基线 pogowrt-root 3c3b866。

## 1. 固定源码与构建边界

procd 2881a59f304326cf0a71c849738d052ba317b4cb（2026-02-20，release 1）。运行软件包显示 2026.02.20~2881a59f-r1。分别核查实机 base-files 所对应的 OpenWrt f919e7899d 与本仓库 build.yml 固定的 v25.12.0/4da53efc2fe744601e6189492dbd06b8930d72b8，两者 package/system/procd/Makefile 均指向相同 procd 提交、日期、release 及 PKG_MIRROR_HASH 123c54964fd8048931002bd74181335dfcbff8ed949af2055e367e03180fe287，目录仅 Makefile、files，无该目录独立 patches 子目录；不等于已重建或核对实机 ELF。
[实机配方](https://github.com/openwrt/openwrt/blob/f919e7899d/package/system/procd/Makefile)；[构建配方](https://github.com/openwrt/openwrt/blob/4da53efc2fe744601e6189492dbd06b8930d72b8/package/system/procd/Makefile)。

[build.yml](../../../../.github/workflows/build.yml) 当前从固定源码完整构建并导出 ImageBuilder；[build-rootfs.yml](../../../../.github/workflows/build-rootfs.yml) 使用 ImageBuilder 组装，不能直接重新编译 procd 源码。后续优先研究独立匹配版本的 OpenWrt SDK 或源码包构建，匹配 target-arm_xscale_musl_eabi/kirkwood/generic、库版本和包架构，不能仅用 Debian armhf（ARMv7 hard-float）替代。SDK 是否可取得、ABI/依赖和构建输入仍待审核。正式 workflow 保持冻结。

## 2. 原生关机时序与限制

固定源码链接：
- [state.c](https://github.com/openwrt/procd/blob/2881a59f304326cf0a71c849738d052ba317b4cb/state.c)：procd_shutdown 保存 reboot_event；STATE_SHUTDOWN 先 set_console、调度 shutdown 队列，再同步 sync；STATE_HALT 设 SIGCHLD=SIG_IGN，kill(-1,SIGTERM)、sync、sleep(1)，kill(-1,SIGKILL)、sync、sleep(1)，非 DISABLE_INIT 执行 perform_halt。物理机 perform_halt 额外 sleep(1)，vfork 子进程调用 reboot(reboot_event)，PID1 循环等待；容器分支不同。此模式是正式最终动作的参考，不可直接让 PID1 在 syscall 返回后退出。
- [inittab.c](https://github.com/openwrt/procd/blob/2881a59f304326cf0a71c849738d052ba317b4cb/inittab.c) 与 [rcS.c](https://github.com/openwrt/procd/blob/2881a59f304326cf0a71c849738d052ba317b4cb/rcS.c)：rcS 单任务串行队列；shutdown/stop run_timeout 15000ms、cancel_timeout 10000ms。q_initd_complete 释放记录，rcdone 直接 procd_state_next；未检查关机脚本业务完成状态作为门禁。没有脚本时也可能直接 rcdone。
- [watchdog.c](https://github.com/openwrt/procd/blob/2881a59f304326cf0a71c849738d052ba317b4cb/watchdog.c)、[procd.c](https://github.com/openwrt/procd/blob/2881a59f304326cf0a71c849738d052ba317b4cb/procd.c)：watchdog_timeout_cb 调用 watchdog_ping(write X)，再次注册 uloop_timeout，主线程 uloop_run。STATE_SHUTDOWN/STATE_HALT 的同步 sync 和 sleep 可阻塞事件循环，实际最坏时间未测。仅在 exec 前 ping 一次不能保证整个窗口安全。
- [signal.c](https://github.com/openwrt/procd/blob/2881a59f304326cf0a71c849738d052ba317b4cb/signal.c)：SIGTERM/SIGINT→RB_AUTOBOOT，SIGUSR1→RB_HALT_SYSTEM，SIGUSR2/SIGPWR→RB_POWER_OFF，SIGPIPE=SIG_IGN。不可遗漏 exec 后继承的 SIGPIPE、SIGCHLD 和 signal mask。被捕获的信号与被忽略的信号跨 exec 行为不同。
- [sysupgrade.c](https://github.com/openwrt/procd/blob/2881a59f304326cf0a71c849738d052ba317b4cb/sysupgrade.c)：chroot、WDTFD、清除 FD_CLOEXEC、exec；失败路径含重置 chroot。继承交接思想，不复用升级接口或直接照搬失败恢复；watchdog_set_cloexec 返回 void、不报告 fcntl 错误，新的接口须核对实际结果。

## 3. K90umount 冲突

[原生 umount](https://github.com/openwrt/openwrt/blob/f919e7899d/package/base-files/files/etc/init.d/umount) STOP=90；stop() 仅 sync + /bin/umount -a -d -r。
[冻结 Layout wrapper](https://github.com/SiliCAT/pogowrt-root/blob/3c3b866478d55f9f252a5a2afeb1e50b4609105c/layouts/single-fat-loop/init#L341-L458) 先核对设备和挂载，sync，OverlayFS RO、upper RO，最终 sync；无论增强是否失败仍调用 /rom/etc/init.d/umount shutdown。原生全局卸载可能使 proc/sys/dev、RAM 入口与待转移挂载提前消失。F01 实机原始失败后 mountinfo 不可读。

候选：仅当 patched procd 与本次启动的 ExitRD 互相确认、RAM 入口已核验并接受关机计划时，K90 进入 defer 分支，保留必要挂载，明确记录 DEFERRED；不要把 K90 RC 当成授权。其他 K 脚本仍正常运行；真实服务是否彻底退出由交接后核验。未启用或在 defer 前预检失败，保持原有 wrapper 行为；不能因静态配置文件或上次残留 marker 单独跳过原生卸载。defer 后的失败必须有专门策略，不可静默退回成功路径。

## 4. 两种候选交接位置

Late：STATE_HALT 内原生两轮 kill/sync/sleep 后、perform_halt 前 exec。优点补丁小，保留原生进程清理；缺点同步窗口仍不受独立喂狗保护，且所有预启动 feeder 都可能被 kill(-1) 杀掉。只增加一次 ping 或增大 timeout 均不能证明无风险。

Early：通常在 rcS 队列结束进入 STATE_HALT 时、首轮 kill 前完成 exec；只有启用且通过预检的路径，才把 STATE_SHUTDOWN 的同步 sync 延后/异步化（不删除必要同步）。原生 K 脚本不变，K90 明确 defer；Supervisor 接管最终 TERM/KILL、sync、进程确认、存储 Worker 与停机。优点最终清理可在独立喂狗控制下运行；代价是改变启用分支的状态机职责，需新增进程清理对照及异常策略。即使如此，控制台、K 脚本、exec、日志等阻塞和整个内核停顿仍可能影响 watchdog。

推荐先研究 Early 作为候选，不将其当作已批准的补丁；Late 作为最小改动对照。真正补丁应尽量只处理启用状态、交接及原生回退边界，不将 FAT/Loop 业务内置于 procd。

## 5. 接口契约候选

- 启用/预检：默认禁用。由本次启动的 Layout 建立独立 tmpfs RAM root（候选路径 /tmp/exitrd，实际路径待验收），固定入口与版本，校验 mount ID、文件类型/所有权/权限、可信构建及可执行依赖，拒绝意外符号链接与路径覆盖；确认根和存储身份。需与 K90 的 defer 协议双向协调，单 marker 不足。正式激活机制待原型验证。
- exec 边界：优先研究静态链接 RAM bootstrap，从旧根直接 exec RAM 程序，再由 bootstrap 执行 pivot_root、chdir("/")、必要的重新 exec；在 procd 内不做不可逆 root 切换，以便 exec 失败仍在原根。动态 ELF 的 PT_INTERP 若仍从旧根解析，不能假定仅因 ELF 位于 RAM 就独立；备用路径为显式 RAM loader 或在已控制的新根重 exec，须独立验证实际 maps。静态 bootstrap 是候选，ARMv5 体积与 ABI 未实测。
- 最终事件：由 procd 传递 RB_AUTOBOOT/RB_HALT_SYSTEM/RB_POWER_OFF 对应的严格枚举，不从用户可改写的 shell 文本或默认 reboot 猜测。
- FD：保留必要控制台 0/1/2 和原生 WDTFD（实际数字，不假定 3）；确认 console 来源与旧根引用，必要时在 RAM 中重建；其余按白名单/CLOEXEC 处理，exec 失败之前避免不可恢复关闭 procd 关键 FD。实际 fcntl 返回和状态需要核验。真实 watchdog 只承接已打开的字符设备 FD，禁止把 mock 的 RAM st_dev 断言套用到真实 FD。无 watchdog、已停止、失效 FD 均需有显式分支。
- 信号：恢复必要 SIGCHLD、SIGPIPE 与 mask；定义 PID1 对外信号、重复关机事件及子进程回收策略。worker 不持有 watchdog，检查所有子孙进程/其他 namespace 引用，不限于直接 child。
- 最终清理：Supervisor 先负责原生等价的进程停止语义，再让独立 worker 执行同步及 Layout 收尾。不得让全局 kill(-1) 杀掉已启动的 worker 或独立 feeder；需验证 TERM/KILL、孤儿回收、阻塞 sync 边界及进程身份。将可能阻塞的存储工作放在可监控子进程，PID1 非阻塞等待并按单调时钟 keepalive。真实 watchdog 使用 write X 或确认支持的 ioctl；继承实际 FD 后立即 ping，读取允许的 GETTIMEOUT/GETSUPPORT，不重新打开或无故调整 timeout。正常停机参考内核 orion_wdt shutdown 回调，真实硬件待验收。
- 失败阶段：未激活/未 defer 时沿原生路径；defer 后 exec 失败仍在原根但服务可能已停止，明确记录并进入专门故障策略（尚待设计），不能无声进入 perform_halt。pivot 后禁止假装可恢复正常 procd；保持 PID1、持续喂狗、记录失败阶段、避免继续不安全的卸载、明确恢复/人工干预路径。D 状态无法靠 SIGKILL 保证终止；无限期喂狗与主动 watchdog reset 的选择需单独批准，不在此预设。最终停机 syscall 失败也不得退出 PID1。实验退出码不等同于生产故障策略。

## 6. 下一组独立主动实验（F05.04.03–05 的验收）

H01 默认禁用、未准备、准备不完整：原生路径和 K90 不变；无真实 reboot。
H02 准备/defer 契约：匹配本次启动身份、过期/错误 marker/缺失入口/错误 ABI 等，不以 K90 RC 当作交接完成。
H03 Late/Early 单变量对照：模拟阻塞 sync、rcS 队列及 TERM/KILL；记录 watchdog mock 时间轴；不在真实主机运行全局信号或 reboot。
H04 静态 bootstrap exec 前/后、pivot/exec 后实际 maps、FD、cwd/root 与普通 umount 证据；错误 ELF/exec 故障在旧根，验证已改 FD 状态可恢复。
H05 信号与 FD：非 3 watchdog FD、无 watchdog、无效 FD、SIGCHLD/SIGPIPE、mask、worker 子孙回收；模拟 keepalive 错误。
H06 defer 后 exec 失败、pivot 后 worker 失败、超时、未回收进程、最终动作失败；无伪成功。生产 PID1 故障策略待确定，实验只模拟。
H07 交接前/后 mock ping 时序及异常间隔；明确无法模拟真实 D 状态/硬件超时。
H08 再跑冻结的 S01–S06、A/B；确保新增研究不修改现有底本。

F05.04.06 最小 C 补丁与 F05.04.07 独立构建、未启用路径回归，待 H 组收敛。F06/F07 仍需独立 ARMv5/硬件实验。研究断言是独立主动测试，不把构建观察报告变成门禁（AGENTS.md）。

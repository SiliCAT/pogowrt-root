# W02 — 通用原生退出动作（当前主线）

日期：2026-12-12。W01 已移入[慢速研究通道](w01-qemu-watchdog-backlog.md)，保留 OPEN。第一轮 W02.01–05a 研究证据已归档；当前推进 W02.06 原生命令入口，canonical 工程收敛待后续。F06.02 物理交付物、当前实机保持冻结，不触发退出。

## W02.01 — 原生契约

固定上游 procd 2881a59f304326cf0a71c849738d052ba317b4cb 的 [signal.c](https://github.com/openwrt/procd/blob/2881a59f304326cf0a71c849738d052ba317b4cb/signal.c) 与 [state.c](https://github.com/openwrt/procd/blob/2881a59f304326cf0a71c849738d052ba317b4cb/state.c) 已重新读取。signal_shutdown 将信号转换为 reboot_event；procd_shutdown 只在尚未进入 STATE_SHUTDOWN 时保存事件，STATE_HALT 的 perform_halt 调用 reboot(reboot_event)。没有理由增加 procd 补丁或 ExitRD 自行执行 reboot syscall。目标二进制全部 OpenWrt 打包补丁未逐项审核，原生行为还需实测。

| 显式动作 | 唯一选择信号 | 原生事件 | 最终证据 |
|---|---|---|---|
| reboot | SIGTERM | RB_AUTOBOOT | kernel restart / QEMU 复位或 -no-reboot 退出 |
| halt | SIGUSR1 | RB_HALT_SYSTEM | kernel System halted / CPU 停止；host 可能仍运行 |
| poweroff | SIGUSR2 | RB_POWER_OFF | kernel Power down；若无 poweroff handler 则可能退化为 halt |

procd 也接受 SIGINT、SIGPWR 的等价映射，但 ExitRD 只使用表中的唯一信号。perform_halt 的日志在 RB_POWER_OFF 时为 "- power down -"，其他事件（包括 halt）均为 "- reboot -"；不能用 procd 文字单独认定最终动作。Linux v6.12 [kernel/reboot.c](https://github.com/torvalds/linux/blob/v6.12/kernel/reboot.c) 中 POWER_OFF 且 !kernel_can_power_off() 时转换为 HALT，并可输出 "Power off not available: System halted instead"。ARM machine_halt 与 machine_power_off 不同；目标6.12.71及平台 handler 尚待精确核实。PogoPlug V4 DTS 未发现专用 poweroff 节点不等于证明无任何 handler。原生 poweroff 请求不保证物理电源切断或 watchdog 不复位。

## W02.02 — 最小设计候选

现状：当前 canonical layouts/single-fat-loop-exitrd/request.c 只允许 reboot 并把常量传入 execve；transaction.c 的 main 只允许 reboot、controlled(void) 最后固定 kill(1,SIGTERM)。物理研究 renderer 以 exact source anchor 替换 guard，包含 controlled(void) 与 usage 文字；如果只修前两个 C 文件，物理候选生成会因锚点变化失败。历史 exit-transaction.c / exit-common.h 为冻结输入，不修改。

推荐共享小型 exit-action.h：只识别精确的 reboot/halt/poweroff，映射为对应信号；非法、缺失、额外参数在 guard/锁/收敛等副作用前拒绝，RC2，无默认动作与无回退。request.c 把已核验原动作原样 exec 传递；transaction.c 独立验证，controlled 接受解析后动作，记录请求动作；只在 release_layout 完成、T09 snapshot、STORAGE_RELEASED 后发唯一对应信号。kill 返回失败沿用 maintenance，不自动尝试其他信号；发送成功仅证明提交请求，不证明硬件动作完成。保持 single lock、session/FD 环境、回滚、maintenance、原生 K 脚本、任务扫描、maps/console、存储释放算法不变。保留 reboot 旧 marker（既有回归依赖 native-reboot-signal），halt/poweroff 使用明确对应 marker；增加通用动作/信号观察值不改变旧阶段标志。两个 guard 均原样保留。管理员仍从 RAM requester 显式请求，无自动触发，不接管最终动作、不修改 watchdog。

最小业务文件为 request.c、transaction.c、共享 exit-action.h（推荐）；适配 physical render.py 两个精确锚点与 build-layout.sh 的交付说明，README/contract 按实际范围同步。核查既有 QEMU 串口 harness 的硬编码 reboot、旧 marker、-no-reboot 行为；独立专项测试不覆盖历史已冻结输入，不把 halt 的 host 超时强杀当成功。尚未修改这些代码，不改变 canonical artifact，不合并 main。

## W02.03–05 — 下一步

| 阶段 | 内容 | 状态 |
|---|---|---|
| W02.03 | 最小实现、参数/映射夹具、guard/render 编译回归、拒绝非法动作 | 实验完成 |
| W02.04 | 现有 ARMv5 实验内核、冻结 RootFS/Runtime、三份独立新介质，实际完整退出 A/B/C | 实验完成 |
| W02.05a | 结果与原生动作核对、失败拒绝、离线 FAT/EXT4 与标记/指纹 | 实验完成 |
| W02.05b | 真实计时 Watchdog 联合验证，依赖 W01，单独保留 | DEFERRED |

A/B/C 使用同样的介质初始镜像/数据指纹、相同 RootFS 与实验内核，仅最终动作不同。分别收集 requester ACK、lock、服务收敛、reverse pivot、PID1 maps/console、oldroot、两 Loop ENXIO、FAT RO/umount、STORAGE_RELEASED、NATIVE_REQUESTED、实际 signal、Guest 最终 kernel 日志及 Host QMP/退出状态。reboot 保留既有 -no-reboot 回归；halt 可能保持 QEMU 进程，须区分已观察到 kernel halt 后的有意 host teardown 与未完成事务的 timeout；poweroff 要区分 QEMU shutdown、kernel halt fallback、未完成/异常复位。若现有 versatilepb 缺少真正 poweroff handler，先如实记录动作分发和 fallback 证据，不假装已验证真正 poweroff，另评估适合的测试平台。正常释放后才可作离线检查，任何非预期 reset/timeout/失败留证，不自动重试。负例至少验证缺失/额外/非法参数不取得锁、不发信号，以及一条已有受阻路径没有任何 native request。不得把静态夹具当物理硬件验收。构建报告遵守 AGENTS.md，记录观察值，不新增自动准入判定。

主线不等待 W01 深度研究：W02.03/04/05a 可用无 Watchdog 的既有实验内核完成，结论仅限退出机制；W02.05b 后续在 W01 完成后补做。回归 F06.04 前重新审查物理候选与实验动作、介质/恢复准入；不因 QEMU 成功就声称 Orion poweroff 安全。

## W02.06 — 第二轮

[第一轮证据](evidence-w02-round1.md) 已归档；[第二轮实验](../../../research/armv5-lab/exitrd-w02-r2/README.md) 先创建只读 RAM upper 的局部 /sbin Overlay，再建立既有 Bind。将目录挂载纳入现有可逆 MS_MOVE，反向 pivot 后先正常卸载该层，再释放底层存储。仅显式无参数原生命令入口，拒绝其他选项，无自动杀会话。测试三动作、重复启动、自然 Shell、晚期失败回滚。直接 BusyBox/ubus/信号仍可旁路；只读 /sbin 对软件包变更的影响未资格认定。冻结 canonical 和物理交付不变。

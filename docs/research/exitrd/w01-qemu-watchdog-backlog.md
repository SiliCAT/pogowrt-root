# W01 — QEMU ARMv5 Watchdog 专项研究（慢速研究通道）

2026-12-12 决策：必须完成，但移出当前主线，进入慢速研究通道。状态 OPEN / DEFERRED；本次只立项与保留断点，不启动构建、不修改任何内核或运行机制。慢速研究通道如何组织零星空余时间、任务颗粒度、断点恢复、证据归档与资源调度，另开讨论，不在此预设实现或定时任务。

## 目标与范围

在现有 versatilepb / ARM926EJ-S / 128MiB / 原生 OpenWrt 与 procd 基线中，寻找低成本的可观察 Watchdog。优先评估 PCI i6300esb，softdog 仅作辅助，其他 ARM machine 不作为第一变量。模拟 Watchdog 不能替代物理 Orion 25s 限制、实际停狗、USB/MMC 及硬件断电验收。

| 编号 | 可独立恢复的研究断点 | 状态 |
|---|---|---|
| W01.01 | QEMU 设备、PCI 枚举与 host trace/QMP 能力 | OPEN |
| W01.02 | 既有 ARMv5 实验内核实际配置与驱动依赖 | OPEN |
| W01.03 | 独立最小 Watchdog 实验内核，不改生产内核 | OPEN |
| W01.04 | 原生 procd 打开设备、FD 继承与实际 timeout | OPEN |
| W01.05 | Guest/Host 观察；区分调用、设备重载与超时事件 | OPEN |
| W01.06 | 正常喂狗/停止喂狗 A/B，模拟超时与暂停保留现场 | OPEN |
| W01.07 | ExitRD 正常事务联合研究 | OPEN |
| W01.08 | 慢 I/O、失败维护、最终退出动作联合观察 | OPEN |

初步可行性线索：Linux v6.12 I6300ESB_WDT 依赖 PCI、select WATCHDOG_CORE，未限定 x86；具体 QEMU machine/device、PCI 驱动、实际内核配置未验证。i6300esb/softdog 的 v6.12 driver ops 未提供 get_timeleft，旧 Orion observer 不能原样作为成功标准。QMP WATCHDOG 是超时事件，不等于每次 ping；可用 trace event 需单独发现。QEMU guest 虚拟时钟与实机不同，不能套用物理时间裕量。W01 所有项尚无新实测。

当前主线 [W02](w02-native-exit-actions.md) 可独立推进三种最终动作的存储收尾机制；W01 的深度 Watchdog 联合验收不是 W02 最小实现和普通 QEMU 回归的前置阻塞项。物理风险准入不因此自动豁免。

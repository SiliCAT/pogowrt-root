# ExitRD 无补丁受控退出架构 v0.2 — 工程化契约

日期：2026-12-11。状态：实验 Layout 设计底本，非生产准入。沿用 N08 的 Management Root 思想，结合 F07-A–E 的完整发行版实测；取代旧 v0.1 中作为候选的 PID1 exec Supervisor 交接路线及 K 队列内完整事务路线，历史文件不改。原理研究依据：[B](evidence-f07-b-native-exit.md)、[C](evidence-f07-c-reliability.md)、[D](evidence-f07-d-authority.md)、[E](evidence-f07-e-controlled.md)。

## 1. 不变量

- 原版 init/procd ELF、源码、PID1 身份与内核源码保持不变。R02 以文件级 Bind Mount 保留原生 ELF 路径与库搜索语义。十个实体仅是冻结输入的已验证闭包，不是永久名单。
- M 是独立 tmpfs Management Root，不是 initramfs rootfs 的别名；L 是布局构建的 Live Root。早期 switch_root 至 M，正向 pivot_root 至 L，退出时反向 pivot_root 至 M。正常运行期使用原生 /boot、/rom、/overlay，不能为了少做 mount move 而改变业务路径。
- 完整退出由受控事务入口触发，独立于原生 K Runqueue。只有实际存储释放完成才提交最终动作给原版 PID1；不把 K 返回码当作否决权。原生直接信号与 ubus reboot 是已证实旁路，L3 不成立。不得声明强制全局保护。
- 内核资源释放与观测报告分开。执行操作的前后置条件属于事务契约；报告独立记录实际值、缺失原因，不据此自动修复、重试或判定固件准入（AGENTS.md）。
- 不使用全局 losetup -D、lazy/force umount、任意杀进程、任意关闭 PID1 FD、自动文件系统修复。设备实例、挂载及映射身份以本次启动记录为依据。

## 2. 工程职责（不是现有 C 原型 API）

| 模块 | 输入 | 职责 / 输出 |
|---|---|---|
| Boot discovery | sd-init BOOT_DEV/BOOT_MNT | 保留现有 USB 默认 / MMC 显式选择与 RO FAT 契约 |
| Runtime preparation | 确切镜像、构建清单 | RAM 工具闭包、原版 ELF 实体及别名、路径/指纹/来源；启动前核对实际 Live Root，避免 upper 覆盖导致静默版本漂移 |
| Layout init | 已准入 FAT、双镜像、runtime | 原布局身份检查、Loop 与 OverlayFS；M 生命周期、R02 绑定、原生 mount_root 协同、正向 pivot |
| Exit transaction | 显式最终动作、当前 boot ID | 原子锁、K 服务停止（不调用全局存储卸载）、动态服务注销、引用收敛、迁移、Layout release、条件提交 |
| Layout release | 本次启动记录 | 普通旧根卸载、lower/upper 卸载、各自 Loop 实际解绑、外层 FAT RO/umount |
| Maintenance | 事务状态、失败操作/errno | RAM 独立执行、身份与挂载记录、人工查询入口；不自动重试、不自动恢复、不强制关机 |

## 3. 生命周期与状态

BOOTSTRAP -> MANAGEMENT_READY -> LIVE_READY -> PREPARE -> CONVERGE -> COMMIT_PRE_PIVOT -> COMMIT_POST_PIVOT -> STORAGE_RELEASED -> NATIVE_REQUESTED。

失败区分三类：尚未迁移（业务已可能停服）；切根前部分迁移（仅逆序恢复本事务成功移动的挂载，记录每次 RC，不假定恢复业务）；切根后（保留 RAM 根及尚未释放的存储，不自动回切）。状态应保留在 RAM，含阶段、锁所有者、启动身份、每项成功操作、失败路径、errno、未释放对象及请求动作；不可将单个布尔状态当作完整恢复依据。失败后仅提供最小只读人工查询与串口维护设计，重试/续接和锁接管是独立未验证业务。atexit 不是崩溃保护。

事务锁取得早于停止服务；退出提交由实际动作成功及后置条件驱动。先保证最终 reboot，halt/poweroff 后续分别验收。标准 K 脚本手工调用与原生调度并非完全等价，必须审查实际服务配置；不得沿用实验固定六个 K 条目作为通用清单。原生 K90 的旁路行为另行设计，不宣称能阻止原版关机。不得对现有系统静默替换所有 reboot 入口。

## 4. 资源身份与时序

启动从确切 RootFS 提取 init、procd、PT_INTERP、递归 DT_NEEDED 与别名；记录 ELF 实体 SHA256、ABI、Live Root 实际身份；不能以固定库版本字符串代替闭包生成。还应评估运行时新增映射、内存预算及升级后闭包变化。真实 PID1 maps 与 FD 证据是运行时观察，与启动执行契约分开。保留 Console、udebug、虚拟挂载、ELF Bind 的真实身份；watchdog FD 由原生 procd 所有，不重开、不转移、不改 timeout。任意未知业务挂载或 namespace 未收敛均不得强行释放。

服务登记集合不等于进程引用集合；保留原始 JSON 键名，有限重扫、ubus 最后、实际剩余任务与引用确认。预算按阶段与单调时钟记录；E 轮 120/180 秒是实验参数，不能强制打断阻塞 syscall，也不是正式默认值。物理硬件 25s watchdog timeout / 5s 周期与 31–34s Helper、数分钟维护形成关键准入条件：必须实际观测连续喂狗，不能据 QEMU 推定。无物理证据前不发布可部署正式实现。

## 5. 实验 Layout 接入

独立目录 layouts/single-fat-loop-exitrd；不修改 layouts/single-fat-loop、files/sbin/sd-init、正常内核与 RootFS 工作流。先在冻结 ARMv5 lab 验证完整 Layout 入口而非 F07 stage2 替身。第一版 EXT4 upper，其他文件系统虽是旧 Layout 支持候选，但未取得 ExitRD 联合验收，不自动继承安全承诺。保留 FAT 镜像名、对齐、p1-root/upper/work 契约。实际 BOOT_DEV 可能是 USB 或 MMC 分区；QEMU 整盘 /dev/sda 不是实机设备名。实际执行绑定验证基于记录的块设备/挂载身份而非硬编码 sda。原版 Layout blob42c3349ab9b22f36d1343cc7d4687f76d4aaf35e 保留。

## 6. 实施顺序

F00 E证据冻结；F01 本契约；F02a 独立目录与接口设计（本提交）。F02b 实现可重现 Runtime bundle 生成、精确闭包与输入身份核对；F02c Layout bootstrap/正向切根及原生协同；F03 事务模块化及入口；F04 人工维护最小接口；F05 工程实现 QEMU 回归，正常/慢同步/失败/互斥及离线验证；F06 真实 Watchdog 专项（连续喂狗、原 FD、长同步/维护/最终动作）；F07 独立实机 USB/MMC 生命周期。仅已完成阶段标为已实施，不把设计目录视为运行产物。实验 artifact 不默认发布到生产路径。DRBD U07/U08 保持独立任务，需先有合格实验机，另行验证服务停止与存储依赖。

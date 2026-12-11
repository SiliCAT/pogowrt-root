# ExitRD Core Architecture v0.1 — Mechanism Verified

冻结日期：2026-12-10（美国东部）。研究源码基线 [3c3b866](https://github.com/SiliCAT/pogowrt-root/commit/3c3b866478d55f9f252a5a2afeb1e50b4609105c)，[F05.03.07-B 实测](evidence-f05-integration-B.md)。这是机制验证版，不是部署版；保留 init v0.1 和三个研究 Job。

四层职责：
1. procd Handoff：正常服务关机，交接 PID1、最终事件、watchdog 及最小必要上下文（待实现）。
2. Minimal Runtime：独立 RAM root、工具和动态库；F02 ARMv5 最小五实体文件 1260 KiB 仅验证 chroot shell/losetup，并非完整生产 footprint。
3. Supervisor：独立 PID1 控制、watchdog、worker 管理与最终事件；S01–S06 验证 FD、SIGCHLD、模拟 keepalive 及错误分类；A/B 验证同一二进制在不同 lower 拓扑下正常运行。
4. Layout Shutdown Recipe：独立存储算法。A tmpfs lower，B SquashFS + RO Loop，均正常释放旧根、下层挂载、内层 Loop 和外层 FAT；离线 fsck 与持久化指纹相符。物理 USB 不应尝试解除模拟实验用的外层 Loop。

冻结的是职责划分及实验成果，不是现有 C 原型的生产 API。原 supervisor-integrated.c 包含 mock 文件和实验 PID1 退出逻辑，禁止直接部署；真实 watchdog FD 不要求属于 RAM 根，而须确认其引用不妨碍待释放挂载，必要时重新建立控制台但不可任意重开 watchdog。实验 3 秒延时、fsck/debugfs 是验收业务，不是正式关机运行依赖。

下一阶段 [F05.04 交接契约](procd-handoff-design-v0.1.md) 将收敛真实 procd 接入、信号、同步阻塞、故障处理和原生未启用路径；F06 ARMv5 构建、F07 实机关机及 G 正式代码收敛尚未开始。

# F06.02 — 物理实验候选构建与部署准入

用户决定在新版 ExitRD 部署后联合复核 Watchdog，不在旧 Layout 重复采集。当前冻结 F05.10 运行机制，不修改 canonical Layout、sd-init、内核、procd、RootFS 软件配方，不增加 feeder。物理候选必须区别于已经验收的 QEMU Artifact。

## 固定输入

物理内核 Run48757046846 Artifact16514721130（lio-uImage SHA256 cb27d9ccc3982fc660b361b0de1efded18993cc510b8119fce1c6b89d678077c），原始构建记录 XZKERN，内置 CPIO 未压缩、14715904 字节，SHA256 78fecf8870353d6499957abcee14f2164c906ec5b9d45dae813b1b0614a40338。独立工作流尝试解开实际 uImage 内 XZ kernel，按原始长度与摘要提取精确 CPIO，观察真实模块、工具、符号链接、BusyBox applet、modinfo。未成功取得的观察必须如实报告；不以观察报告自动给出准入结论。实际模块依赖、装载和节点还须实机确认。RootFS/Runtime 沿用冻结 F05.10 输入，不重新编译内核。

## 隔离物理候选

从 6a67d153f97389f1e6aa76c0588388ea504d101e 导出原正式 Layout。仅修改隔离副本的 bootstrap 早期准入、request/transaction 的 guard 与交付说明；共享 guard 验证 root、唯一精确 cmdline token pogowrt.exitrd=physical-lab、设备树 compatible 中完整 NUL 分隔的 cloudengines,pogoplugv4。此为防误操作约束，不是对 root 的安全边界。不硬编码 USB/MMC、设备号、串口名，不伪造 QEMU 参数。早期准入在 FAT RO、解包及 switch_root 前执行。设备树字符串来源上游 kirkwood-pogoplug-series-4.dts，实际目标镜像与设备需复核。保留原 QEMU guard 和构建工作流，不改变正式源码。测试夹具覆盖缺少、重复、冲突、前缀/后缀参数及错误板型。比较旧新 payload 的 Runtime、stage2、storage-tool、verify-live、mount_root、其余支持文件；只允许准入相关二进制及其摘要发生变化。产物为物理实验候选，不是已批准部署版。

## 下一步

审核实际工作流与精确 archive inventory；若缺少能力先解决该能力，不自动扩大内核配置。部署前确认独立 V4 实验机、串口和可恢复旧介质、FAT 与新 EXT4 clean baseline、实际 lio-uImage 摘要、BOOT 参数、IP 避免冲突。选择显式实验启动参数 pogowrt.exitrd=physical-lab，其他已有启动参数保持不变。先启动并观察原生 procd、实际挂载、内存、Watchdog FD3 与已验收 watchdog-observe（只在稳定运行时使用，完成后退出），不要直接调用 ExitRD reboot。待联合基线核验与退出观察设计后再做受控退出，防止尚未验证的 Watchdog 间隔造成存储中断。无生产机动作，不合并 main，F06/F07 未物理验收。

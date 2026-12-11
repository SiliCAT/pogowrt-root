# single-fat-loop-exitrd — 实验 Layout

**F02b Host Runtime Bundle 构建入口；未提供可执行 init，禁止作为 /boot/init 部署。**

工程契约：[ExitRD v0.2](../../docs/research/exitrd/controlled-architecture-v0.2.md)。现有 single-fat-loop/init v0.1（blob 42c3349ab9b22f36d1343cc7d4687f76d4aaf35e）保持冻结。该目录与生产 Layout 无自动接入关系。

## 介质契约

沿用 sd-init：PID1，BOOT_DEV 为已选设备，BOOT_MNT=/boot，FAT RO；FAT 内 /boot/init、/openwrt/pogowrt.squashfs（4096 对齐）、/openwrt/overlay.img（512 对齐），p1-root/upper 与 work。USB 默认，MMC 显式选择，不能硬编码 /dev/sda1 或 mmcblk0p1。不格式化、不清空 upper。初始工程回归限定 EXT4，扩展文件系统另行验收。

## 拟实现边界

| 接口 | 内容 |
|---|---|
| init | 保留原版介质/镜像/Loop/文件系统核验，创建 M；将早期控制台和虚拟挂载、FAT 移入 M，安全交接至 RAM stage2 |
| stage2 | 在 M 完成业务存储组装、闭包身份核对、R02 bind、原生 mount_root 协同、正向 pivot_root |
| runtime manifest | 精确镜像、ABI、实体与别名、工具及 SHA256；与实际合并根对照，不照搬实验固定库名单 |
| transaction | RAM 入口、互斥、停止服务、资源收敛、存储提交、原生最终信号 |
| release recipe | 依赖逆序正常卸载、两 Loop 实际 ENXIO、FAT RO/卸载 |
| maintenance | 失败阶段和真实剩余挂载的只读查询，串口人工操作设计独立验证 |

这些是职责名称，不是现有可调用文件。最终部署包格式与 runtime 放置方式待 F02b 实现决定；不改旧固件、不增加无必要的 FAT 文件。Management Root 暂定 /.exitrd（实验 /.f07 不作为正式接口）；路径仅是候选命名，必须记录挂载身份。保留原版业务 /boot,/rom,/overlay 路径及原生 procd。第一阶段只实现冻结输入的工程回归，不扩展到任意发行版。禁止将 research 下 Helper、固定 QEMU /dev/sda 及注入参数直接复制到物理机。

## F02b 构建

[Runtime Bundle v1 契约](runtime-contract.md)。独立工作流 `build-exitrd-runtime.yml` 生成与冻结 RootFS 配套的 runtime.tar.gz；构建产物不是启动介质，不得作为可部署 Layout 使用。F02c 才实现目标侧装载与 Live Root 核验。


## F05.01–02 源码收敛

正式工程候选入口为 `transaction.c` 与 `transaction-common.h`，直接包含 F04 已验收的 `maintenance.h`，共用 `exit-services.h` 和 `exit-release.h`。原 `exit-transaction.c` 与 `exit-common.h` 保留为 F03/F04 冻结研究输入，不是新候选的编译入口。F05 独立回归直接编译候选源码；历史衍生仅用于独立源码对照，不进入实际 Guest 二进制构建。当前仍保留实验 cmdline 限制及研究启动钩子，不作为物理部署产物。管理员入口、独立打包、实际 sd-init 与模块交接、重复启动及物理 Watchdog 另行收敛。旧 Layout 不变。

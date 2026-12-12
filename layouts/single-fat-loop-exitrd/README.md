# single-fat-loop-exitrd — 实验 Layout

**F05.10 FAT 内聚化非持久化工程候选；仅限冻结 QEMU 实验，禁止物理部署。**

F05.03–04 与 F05.07 历史方案仅用于历史证据；F05.08 P03 与 F05.09 双锚点为历史基线；当前以 F05.10 实测方案为准。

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

这些是职责名称，不是现有可调用文件。最终部署包格式与 runtime 放置方式待 F02b 实现决定；不改旧固件、不增加无必要的 FAT 文件。Management Root 暂定 /.exitrd（实验 /.f07 不作为正式接口）；路径仅是候选命名，必须记录挂载身份。历史方案保留 /boot,/rom,/overlay；F05.10 仅保留 /rom,/overlay 业务路径及原生 procd，FAT 属于 Management Root。第一阶段只实现冻结输入的工程回归，不扩展到任意发行版。禁止将 research 下 Helper、固定 QEMU /dev/sda 及注入参数直接复制到物理机。

## F02b 构建

[Runtime Bundle v1 契约](runtime-contract.md)。独立工作流 `build-exitrd-runtime.yml` 生成与冻结 RootFS 配套的 runtime.tar.gz；构建产物不是启动介质，不得作为可部署 Layout 使用。F02c 才实现目标侧装载与 Live Root 核验。


## F05.01–02 源码收敛

正式工程候选入口为 `transaction.c` 与 `transaction-common.h`，直接包含 F04 已验收的 `maintenance.h`，共用 `exit-services.h` 和 `exit-release.h`。原 `exit-transaction.c` 与 `exit-common.h` 保留为 F03/F04 冻结研究输入，不是新候选的编译入口。F05 独立回归直接编译候选源码；历史衍生仅用于独立源码对照，不进入实际 Guest 二进制构建。当前仍保留实验 cmdline 限制及研究启动钩子，不作为物理部署产物。管理员入口、独立打包、实际 sd-init 与模块交接、重复启动及物理 Watchdog 另行收敛。旧 Layout 不变。

## F05.03–04 独立 Layout 候选包

`build-layout.sh ROOTFS RUNTIME OUT` 直接编译静态 storage-tool、verify-live、transaction.c、request.c；只使用 Layout 工程源，不读取 research 或实验钩子。FAT 交付文件为 boot/init 与 boot/exitrd-bootstrap.tar.gz，SHA256SUMS 与 README.txt 放在交付目录供主机核验，不要求复制到 FAT。输入冻结为 F02b 的同一 RootFS 和 Runtime。EXT4 overlay.img 独立准备；本构建不生成或格式化介质。`stage2-layout.sh` 不安装 preinit/S99/collect/stable，原 stage2.sh 冻结用于历史回归。F05.03–04 曾安装 /sbin/exitrd 链接；F05.09 不再创建该入口。

当前管理员入口 `/.exitrd/exitrd/support/exitrd reboot`：静态请求程序 fork、setsid、chdir /、重定向 stdin 至 RAM /dev/null、stdout/stderr 至 RAM console、关闭继承额外 FD、固定环境 exec 事务。父进程收到 CLOEXEC 管道 EOF 只表示交接管道关闭（异常死亡也可能 EOF），不是锁或成功确认；必须查看串口真实状态。管理员必须退出原会话，其他任务若不收敛则原事务阻塞，不实施任意 kill。仍保留原 QEMU cmdline guard，不宣称物理准入；F05.08 已验证同一新介质两轮完整正常生命周期，不接受历史接口迁移。真实 sd-init/模块与节点、看门狗、启动身份准入和原生旁路未解决。F05.03–04 仅构建与静态观察，入口执行与独立交付物的启动/退出回归待后续实测。

## F05.09 非持久化收敛（历史基线）

取用 F05.08 的冻结 P03 实现：只读 SquashFS 预置 /.exitrd 与 /boot 两个空目录，原生 Console 节点，直接 RAM 请求入口，mount_root 文件 Bind Mount 及现有事务的可回滚 MS_MOVE。启动不创建持久化接口对象，不提供复用、迁移或清理历史接口业务。RootFS 和 Runtime 固定为 Artifact16590609912 中已验收的配套输入。正式 build-layout.sh 直接编译本目录源码，不读取 research 或动态转换代码。F05.09 首先要求 boot/init 和 boot/exitrd-bootstrap.tar.gz 与冻结 P03 交付逐字节一致；README 与构建证据不属于 FAT payload。尚未合并 main。RootFS 正式配方接入及历史回归隔离、上层冲突/whiteout 准入和物理 watchdog 独立处理。当前只证明冻结 RootFS 和干净起始 upper 的正常周期与两个特定回滚失败场景，不宣称任意 upper 或异常断电恢复。

## F05.09.03 Host 构建期静态结构增量（历史过程）

RootFS 软件配方 (pogowrt/luci) 与 Layout 独立。常规 Assemble rootfs from ImageBuilder 工作流新增 layout 参数：默认 none 保持旧行为，显式 single-fat-loop-exitrd 才在全新 FILES 目录中创建 .exitrd 与 boot 两个 0755 空目录，随后由原生 ImageBuilder 打包。无 .gitkeep 占位文件、无 Guest 注入、无后置 SquashFS 追加、无修改源配方。保留普通 Artifact 名称；ExitRD 组合在 Artifact 名称中增加 Layout 后缀，内部 rootfs 文件名保持不变。新镜像仍需独立观察实际打包结构并生成配套 Runtime/Layout，不能直接使用旧 P03 固定输入的交付包。此阶段不移除 QEMU guard 或允许物理部署。

第一轮实际 ImageBuilder 构建只保留 /.exitrd，原生 prepare_rootfs 会移除 /boot。第二轮通过 Layout 专属 imagebuilder.mk 与 GNU Make MAKEFILES，在原生清理后、build_image 前补入 /boot；不修改 IB 原始文件。该 Host 扩展仍需实际打包观察，详细记录见 [组合构建规范](../../docs/research/exitrd/recipe-layout-composition.md)。

## F05.10 当前契约

早期 BOOT_MNT=/boot 与 FAT 内部 boot/ 文件布局不变。FAT 移入 Management Root 后一直位于其 storage/boot，业务期为 /.exitrd/storage/boot，不再迁入业务 /boot，反向切根后仍为 /storage/boot；最终 release_layout 不变。RootFS 仅需 /.exitrd 空目录，常规 FILES 注入即可，不加载额外 Makefile。原生 /boot 清理不受干预。当前直接构建固定 RootFS16601085109 及冻结候选16600594830 内的 Runtime，要求两个 FAT 文件与 F05.10 候选逐字节一致。新普通/ExitRD 组合构建另行观察，与已验收镜像摘要比较。未合并 main、未物理准入、仍不复用历史接口对象；任何用户自定义 /boot 业务需独立审核。见 [FAT 内聚化研究](../../docs/research/exitrd/fat-management-root-retention.md)。

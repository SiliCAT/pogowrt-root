# F06.02 — 物理实验候选构建与部署准入

用户决定在新版 ExitRD 部署后联合复核 Watchdog，不在旧 Layout 重复采集。当前冻结 F05.10 运行机制，不修改 canonical Layout、sd-init、内核、procd、RootFS 软件配方，不增加 feeder。物理候选必须区别于已经验收的 QEMU Artifact。

## 固定输入

物理内核 Run48757046846 Artifact16514721130（lio-uImage SHA256 cb27d9ccc3982fc660b361b0de1efded18993cc510b8119fce1c6b89d678077c），原始构建记录 XZKERN，内置 CPIO 未压缩、14715904 字节，SHA256 78fecf8870353d6499957abcee14f2164c906ec5b9d45dae813b1b0614a40338。独立工作流尝试解开实际 uImage 内 XZ kernel，按原始长度与摘要提取精确 CPIO，观察真实模块、工具、符号链接、BusyBox applet、modinfo。未成功取得的观察必须如实报告；不以观察报告自动给出准入结论。实际模块依赖、装载和节点还须实机确认。RootFS/Runtime 沿用冻结 F05.10 输入，不重新编译内核。

## 隔离物理候选

从 6a67d153f97389f1e6aa76c0588388ea504d101e 导出原正式 Layout。仅修改隔离副本的 bootstrap 早期准入、request/transaction 的 guard 与交付说明；共享 guard 验证 root、唯一精确 cmdline token pogowrt.exitrd=physical-lab、设备树 compatible 中完整 NUL 分隔的 cloudengines,pogoplugv4。此为防误操作约束，不是对 root 的安全边界。不硬编码 USB/MMC、设备号、串口名，不伪造 QEMU 参数。早期准入在 FAT RO、解包及 switch_root 前执行。设备树字符串来源上游 kirkwood-pogoplug-series-4.dts，实际目标镜像与设备需复核。保留原 QEMU guard 和构建工作流，不改变正式源码。测试夹具覆盖缺少、重复、冲突、前缀/后缀参数及错误板型。比较旧新 payload 的 Runtime、stage2、storage-tool、verify-live、mount_root、其余支持文件；只允许准入相关二进制及其摘要发生变化。产物为物理实验候选，不是已批准部署版。

## 下一步

审核实际工作流与精确 archive inventory；若缺少能力先解决该能力，不自动扩大内核配置。部署前确认独立 V4 实验机、串口和可恢复旧介质、FAT 与新 EXT4 clean baseline、实际 lio-uImage 摘要、BOOT 参数、IP 避免冲突。选择显式实验启动参数 pogowrt.exitrd=physical-lab，其他已有启动参数保持不变。先启动并观察原生 procd、实际挂载、内存、Watchdog FD3 与已验收 watchdog-observe（只在稳定运行时使用，完成后退出），不要直接调用 ExitRD reboot。待联合基线核验与退出观察设计后再做受控退出，防止尚未验证的 Watchdog 间隔造成存储中断。无生产机动作，不合并 main，F06/F07 未物理验收。

## 2026-12-12 收尾记录：O01–O07 与候选冻结

此节为人工研究审核结论，非自动构建观察报告、非物理验收。上文“下一步”保留历史计划；用户已决定新版部署后才联合复核 Watchdog。当前 **F06.02 云端构建与规定范围的静态/用户态观察收尾；F06.03 实机部署前置条件待操作者确认；退出请求未批准**。

### 冻结交付物及实际证据

| 用途 | Run / Artifact | ZIP SHA256（GitHub 元数据与上传日志；未独立复算） |
|---|---|---|
| 物理固件 | [48757046846 / 16514721130](https://github.com/SiliCAT/pogowrt-root/actions/runs/48757046846/artifacts/16514721130) | 8b4c2a9b0dd07f6df4bf8db6187c28ec80e0120b864776ff7b5805f6a3f80cbe |
| F05.10 ExitRD RootFS | [48936200282 / 16601085109](https://github.com/SiliCAT/pogowrt-root/actions/runs/48936200282/artifacts/16601085109) | 237dbf010abe47830e2c0198e9d972e826e2e5b1fc461663018cb5c1cbdd50ed |
| F06.02 物理 Layout | [48942724866 / 16603610254](https://github.com/SiliCAT/pogowrt-root/actions/runs/48942724866/artifacts/16603610254) | 75eba3c0dffc977f60fb1e0a0e8befca7d0f6f1ca0ee1223dc3c2583a4f5829b |
| 构建证据 | [48942724866 / 16603515376](https://github.com/SiliCAT/pogowrt-root/actions/runs/48942724866/artifacts/16603515376) | 0fb12427718c771776c0deb13dca34982c3b7bd580c3e57f9eee57a4b446cc12 |
| 最终观察证据 | [48944163600 / 16603352868](https://github.com/SiliCAT/pogowrt-root/actions/runs/48944163600/artifacts/16603352868) | fbb8523e98e2ea9d59646b50286b7f1bac066e5e97811265a4187a4df7999f32 |

首次候选构建 55ef21b / Run48941747656 失败；仅补 GH_TOKEN 后 44a6414d2cd4a13a2dbbd9a382002845d9889823 / Run48942724866 / Job150531296815 success。实际日志 F06_UNCHANGED_PAYLOAD_COMPONENTS=PASS；核心 runtime、stage2、storage-tool、verify-live、mount_root、verify-plan、rootfs.sha256、list-services、service-keys.uc 均由 cmp 核验。冻结 canonical 6a67d153f97389f1e6aa76c0588388ea504d101e。物理候选不是 QEMU Layout，也不是生产发布。

交付文件摘要见 [F06.03 首次启动底本](f06-03-physical-first-boot.md)。Artifact 有期限：物理 Layout 与最终观察 2027-01-11 到期，内核 2027-03-11、RootFS 2027-03-12 到期；部署前下载本地保存并验证。未独立下载 ZIP 复算；本次使用实际 Job 日志及 Artifact API 元数据。

### O01–O07 独立观察

| Run / commit | 实质结果 |
|---|---|
| [48943340426](https://github.com/SiliCAT/pogowrt-root/actions/runs/48943340426) / 1a8d40e | O01–O06 精确恢复；整体 success 但 BusyBox --list RC127，不等于缺少 applet |
| [48943901208](https://github.com/SiliCAT/pogowrt-root/actions/runs/48943901208) / 8d9b57f | O01–O06 重复成功；BusyBox ELF/loader 和 builtin 清单取得；两种 QEMU-user 运行均报告 -list: applet not found；整体 failure，证据仍上传 |
| [48944163600](https://github.com/SiliCAT/pogowrt-root/actions/runs/48944163600) / 854ff70d0d3448bf5f87c374eb92ec6e60d20cd1 | Job150535929212 success；规定 12 个 applet 逐个 --help RC0，负对照不存在 applet RC127；O01–O07 规定范围完成 |

有效 uImage payload 7971019 bytes；XZ magic 候选偏移30432（Corrupt input data）、31027（有效，eof=true，压缩7929332，解压27843584 bytes）；newc magic 1038；精确 CPIO 起点（解压后）11698408，长度14715904，单 segment 结束14715496，尾部零填充408 bytes，1035 条记录，SHA256 与原始归档完全一致；日志 EXACT_UNIQUE（该搜索找到一个精确匹配，非穷举重复字节片段的数学唯一性证明）。sd-init 11672 bytes、0755，SHA256 5f4969f661c758c627143b22f8738c818ee0dc038e3fa23b21d311fa1bbb02b7，设备树 compatible 字符串在 payload 中出现（不代替实际设备树验证）。

BusyBox 1.37.0，ARM EABI5 dynamic，430097 bytes，SHA256 cd6cce43e314f64d215b43854ec032400d427bce0ff88cb33ac92f33daa22417；PT_INTERP=/lib/ld-musl-arm.so.1 -> libc.so；/bin/sh -> busybox；/sbin/insmod 与 modprobe -> /sbin/kmodloader。逐个 applet（awk tr sha256sum mkdir mount tar mv rm rmdir stat sleep switch_root）有实际 Usage 输出及 RC0；负对照 exitrd_no_such_applet_20261212 正确拒绝，RC127。--list 不可用仍如实保留，不为非必要枚举接口修改固件。此为规定 applet 的调度与公开接口证据，不证明所有参数行为或 sd-init 全部辅助工具已分别执行。

modules.builtin 实际含 squashfs.ko、overlay.ko、crc32c_generic.ko、crc16.ko；独立模块 loop、ext4、jbd2、mbcache、libcrc32c vermagic 6.12.71 mod_unload ARMv5 p2v8；ext4 hard depends jbd2,mbcache；ext4、libcrc32c softdep pre: crc32c。没有进行模块插入、真实设备节点或 CRC32C 注册实测；由原有 bootstrap 和 stage2 实际检查承担启动准入。USB/MMC 及 FAT/blkid 全链、其他辅助 applet、实际动态模块装载仍须在首次启动观察，不把本专项当作全工具完整验证。

结论：O01–O07 规定范围人工审核通过；冻结物理候选可进入 F06.03 的隔离介质准备与首次启动前置审核，无证据需要重编物理内核。尚不批准 ExitRD reboot、普通 reboot 对照、慢 I/O、失败维护、物理最终停机或生产部署。保持 canonical Layout、固件、RootFS、sd-init、procd、Runtime、Watchdog 设置不变。未合并 main。后续依据 [F06.03 首次启动底本](f06-03-physical-first-boot.md)。

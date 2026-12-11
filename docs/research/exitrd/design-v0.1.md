# ExitRD Minimal Runtime v0.1 — 设计底本

## 1. 问题与目标

单 FAT 布局的写入路径：OverlayFS 根 → EXT4 upper/work → RW Loop → FAT 上 overlay.img → BOOT 分区。另有 SquashFS RO Loop。PogoWrt L07 原关机观察：OverlayFS 和 EXT4 均已转 RO，但 FAT remount RO 失败；离线 FAT 有 dirty bit，EXT4 clean，测试文件未丢失。原因不是仅有脏页，而是持续的文件引用。B–E 逐层复现并验证，F04 模拟根切换后完成全部释放。

不以更多 sync、延时、强制或 lazy umount 替代实际引用释放。只处理本 Layout 明确拥有的资源；不使用 losetup -D 或 umount -a 作为收尾算法。

## 2. 极简 RAM 运行环境（F02 实机冻结）

OpenWrt 25.12.0，BusyBox 1.37.0-r6，losetup util-linux 2.41.3，musl ARM。文件块占用（du -ak）：

| 路径 | KiB |
|---|---:|
| /bin/busybox | 424 |
| /lib/libc.so | 560 |
| /lib/libgcc_s.so.1 | 56 |
| /usr/lib/libsmartcols.so.1 | 124 |
| /usr/sbin/losetup | 96 |
| 合计 | 1260 |

符号链接 /bin/sh → busybox；/lib/ld-musl-arm.so.1 → libc.so。目录 /dev、/proc、/sys、/oldroot，另有 /usr/lib、/usr/sbin。libsmartcols SONAME 链接在实验中通过 cp -pL 复制为实体文件。原工作区 /tmp/l07-exitrd-f02.mKokjH，临时目录不应依赖固定名称。原始三文件方案缺 libgcc_s.so.1，独立 Shell 失败；补充 libgcc_s.so.1 和 libsmartcols.so.1 后 RAM_SHELL=OK、RAM_LOSETUP=OK。BusyBox applet 帮助验证 mount、umount、pivot_root、switch_root、chroot、sync、sleep、readlink、stat、awk、cat。正式 PID 1 未改变。

Shmem 204 → 1468 KiB（+1264 KiB）；MemAvailable 63996 → 64416 KiB，仅采样波动，不能据此估计关机峰值。1260 KiB 只是文件占用，不含完整运行时及新交接程序。未来借鉴原生 libs/install_file/install_bin 自动收集可信二进制依赖，严格处理 ldd 失败、缺失库与符号链接，chroot 实际验证。无需假定所有未来软件版本具有相同依赖。

## 3. 候选职责分层（尚未实现）

- Layout init：启动组装，建立独立 RAM 根，保存本布局设备/挂载身份及关机配方。记录实际 dev_t、backing file、挂载身份；不能仅依据 loop 编号。保证关机阶段仍能访问 RAM 环境。
- procd：保留正常服务停止、最终事件和进程清理；只负责受控 PID 1 交接，不内置特定 FAT/EXT4/Loop 业务。
- ExitRD 通用 Runtime：根切换、exec、FD 与进程引用检查、watchdog 管理、错误处理、最终停机控制。
- Layout shutdown recipe：按自身资源依赖顺序完成卸载与实际释放。
- 最终动作：保留 reboot/halt/poweroff 语义；失败路径不可把未完成收尾宣称为成功，不允许 PID 1 意外退出。故障策略和 watchdog 约束待 F05。

## 4. 已实测的组合顺序（F04）

1. 服务停止及其他引用清理（真实 procd 部分尚未验证）。
2. OverlayFS 转 RO，EXT4 转 RO；核查挂载属性与 superblock 属性。
3. pivot_root 到独立 tmpfs；旧根位于 /oldroot；exec RAM 中独立程序，保持 PID 1。
4. 移动 /oldroot/boot、/oldroot/overlay、/oldroot/rom 到新根下对应挂载点；确保 proc/sys/dev 及控制台按实际拓扑可用。
5. 正常 umount /oldroot，释放 OverlayFS 隐含的底层引用。
6. 正常卸载 lower、upper；针对布局拥有的 RW Loop 请求 detach，检查 sysfs backing_file 消失且 size=0（或设备消失）。实际部署还需要防止设备编号重用并核验原绑定身份；sysfs 必须存在。
7. FAT remount RO；核查 VFS 与 superblock 均 RO；正常 umount FAT。
8. 目标机的 SquashFS RO Loop 也应正常卸载及解除，实际顺序与依赖需在 F04 扩展/F07 证实。F04 中外层 FAT 自身使用实验 Loop，真实 USB 分区不应执行对应外层 Loop 操作。
9. 通过独立离线检查确认文件系统一致性及持久化数据；这属于实验验收，不等于必须把 fsck/debugfs 工具塞进 ARM 运行环境。

F04 使用 tmpfs lower、Shell PID 1，额外带 e2fsck/debugfs/sha256sum 用于实验，非 ARM Minimal Runtime 的正式依赖。根切换通过独立 Mount/PID Namespace 验证；禁止在 Sandbox01 宿主根直接运行 pivot_root。

## 5. 机制依据

B：RO Loop 不阻碍 FAT remount RO；RW Loop 无实际写入也能阻碍，detach 恢复。
C：EXT4 RO 或卸载不自动解除保持绑定的 RW Loop。
D：detach 返回 0 只可能表示请求被接受；autoclear=1 仍可能有写引用。
E：即使 EXT4 可见挂载消失，OverlayFS 仍可持有引用；释放 OverlayFS 后自动 detach。
F03：pivot_root 后 PID 1 exe 仍在旧根，卸载失败；exec 后成功。
F04：组合机制验证，双层 fsck 均 RC=0、指纹一致、宿主根不变。

以上证据支持该设计路线，不证明所有其他释放机制都不可能，也不代表真实设备已完成新方案关机验收。

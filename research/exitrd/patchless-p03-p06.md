# F05.R — P03 / P06 无补丁关机并行研究 v0.1

冻结 procd 补丁，保留 F05.03 S01–S06/A/B 三个 Job；仅追加两个独立 Job。依据 [Linux pivot_root(2)](https://man7.org/linux/man-pages/man2/pivot_root.2.html)（同一 mount namespace 中指向旧根的 root/cwd 会更新，非 PID1 可调用）；[Slax Linux Live Kit 固定源码](https://github.com/Tomas-M/linux-live/tree/ec85f5053736911e8bb8049e620b020e5a77d8b8) 的 transfer_initramfs/change_root/shutdown；[systemd #17988](https://github.com/systemd/systemd/issues/17988) 与 [6dc68a0](https://github.com/systemd/systemd/commit/6dc68a00cfc816678fd713b12ae2a4cf2ae6da85) 的忙挂载移动机制。实际源码与历史经验是参考，不是 PogoWrt 实测。

## P03.01–05
独立 namespace，tmpfs 上的 lower/upper/work 组装 OverlayFS，RAM 子挂载内放静态 C 原型，chroot 后 exec 原型 PID1；普通子进程 pivot_root，父 PID1 不 exec，双向 pipe 同步，验证 root/cwd、exe 的 dev/inode、maps、FD 与普通 umount。positive 与 old-fd 单变量：后者仅 PID1 保留 /marker FD，子进程关闭副本，首次普通 umount 必须 errno EBUSY，父关闭后重试成功。记录 PID1 运行连续性，非真实 procd。static ELF 由实际编译/报告观察，ARMv5 未知。P03.06–08（真实存储、原版 procd、Watchdog）待下一阶段。PID1 退出仅限实验 namespace。

## P06.01–02
独立 tmpfs lower/upper 两个挂载，overlay 组装后普通 umount 两层的可见挂载；检查 merged 原有 lower、upper 内容及新增写入，sync，正常卸载 merged。仅证实可见挂载去除与读写能力，不证明 tmpfs 的跨断电持久化或底层资源实际释放。

## P06.03–05（必做）
从启动第一步创建真正 tmpfs 管理根，先放 /storage/boot、rom、upper、/sysroot，组装 64MiB FAT、16MiB EXT4、真实 gzip SquashFS 及三个身份受控实验 Loop。首次 pivot_root 从 RAM 到 OverlayFS，保留原 RAM 为 /run/initramfs；在 RW live root 写入新 marker。再 pivot_root 返回同一 RAM mount（核对 mount ID），exec RAM shell，确认 /sysroot 和三个 storage 挂载为兄弟、无 /sysroot 子挂载；RO 合并根与 upper，普通 umount /sysroot（无需移动任何 storage 挂载），再释放 SquashFS、EXT4、两个内部 Loop、FAT 与实验外层 Loop。离线核对两个 marker、SquashFS SHA256、EXT4/FAT fsck，最终 RAM/proc/sys。真实设备不使用外层实验 Loop。失败清理沿用 B 组 backing identity 检查。没有真实停机、真实 watchdog、全局 SysRq 或生产机操作。P06 使用 PID1 shell 双向切换并 exec，故不预先证明 P03 无 reexec；后续才组合两组。

本轮不修改 init v0.1、procd 或正式构建；所有新增结果以实际日志为准。P03/P06 并行，不假定两 Runner 内核相同。早期 RO 专项与 Emergency Remount 暂不混入。
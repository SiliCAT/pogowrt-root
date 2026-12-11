# F05.03.07-B — SquashFS RO Loop 对照

基线为已验收的 A 组（ed786e4），原 Supervisor 源码及 A 组、S01–S06 完整保留。新增独立 Job 和 Artifact；B 组只改变 lower 的实现及其必要的构建、挂载、释放与校验。保持同样的 64 MiB 外层 FAT、16 MiB EXT4、相同 marker 内容、RAM 程序、PID1 交接协议、3 秒受控等待、模拟 Watchdog、外部验收策略。

## B01–B12

- B01：同 A，外层 FAT 实验 Loop 和内层 EXT4 RW Loop。
- B02：以原 A 的 lower 内容构建 SquashFS（gzip），存于同一个 FAT 上的 lower.squashfs；记录文件大小、完整 SHA256，显式分配第三个 Loop（--read-only），记录 backing inode/dev，核验 sysfs ro=1，EXT4 Loop ro=0；挂载 SquashFS RO，组装 OverlayFS。
- B03–B05：同 A 构建 RAM，创建三个实验块设备节点，切换 OverlayFS/EXT4 RO；原 Supervisor 原样编译并执行；验证 /oldroot/rom 的 SquashFS 类型、实际块设备 dev_t 和双层 RO 属性。
- B06–B08：移动三个挂载点，核对 /rom 类型、设备与双层 RO 属性；正常释放旧根，再卸载 SquashFS，核查 backing 身份并解除 RO Loop，卸载 EXT4、解除 RW Loop。两者均须实际 detach。
- B09–B11：外层 FAT RO，复核整个 SquashFS 文件 SHA256、EXT4 e2fsck 与 marker 指纹；普通卸载 FAT、解除外层实验 Loop；最终只剩 tmpfs/proc/sys。Supervisor 回收 worker，仅输出模拟 poweroff。
- B12：外部核对时间戳和所有三个 Loop 的实际释放，再 fsck.vfat -v -n；宿主根与 namespace 核对、清理。异常只处理记录中身份仍匹配的三个实验 Loop。无强制或 lazy 卸载、无 losetup -D。

A/B 的 marker 字节特意相同，可作为对照；SquashFS 整镜像前后哈希一致仅验证镜像字节未改变，不等于全面 SquashFS 内容检查。mksquashfs 工具及版本单独观察，不自动安装；缺工具时实际构建会失败并保留日志。GitHub Runner 的内核版本不固定，比较须记录实际版本，不能假定 A/B 除 lower 外运行环境完全相同。

外层 Loop 是模拟 FAT 所需的实验设施，实际 PogoWrt 使用 USB 分区及两个内部 Loop。实验不访问真实 Watchdog、不调用停机 syscall、不修改 procd 或正式 init；硬件、其他服务引用、真实 ARMv5、错误恢复及不可中断 I/O 仍待验证。

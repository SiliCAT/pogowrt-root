# J01–J08 — P03 + P06 联合实验

基线 c367157：P03/P06 已分别成功。保留全部五个已验收 Job，追加一个独立 Job。P06 派生启动拓扑和存储算法，P03 派生静态 C PID1。J01–03 创建原始 RAM 根、真实 FAT+SquashFS+EXT4 双内部 Loop、正向 pivot_root，直接 exec RAM 中的静态 PID1（从 OverlayFS 运行时视角）。J04 从 OverlayFS 写入原 P06 marker；J05 子进程执行反向 pivot_root，并同步父 PID1 检查 root/cwd、exe dev/inode、maps、FD。J06 子进程 exec RAM shell，父 PID1 不重新 exec，仅等待并回收；J07 在原 RAM mount ID 下确认 /sysroot 和存储兄弟关系，RO overlay/upper，普通 umount 旧根，不做 storage MS_MOVE；J08 释放各 Loop、FAT RO、离线检查及 marker 对照，最后 PID1 仍在同一 RAM 可执行文件中。

FAT RO 专项：普通 remount（非 SysRq、非强制）在 overlay/upper 已 RO 后，分别记录 J1 双内部 Loop 绑定、J2 旧根已释放、J3 RO Loop 解除、J3B EXT4 已卸载但 RW Loop 仍绑定、J4 两内层 Loop 实际解除时的返回码及 VFS/SB 模式。前三阶段及 J3B 不以成功或失败为门禁，不逆转已成功的 RO。最终必须确认 FAT VFS/SB 均 RO 并通过离线 fsck。不同阶段非独立重建；若某次提前成功，后续是在已 RO 状态继续观察，不能将其视为独立对照。只在实验 FAT 设备操作。原先 B–E 指向 RW backing 引用，拓扑变化本身不保证提前 RO。真实 procd、真实 Watchdog、ARMv5、原生 K 脚本、完整服务环境与早期 RO 时序仍未验证；本次静态 PID1 退出仅限隔离 namespace。无真实 reboot。

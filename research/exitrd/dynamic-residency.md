# P03.06-D — 动态链接 RAM Residency

前置 J01–J08 已成功；冻结六个既有 Job，另设第七个独立 Job。目的不是重复 FAT 实验，而是隔离动态 ELF 引用。沿用 P03 的小型 tmpfs OverlayFS 与独立 Mount/PID namespace；真实 procd、musl/ARMv5 与完整存储链接入留待后续。

D01：编译动态 ELF 与同一份可卸载 DSO；从实际 PT_INTERP、ldd 复制可信构建的 loader、共享库至独立 RAM；两个 DSO 副本字节一致（RAM、旧根）。记录实际依赖、哈希、du（不是进程 RSS）。
D02：从 OverlayFS 根显式执行 RAM 中 glibc loader（--inhibit-cache --library-path /exitrd/lib），清空继承环境。原 ELF PT_INTERP 不修改；此路径 /proc/1/exe 应指向 loader 而非应用 ELF，记录并核对。
D03：检查 /proc/1/maps 全部 file-backed mapping 的 dev/inode，必须属于 RAM，应用、loader、libc 必须真实映射；仅负面对照允许指定旧根 DSO。非文件映射（inode=0）不算旧根文件引用。
D04：fork 后仅父 PID1 dlopen（避免子进程继承 DSO），双方 pipe 同步；子进程 pivot_root，父核对 root/cwd 与映射，调用 DSO；检查已知打开的 FD 不引用旧根。
D05 positive：RAM DSO 保持加载，普通 umount 旧根后仍可调用，PID1 不 exec，保持原 maps/loader identity。
D06 old-lib：唯一变量为同字节 DSO 从旧 OverlayFS 加载；父仍持有 mapping 时普通 umount 必须 EBUSY；dlclose 后检查 DSO 实际解除映射，再正常 umount。无 lazy/force。每个 case 新 namespace；实验 PID1 正常退出仅用于测试，不是生产策略。FD0/1/2 仍为实验外部日志等，故不是完全独立硬件运行证明。glibc loader 的参数和 /proc/exe 行为不能直接假定适用于 musl。无真实 reboot/Watchdog，无修改正式 Layout 或 procd。之后再做原版 procd 与实际 musl loader 验证。

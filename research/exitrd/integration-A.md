# F05.03.07-A — Supervisor 与 F04 联合回归

独立于已实测的 supervisor-lab.c 与 S01–S06。现有工作流原 job 保持原样；另加独立 job，独立 Artifact。源代码 supervisor-integrated.c 从 84e8fd4 的 lab 原型派生，新增 pivot_root、真实 worker exec 和 RAM mock 身份校验。只在实验 Mount/PID Namespace 执行；不调用 reboot 系统调用，不访问真实 Watchdog。

A01–A04：/dev/shm 独立临时目录，64 MiB FAT 文件、16 MiB EXT4 backing、tmpfs lower；两层动态 Loop。挂载移入 OverlayFS；在 /exitrd 建立独立 tmpfs，复制新程序、工具、ldd 依赖，构建必要设备节点；写 marker，sync，OverlayFS/EXT4 RO。
A05：旧根 PID1 launcher 打开 RAM mock FD3、旧根 marker FD4/5，设置 CLOEXEC/显式关闭及 SIGCHLD=SIG_IGN；pivot_root 后读取旧 exe，exec RAM supervisor；核对新 exe、mock st_dev 与根一致、inode 一致，恢复 SIGCHLD；worker 关闭 mock FD 并 exec /bin/sh。3 秒可控等待用于覆盖多次模拟 keepalive，并非实际 I/O 延迟。
A06–A11：转移 boot/overlay/rom；正常卸载旧根、lower、EXT4；核对 Loop backing inode 和设备号、逐个 detach 并确认实际释放；FAT RO、内层离线 e2fsck/debugfs 指纹检查，FAT 正常卸载、外层实验 Loop 解除；最终仅 RAM、proc、sys。Supervisor 回收 worker，只有实际 RC=0 且模拟 keepalive 满足断言才输出 mock poweroff。
A12：独立核对实际 mock 文件时间戳（从 RAM supervisor 输出提取），外层 FAT 离线 fsck、宿主根及 namespace 检查、正常清理。失败保留日志，外部清理只允许匹配本次记录的 Loop backing identity，拒绝不匹配绑定；失败镜像仅保留于临时 Runner，不交付镜像。外部 timeout 限制实验 120 秒。

本轮不使用真实 SquashFS 或 RO Loop，不改变目标 PogoWrt，不修改 procd，不做 ARMv5 编译。仅研究正常联合收尾路径，S04–S06 模拟错误路径由冻结的原 job 保留；生产故障处理、D 状态、硬件 watchdog、继承其他 FD 和真实停机尚待验证。Runner 版本与 Sandbox01 不同，须以实际日志作为新证据。R01/R04 观察不作为门禁。

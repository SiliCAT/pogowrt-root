# L07 ExitRD 研究 — 整理后的实测证据

记录为对话中实际提交的串口/终端日志摘要，不是重新执行得到的日志。日期 2026-12-10（东部时间）。实验临时镜像多已按流程删除；原始日志未完整入仓。观察值及复现要点如下。

## A — PogoWrt 原问题（L07.01–04）

实验 PogoPlug V4，ARMv5，Linux 6.12.71，OpenWrt 25.12.0 r32713-f919e7899d。USB BOOT FAT UUID A01F-E364；/dev/sda1；/rom loop0 RO SquashFS；/overlay loop1 RW EXT4；/ 为 OverlayFS。EXT4 UUID 0472b0fa-3ff5-4dd8-9261-55f58539da95；overlay.img 256 MiB。init v0.1 已冻结；不改变生产机。
- 运行期持久化文件 /root/.single-fat-loop-l06，物理 upper 路径 /overlay/p1-root/upper/root/.single-fat-loop-l06；SHA256 59a401f64acfdb9d228f285621bcd39436c5ccf13818db64eaa7b7832330f46a；跨重启一致。
- 关机增强：OverlayFS remount RO RC=0；EXT4 remount RO RC=0；两者均为 RO，FAT 仍 RW。原生 umount -a -d -r 报 can't remount /dev/sda1 read-only；native RC=1。/proc、/sys 后续不可用，不能据此判定 Loop 解除。硬件最终 halt，非物理断电验证。
- SandPlug 离线只读检查 fsck.fat -v -n：RC=1，dirty bit，备份 boot sector offset 65 01/00；另有卷标不一致提示（无旧基线，不归因于关机）。未修复。EXT4 dumpe2fs state clean、Journal start 0；e2fsck -f -n RC=0，45/65536 files、26829/262144 blocks；debugfs 读取 marker 指纹相同。
- 第二次启动 FAT 报 Volume was not properly unmounted；EXT4 正常挂载，marker 仍一致。结论边界：FAT dirty 不是已证实的数据损坏。

## 独立实验平台

Sandbox01：KVM，Debian Linux 6.12.121+deb13-amd64，schroot 环境；/tmp tmpfs 2 GiB；MemAvailable 3463 MiB，swap 1958 MiB（预检）；根 /dev/nbd1[/schroot] btrfs，HOME NFS。实验仅在 /tmp 临时镜像；FAT 64 MiB、内部文件 16 MiB；动态分配 Loop（日志中 loop0/loop1）；禁用全局 detach、强制/lazy umount。mount/findmnt 同时观察 VFS-OPTIONS 与 FS-OPTIONS；Loop sysfs ro、size、autoclear、backing_file。FAT fsck 4.2，e2fsprogs 1.47.2。以下 RC=32 为 util-linux mount 失败退出码，日志为 mount point is busy，不是 errno 数值。

## B — FAT 与 Loop（L07.05.02）

复现：创建 FAT32，挂载 RW，dd 16 MiB 普通 backing.img，不格式化内层。每轮恢复 FAT RW；分别绑定 RO/RW Loop，尝试 mount -t vfat -o remount,ro。解除后检查实际释放，再次尝试。

| 实验 | 条件 | RC | FAT VFS/SB |
|---|---|---:|---|
| B0 | 无内层 Loop | 0 | RO/RO |
| B1 | RO Loop，ro=1、autoclear=0 | 0 | RO/RO |
| B2 | RW Loop，ro=0、autoclear=0，无主动写入 | 32 | RW/RW |
| B3 | 解除 RW Loop | 0 | RO/RO |

v0.1 工具在 B1 后立即检查 backing_file，提前退出；随后核查无挂载、无绑定、loop0/1 size=0，保留旧镜像 /tmp/l07-loop-b.oP6ZSE。v0.2 完整回归 /tmp/l07-loop-b.W16Aym；udevadm settle 在 chroot 被忽略，sysfs 等待确认有效。fsck.vfat RC=0，2 files，32769/129022 clusters，Cleanup OK。延迟具体来源与时长未测定。

## C — EXT4 与 Loop 生命周期（L07.05.03）

工作区 /tmp/l07-loop-c.Sbehm9；EXT4 UUID 11645c87-3ba6-41f1-8d60-cbe3c681246d。在 FAT 的 overlay.img 上绑定 RW Loop（ro=0、autoclear=0、size=32768 sectors），mkfs.ext4、挂载并写 marker。
| 实验 | EXT4 | 内层 Loop | FAT remount RC |
|---|---|---|---:|
| C1 | RW | RW | 32 |
| C2 | RO/RO | RW | 32 |
| C3 | 正常卸载（不带 -d） | RW 保持绑定 | 32 |
| C4 | 已卸载 | 实际 detach | 0 |

EXT4 state clean、Journal start 0、e2fsck RC=0（13/4096 files，2358/16384 blocks）；FAT fsck RC=0；Cleanup OK。在线/离线 SHA256 b6bc6994be58bd191c44d62f0d2d93086582abbb373e8ea50f06c478984c40bd。mkfs.ext4 discard 不支持提示不阻断，本组后续改用 -E nodiscard。

## D — 延迟解除（L07.05.04）

工作区 /tmp/l07-loop-d.KMOTzR；EXT4 UUID 06772478-7d7e-468e-a490-aade0b79697b。
D1：exec 9<"$INNER" 持有只读设备 FD，原 Loop 是 RW；losetup -d RC=0，autoclear 0→1，backing_file 与 size=32768 仍存在；FAT RC=32。exec 9<&- 后第一次 sysfs 轮询确认解除，FAT RC=0。
D2：EXT4 RW 写 marker 后转 RO；保持挂载请求 detach RC=0、autoclear=1；FAT RC=32、marker 可读。普通 umount EXT4 后第一次轮询确认解除，FAT RC=0。
D3：EXT4 clean、Journal start 0、e2fsck RC=0（13/4096 files、2358/16384 blocks）；FAT fsck RC=0；Cleanup OK。在线、延迟解除期间、离线 SHA256 均 7b4d811a87b048fae6e34a996a6d18c189e724be8fef4274525df3997ccf6ff1。第一次轮询成功不等于已测量精确解除延迟。

## E — OverlayFS 内部引用（L07.05.05）

工作区 /tmp/l07-loop-e.xOW73C；EXT4 UUID 0b065aba-09f0-4608-ab51-a468f25053ee。tmpfs 目录 lower，EXT4 上 upper/work，普通 OverlayFS merged 挂载点。
- E1 OverlayFS RW：FAT RC=32。
- E2 OverlayFS 与 EXT4 均 RO/RO：FAT RC=32。
- E3 普通 umount EXT4 RC=0，EXT4_VISIBLE_MOUNT=ABSENT，OverlayFS 仍可读取 lower/base 与 upper/marker；losetup -d RC=0、autoclear=1，size=32768、ro=0，FAT RC=32。
- E4 正常 umount merged 后第一次轮询确认 Loop 实际解除。
- E5 FAT remount RO RC=0，VFS/SB 均 RO。
- E6 EXT4 clean、Journal start 0、e2fsck RC=0（16/4096 files、2361/16384 blocks）；FAT fsck RC=0，Cleanup OK。
- 在线/卸载尝试后/延迟解除期间/离线 SHA256 538e658c36a245e259a99e383d971b3f4b42d8454cb8e9b4ac64c876fdd32136。

## F01–F02 — ARMv5 现有运行能力

F01：procd PID 1 的 /proc/1/maps 中 procd、libc、libgcc、libubox、libubus、libjson_script、libblobmsg_json、libjson-c、libudebug 均来自 OverlayFS 设备 00:11；/tmp/shm 另有 udebug 映射。FD3 /watchdog。BusyBox --list 不支持（改逐 applet --help），pivot_root、switch_root、chroot、losetup 均存在；procd 2026.02.20~2881a59f-r1。
F02：初次 RAM Shell 因缺 libgcc_s.so.1 失败（__aeabi 等符号缺失），补两库后 RAM_SHELL=OK、RAM_LOSETUP=OK（2.41.3），共 1260 KiB。Shmem 204→1468 KiB，PID1 仍 procd。完整依赖见设计底本；未执行真实根切换。

## F03 — pivot_root 与 exec（独立 Namespace）

工作区 /tmp/l07-exitrd-f03.0Qeh2C；unshare --mount --pid --fork --kill-child --propagation private；两独立 tmpfs（32 MiB 容量上限），复制可信 /bin/sh 及 ldd 依赖；在实验 PID1 中 chroot RAM-A、pivot_root 到 RAM-B、cd /。
- 宿主 Mount NS mnt:[4026531841]；实验 mnt:[4026532293]，PID=1。
- 根 identity RAM-B，/oldroot identity RAM-A；/proc/1/exe=/oldroot/bin/sh。
- PRE_EXEC_UMOUNT_RC=32，target is busy。
- exec /bin/sh /after.sh 后 PID=1、exe=/bin/sh；普通 umount /oldroot 成功，OLDROOT_UNMOUNTED=YES。最终仅 RAM-B 与 proc。
- HOST_UNCHANGED=YES；宿主 /dev/nbd1[/schroot] btrfs，Cleanup OK。
边界：没有真实 procd、watchdog 或其他服务进程；只证明受控实验中执行程序替换后旧根释放。

## F04 — 完整模拟根存储收尾

工作区 /tmp/l07-exitrd-f04.Ibp3TR；EXT4 UUID 550642d7-4e03-4485-9d39-efad28e3df0b。复用 B–E 镜像、tmpfs lower、F03 Namespace。将 FAT、EXT4、lower 分别移至 OverlayFS /boot、/overlay、/rom；在 /exitrd 挂独立 tmpfs 并准备程序及 proc/sys、仅实验设备节点。写 marker，sync，OverlayFS/EXT4 转 RO。
- pivot_root 到 /exitrd 后旧 exe /oldroot/bin/sh；exec 后 PID1=/bin/sh。
- mountinfo：旧 OverlayFS ID339 RO；新 tmpfs ID340 RW；boot ID334、upper ID335、lower ID336 移入新根，ID 保持。
- OLDROOT_SHA256_MATCH=YES；普通 umount /oldroot → OLDROOT_UNMOUNTED=YES。
- 卸载 lower 与 EXT4 → EXT4_UNMOUNTED=YES；losetup -d 内层并确认第一次轮询实际解除 → INNER_LOOP_DETACHED=YES。
- FAT remount RO → FAT_READONLY=YES；e2fsck -f -n /boot/overlay.img RC=0（16/4096 files、2361/16384 blocks）；debugfs 读取 /upper/marker，SHA256_MATCH=YES。
- 正常卸载 FAT 并 detach 外层实验 Loop，第一次轮询确认；最终仅 tmpfs、proc、sys。Namespace 外 fsck.vfat RC=0（2 files、32769/129022 clusters）。
- HOST_UNCHANGED=YES，Cleanup OK。
- 在线及离线 SHA256 fb465f8240f53909149b94d57c8e91e5d86a6b9b9e0165a0ba6c92ab671af810。

未覆盖真实 SquashFS RO Loop、物理 USB、ARMv5 完整关机、procd/其他进程/WD 引用及硬件最终停机；没有证明所有故障情形都安全。F04 的额外 fsck 工具是验证工具，非极简运行环境必需组件。

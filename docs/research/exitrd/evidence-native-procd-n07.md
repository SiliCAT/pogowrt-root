# N07 实测归档 — 原版 procd 反向切根与旧根正常释放

2026-12-11 UTC，冻结 XATTR kernel run48735025004、原版 procd SHA256 8cdb52b93c4a70d138e4fd397f9e3e6a2ad8268c6257790be9c8ffd4a104f45a，128MiB ARM926 Versatile PB QEMU，RO FAT + RO squash loop + RAM upper。无持久化 RW loop、无真实 WDT。

首轮 [48742300699](https://github.com/SiliCAT/pogowrt-root/actions/runs/48742300699) commit bb9e70f：mechanisms job149837254865 success，B149837254394 success，A149837254920 failure。A K10 Connection failed、N07_FAILED=K-wrapper，未反向 pivot；仍 QEMU0/FAT fsck0/磁盘 SHA unchanged。B K10 停 ubusd、move /dev、reverse pivot、normal umount oldroot RC0、maps continuity、原生 reboot。Artifacts mechanism16498359997/A16499396927/B16499451650。955b2be 仅修 K10lab/n07-helper.c：RPC query/delete 分开、验证 ELF dev/inode 与 PPid1、独立 scan 原 PID 与其他 ubusd、6s 上限/2s quiet，观察 replacement 即失败。不直接 kill ubusd。

第二轮 [48743751708](https://github.com/SiliCAT/pogowrt-root/actions/runs/48743751708) commit 955b2be：三个 Job 全 success，mechanisms149842142867/A149842143620/B149842143631，helper SHA256 cbd8c77769d1d0c48eb9ee50f837c82439addc5fc4d425af4bb2b42e1a1950e1 三组一致。
- N07.01 独立 overlay watch+普通目录FD umount EBUSY16；关闭 FD 仍保留 watch 正常 umount。IN_UNMOUNT|IN_ISDIR 0x40002000 与 IN_IGNORED 0x8000，fdinfo watch 消失。Native A/B fd8 wd1 dev0:17 ino20 唯一匹配 /etc/hotplug.d；A 旧根保留时 watch 存在，B 正常 umount 后 fd8 仍在但 watch 消失。
- N07.02 独立 console tmpfs mount18 dev0:16 + devpts19，MS_MOVE /probe/dev -> /probe/kept，console fd mount ID/dev/inode 连续；卸载 devpts 后 console FD 仍持有 umount EBUSY16，close 后成功。Native /dev24 dev0:20 -> /live-dev，devpts28 随迁移，shutdown 原生 set_console 打开 ttyAMA0；A console inode26/B28，切根前后保持。
- N07.03 两组 queryRC0，ubusd PID74 ELF/PPid1 verified；A deleteRC10 Connection failed，原 PID 消失、matching0、quiet2.092s；B deleteRC0、matching0、quiet2.068s。支持通信通道关闭与应答竞争，未抓底层消息时序，不能认定具体报文先后；实际停止成立，仅观察窗口内无 respawn。
- N07.04 A/B K10 原生 runqueue 触发；RAM idle helper PID76，K helper A138/B137；移 /dev，reverse pivot，root/cwd dev0:16，普通卸载旧 proc/sys/tmp bind。
- N07.05 两组 26 file-backed maps 地址/权限/偏移/dev/inode 和 exe 前后一致。A /sbin/procd -> /sysroot/sbin/procd，raw maps0:17 inode665；B /.lab-runtime/lib/ld-musl-arm.so.1 -> /lib/ld-musl-arm.so.1，raw maps0:16 loader inode17, procd19。强连续性证据，不单凭 PID 相同。
- N07.06 A normal umount /sysroot rc=-1 errno16；B rc0且无旧根子挂载。A/B 相同清理，仅主要变量 PID1 ELF 来源；没有 lazy/force。最终 RAM18 root, dev15/proc16/sys17, FAT19 RO, squash20 RO, live-dev24/devpts28，A额外旧 overlay23，B无。保留存储至 N08。
- N07.07 K return、原版 procd reboot syscall，三组 QEMU0、FAT fsck0、磁盘及 initramfs SHA unchanged。K run_timeout15s/cancel_timeout10s，原版失败仍可能 reboot，host 必须核对专用 markers。已知 cgroup、glob、NOR warning 非阻断；不是全量发行版、无 WDT/物理硬件。

| Artifact | ZIP bytes | SHA256 | expires UTC |
|---|---:|---|---|
| [mechanisms 16500069179](https://github.com/SiliCAT/pogowrt-root/actions/runs/48743751708/artifacts/16500069179) |23197098|98f28b9f997648eab21be494aa48a7189808dc8994f1cb45794ad05bd2178b76|2027-01-10T08:19:47Z|
| [A 16500586531](https://github.com/SiliCAT/pogowrt-root/actions/runs/48743751708/artifacts/16500586531) |23244769|c77c4c873d41badfc840173b5445c22b731c9c344b3dbe27937437d8b5753e8c|2027-01-10T08:20:33Z|
| [B 16499887386](https://github.com/SiliCAT/pogowrt-root/actions/runs/48743751708/artifacts/16499887386) |23236039|40d828a5d008bff4396b71fdcd75862b6235ae7e18f3d624b45821b286b3ab64|2027-01-10T08:20:04Z|

依据两轮实际 job 日志和 artifact metadata，未独立下载 ZIP 复算。N07.01–07 收尾；原版 procd 无源码补丁。N08 恢复 RW FAT+双 Loop/EXT4 upper，native 完整拆解及独立 RW loop 负对照。

# N08 实测归档 — 原版 procd 双 Loop 持久化 ExitRD 联合验收

2026-12-11 UTC。运行 [48745761434](https://github.com/SiliCAT/pogowrt-root/actions/runs/48745761434)，源码 59b9dc814211b6412121649b9fad1c0cf8e59ddf；native job149848845837、storage-control job149848845512，均 success（首次运行）。固定内核 run48735025004，Linux6.12.71-armv5lab，128MiB ARM926 Versatile PB QEMU，64MiB FAT32 RW、RO squash loop0、16MiB EXT4 RW loop1。无网络、仅独立新建磁盘文件，不涉及生产机器。

## 1. 固定输入

- zImage SHA256 582e6dead1232dda4d56f84d24e2ecc1e19c77dc0b354728c67f92c4003c9d30，DTB c206bc0262f5573d19b640473b989c6b72a35b3171c70ff33add562e951cd216，config e267b8435dacbc94ed6c082bf80b6a2a6db85694d118b78679306785f032327d；归档及内部 SHA gate 均通过。
- OpenWrt25.12.0 arm_xscale 原版 procd 8cdb52b93c4a70d138e4fd397f9e3e6a2ad8268c6257790be9c8ffd4a104f45a，源码2881a59f304326cf0a71c849738d052ba317b4cb；musl 1b0117422bd4d0aa27eee4633e11d1b682b12f10f2fd98ae0748aa332da326ee；BusyBox 331291f77995d721b43bd7b295714291bd9f900b98988c89cb2b4fd21cc71bde。
- loop-lab 6a66ca8738f28f1ffb86f02d35d9c1d961c65b04bb2b5b8f6c4ff109302ea1b4，audit-maps 8aa11fd65172eb8cfb111ee9a9120d1432ecb9e304de4d48c2931a7caa475d3b，N08 helper（guest /bin/n07-helper）c0741b9f07384360428841a321ebc42f14cbdab0a1175d1974435a22de04331d，两组一致。

## 2. Native 实测链

|编号|实际证据|
|---|---|
|N08.01|LOOP_IDENTITY squash inode3 flags1 / overlay inode4 flags0，N08_PERSISTENT_LAYOUT=YES，forward pivot、原版 procd exec|
|N08.02|N_SERVICE_STARTED=YES，写 /n08-marker 与 backing upper 字节一致，N08_PERSISTENT_WRITE=YES；9 ELF/26 RAM mappings，live0 other0 unavailable0|
|N08.03|测试服务停止、watch path /etc/hotplug.d fd8 wd1 dev0:17 ino20；queryRC0 PID81 ELF/PPid1 verified，deleteRC10 Connection failed；original_gone=1 matching_processes=0 quiet2.082s；N07_UBUSD_STOPPED=YES|
|N08.05|原生 K10，MS_MOVE /dev 至 RAM /live-dev，reverse pivot；PID1 root/cwd 恢复原 RAM，console mount25 inode28 连续；普通卸载旧 proc/sys/tmp bind|
|N08.04|反向切根后 sync、/sysroot overlay VFS/SB rw/rw -> ro/ro、/storage/upper ext4 rw/rw -> ro/ro；N08_OVERLAY_UPPER_RO=YES|
|N08.06|N07_OLDROOT_UMOUNT rc=0 errno=0，N07_OLDROOT_RELEASED=YES；backing marker 内容核验|
|N08.07|普通卸载 squash/loop0 detach poll1 ENXIO6、ext4/loop1 detach poll1 ENXIO6；N08_BOTH_LOOPS_DETACHED=YES|
|N08.08|FAT VFS/SB ro/ro，普通卸载后 mount_absent(/storage)，再次独立 ioctl 两 loop ENXIO6；N08_STORAGE_RELEASED=YES|
|N08.09|全部 file-backed maps 地址/权限/偏移/dev/inode 与 exe 身份不变，N07_PID1_MAPS_CONTINUOUS=YES；K helper return，原版 procd 自行 reboot，QEMU_RC=0|
|N08.10|Host FAT/EXT4 fsck0，EXT4 clean 无 needs_recovery，SquashFS cmp、marker cmp、initramfs/原 EXT4 template SHA OK；N08_OFFLINE_INTEGRITY=YES，N08_CASE_COMPLETE=YES|

最终 PID1 和 helper mountinfo：RAM18 root dev0:16，dev15 devtmpfs0:6，proc16 0:14，sys17 0:15，live-dev25 tmpfs0:20，live-dev/pts29 devpts0:21。旧 overlay 与全部 storage mount 消失；loop0/1 未绑定。PID1 exe /lib/ld-musl-arm.so.1，26 file-backed mappings 仍 dev0:16（procd inode19, loader17）；FD0-2 /live-dev/ttyAMA0 mnt25 ino28；FD8 inotify 仍打开但 watch 已自动消失。无 lazy/force、无 PID1 再 exec、无替代 reboot。映射连续是强证据，不是 syscall tracing。

N07 的 RPC/实际停止分离在 N08 再次成立；RC10 也出现于 RAM B 架构，支持 ubusd 通道关闭与应答竞争，而非 A/B ELF 来源必然差异；未捕获底层消息先后。无 respawn 仅限实际观察窗口。

## 3. Storage-control 独立机制

overlay、squash、ext4 普通卸载，loop0 detach poll1 并 ENXIO；loop1 仍绑定 overlay.img inode4 flags0，验证 backing dev/inode；FAT VFS/SB RW/RW。直接 mount(MS_REMOUNT|MS_RDONLY) rc=-1 errno16 EBUSY，FAT 保持 RW/RW。解除 loop1 poll1 后 FAT RO/正常卸载，QEMU0；N08_FAT_BUSY_WITH_RW_LOOP=YES，Q05_STORAGE_RELEASED=YES，N08_OFFLINE_INTEGRITY=YES，N08_CASE_COMPLETE=YES。无需 procd 的独立对照证明 RW backing file 引用在该平台阻止 FAT RO；不能把 EXT4 umount 等同于 loop detach。

## 4. Host 独立离线证据

两组 fsck.fat -n RC0，3 files 39129/129022 clusters；e2fsck -f -n RC0，native 28/4096 files 1308/4096 blocks，control 15/4096 files 1295/4096 blocks；dumpe2fs state clean，无 needs_recovery。mcopy 提取原 SquashFS 和 EXT4，debugfs 提取 /upper/n08-marker，内容为 "N08 persistent ARMv5 marker\n"，运行期 marker 两路径 SHA256 027b1db8a6580bdfb347f399dd8b9395ef559402c9492a9ee5ea5fda4648b9cc；离线 cmp 与预期一致。原 SquashFS 逐字节不变，SHA256 6e7b504e77ef2f9cf076b5b10aa36304eb9e5faa330daf98eeb7ba9b6fbe6bdf。两组最终 initramfs 与 host 未使用的 EXT4 模板通过 immutable SHA 验证。允许 FAT 与实际 EXT4 内容变化。

|对象|Native SHA256|Storage-control SHA256|
|---|---|---|
|FAT before|608cbe35e0ed58dfbea95d068e8062a7c5941e847ecb057fc710a2caf2afcec3|e8cf412788a690aa32cebb3b93824ca9168aba16db0a32ff8b7a8ccb5570a33f|
|FAT after|756cfe89ba493b5f2f1d3396538bc8bd4d689ef89c955bc3f1662958d9bae732|e90812dea05fcf2c497d4534b5ffc475029ff09ab8abe1452d5f7ce712abcb13|
|EXT4 before|c007dee62d5ee0d861b417acbbfa705bd39bdae9eccc9ea55facf38aec06ae2b|a1851230dfb4d000915e955fe6d4d9161ec6cfe173db829d97e5507c1e70c291|
|EXT4 after|94078eb7b9df3f9d5d9aaf038320fa8dd7885ed445adb5a9e9b6c7d578a1a029|b8158c3a6c930089b9cacf758db8ed02e3f3a39d7bc7341b4a774ad95c204203|

## 5. 时间和资源

N08_K_HELPER_SECONDS=2.351，quiet2.082s，差值约0.269s 包含所有剩余 helper 操作而非单独存储拆解。Runner 串口接收时间 UTC 08:33:50.453 K入口、52.921 storage released、52.965 K complete、55.980 reboot；入口至 complete 约2.512s（接收时间近似，不是严格 Guest 计时）。原版 K run_timeout15s/cancel_timeout10s；物理 USB 大量脏页及慢 I/O 不可由本轮推导。

PID1 VmSize1224/RSS960/RssAnon128/RssFile0/RssShmem832/PSS960 KiB；Guest MemAvailable106796/Shmem3156 KiB。RAM bin2244/sbin84/lib796 KiB 合计3124 KiB（约3.05MiB，含实验静态辅助程序，并非正式净开销）。

## 6. 交付物和边界

|Artifact|ZIP bytes|SHA256|expires UTC|
|---|---:|---|---|
|[native 16501198241](https://github.com/SiliCAT/pogowrt-root/actions/runs/48745761434/artifacts/16501198241)|26537825|6e98151294c3b33effd181ab27aa6ae7c13593a8b2be8a7394bf42ba983e339f|2027-01-10T08:33:57Z|
|[storage-control 16501213201](https://github.com/SiliCAT/pogowrt-root/actions/runs/48745761434/artifacts/16501213201)|26475728|f8ac695b722a6e7c7320d602ff1202cd86b1cb3e1e94baf199318b2fecb813bd|2027-01-10T08:33:59Z|

依据实际 job logs 及 artifact metadata，未独立下载 ZIP 复算；证据包有保留期限。已知最小环境 cgroup、glob /lab/init.d/ubus、ubus 初次连接重试及虚拟 NOR suspend warning 非阻断。N08.01–10 已验收，通用 ARMv5 无 procd 源码补丁的联合可行性闭环成立；不是原始发行版全量服务、不是物理 PogoPlug 或实际 USB cache/断电测试，不证明异常关机安全。后续 P03.08 真实 Orion WDT、F07 独立实验机验证、较大负载及超时/故障策略；F05.04.06 procd 补丁备用路线暂缓。正式设计文档另行本地审阅，不在本次 Git 归档范围内。

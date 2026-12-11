# N05–N06 实测归档：原版 procd A/B 及 XATTR 补全闭环

2026-12-11，三轮独立 A/B，均用 OpenWrt 25.12.0 arm_xscale 原版 procd SHA256 8cdb52b93c4a70d138e4fd397f9e3e6a2ad8268c6257790be9c8ffd4a104f45a，源码 2881a59f304326cf0a71c849738d052ba317b4cb；原 SquashFS 6e7b504e77ef2f9cf076b5b10aa36304eb9e5faa330daf98eeb7ba9b6fbe6bdf。128MiB ARM926 QEMU Versatile PB，RO FAT/RO loop/RAM upper。

- 第1轮 [48733359964](https://github.com/SiliCAT/pogowrt-root/actions/runs/48733359964) commit aa3e709：A/B 均 switch_root 成功（tmpfs18 dev0:16），OverlayFS failed to set xattr on upper，rm hotplug.d 子目录 EIO，未 forward pivot/procd，QEMU124，磁盘 SHA OK、FAT fsck0。Linux6.12.71 fs/Kconfig TMPFS_XATTR default n；overlayfs/dir.c ovl_set_opaque noxattr -> EIO。A artifact16496043612 B16495968938。
- ec42186 仅 CONFIG_TMPFS_XATTR=y。内核 [48735025004](https://github.com/SiliCAT/pogowrt-root/actions/runs/48735025004) config requested/actual y，zImage4118472B (+608)，SHA 582e6dead1232dda4d56f84d24e2ecc1e19c77dc0b354728c67f92c4003c9d30；DTB c206bc0262f5573d19b640473b989c6b72a35b3171c70ff33add562e951cd216 unchanged；config e267b8435dacbc94ed6c082bf80b6a2a6db85694d118b78679306785f032327d。kernel artifact16497060495 4129716B ZIP sha256 4e00ee852155b965a6e7376fd292b058c0bcc289c912d599a5226d2877f47757；Q03–06 regression [48735823040](https://github.com/SiliCAT/pogowrt-root/actions/runs/48735823040) success，both fsck0，marker and original squash cmp，Memory120260K/131072K unchanged，code6079K vs6078K。artifact16496820795. d55f4e0 仅更新三行固定内核输入。
- 第2轮 [48736893807](https://github.com/SiliCAT/pogowrt-root/actions/runs/48736893807) commit d55f4e0：XATTR EIO 消失，A/B forward pivot 和原版 procd/service start 成功；A map_files 3 个低地址带前导零 ENOENT（004d8000-004eb000 等），其他23段通过，procd exe 正确，未执行服务删除。B 26 RAM 段/9 ELF、service stop/K/reboot 成功。A/B QEMU0/磁盘 SHA/FAT fsck0。A artifact16497751512 B16496652804。Linux fs/proc/base.c dname_to_vma_addr 拒绝前导零，readdir %lx-%lx；4462a0c 仅修 audit-maps.c 解析数值/完整性/顺序，保留身份核验。
- 第3轮 [48739784315](https://github.com/SiliCAT/pogowrt-root/actions/runs/48739784315) commit 4462a0c，A job149828913494 B149828913953 均 success。固定 kernel/固件/内部 SHA OK，audit-maps SHA 两组 8aa11fd65172eb8cfb111ee9a9120d1432ecb9e304de4d48c2931a7caa475d3b。原生 coldplug/ubusd PID74 user/group ubus、system info/service API、S10、labprobe PID82 PPid1、delete/exit、K10、reboot syscall、QEMU0、disk SHA unchanged/FAT fsck0、N_AB_CASE_COMPLETE=YES。

## 第3轮文件映射与身份

A 26 live/0 RAM/0 other/0 unavailable；B 0 live/26 RAM/0 other/0 unavailable；9/9物理 ELF（musl loader=libc）。A raw maps 0:17, map_files stat 0:19；B both0:16。A exe /sbin/procd dev0:19 ino665，B /.lab-runtime/lib/ld-musl-arm.so.1 dev0:16 ino16，comm 分别 procd/ld-musl-arm.so.；两组 root/cwd overlay 0:17 ino2，单线程。物理 inode A/B：procd665/18 libc498/16 libubox505/10 libubus506/9 json-c767/12 blobmsg497/15 json_script501/11 udebug786/8 gcc_s500/13。A 低地址004c3000-004d6000,004d6000-004d7000,004d7000-004d8000 成功 stat。B 全部 file-backed maps 地址/设备/inode 与 RAM 预期一致；没有旧根文件映射。

|指标 KiB|A|B|
|---|---:|---:|
|VmSize|1224|1224|
|RSS|956|960|
|RssAnon|128|128|
|RssFile|828|0|
|RssShmem|0|832|
|PSS|428|960|
|Guest Shmem|2548|2548|
|MemAvailable|107496|107572|

du RAM bin1612/sbin84/lib796 KiB=2492，含辅助静态工具；两组均预置，不能推导正式部署净增量；PID1 B PSS较大，独立 RAM 文件非普通可回收文件缓存。

## 非 ELF 引用

RAM18 0:16，FAT19 8:0 RO、SquashFS20 7:0 RO；overlay23 0:17，原 /dev24 0:6 coldplug 后新 tmpfs24 0:20（ID复用），devpts28 0:21；proc25/sys26/tmp27 均 overlay 子挂载，RAM 原 dev15/proc16/sys17 保留。FD0–2 console mnt24 ino39 dev0:20；FD3 epoll,4/5 pipe,6 netlink,7 Unix socket,8 inotify,9 Unix socket。inotify wd1 ino:14(hex20) sdev:11(hex17) mask:3c0 (create/delete/move from/to)，监视对象具体路径未实证，不推断必然阻塞 umount。无 WDT FD、无 udebug 独立 file map；不代表生产环境。A/B cgroup add failed、/lab/init.d/ubus glob failed、B首次 ubus connect retry 后成功、虚拟 NOR flash warning；未跑完整 OpenWrt 服务。无 reverse pivot、无持久化 RW chain 验收。

Artifact A [16498184149](https://github.com/SiliCAT/pogowrt-root/actions/runs/48739784315/artifacts/16498184149) 22938209B ZIP sha256 3bf71a616864ee3b93182388509422a64759dcb656af3b59864118b97ccbaefa expires2027-01-10T07:52:16Z；B [16498696861](https://github.com/SiliCAT/pogowrt-root/actions/runs/48739784315/artifacts/16498696861) 22938175B ZIP sha256 6461aec2fcd76d2d2397ff923920eafe5ff79bd9e24aceea525af07dbbfe928a expires2027-01-10T07:52:21Z。依据工作流实际日志和 Artifact metadata，未独立下载复算。N05–06 正式收尾，R01–06 闭环；下一步 N07 并行机制和 native A/B reverse pivot。

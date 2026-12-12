# F06.03 — 首次物理启动、运行期及 Watchdog 稳态证据收尾

日期：2026-12-12。依据操作者回传的 B01 完整串口、B02 稳态输出、B03 补充身份/持有者及 observer 原始采样；本文件为整理证据，不是原始日志全文。前置 [物理准入](f06-02-physical-admission.md)、[操作底本](f06-03-physical-first-boot.md)、[历史 Watchdog](evidence-p03-08-physical-watchdog.md)。当前物理候选仍为 F06.02，未替换为 pogowrt-lab。

## B01 正向启动（实测）

实际启动介质 USB2 BOT JetFlash Transcend，/dev/sda1 8:1，DOS 第一分区 1048576 sectors；MMC 初始化失败后 USB 加载 /openwrt/lio-uImage 7971083 bytes，uImage checksum OK。Linux 6.12.71 ARMv5TE/armv5tel、Cloud Engines PogoPlug Series 4，物理128MiB；cmdline console=ttyS0,115200 rdinit=/sbin/sd-init pogowrt.boot=usb pogowrt.exitrd=physical-lab。DT compatible cloudengines,pogoplugv4、marvell,kirkwood-88f6192、marvell,kirkwood。sd-init 01–07 完整，BOOT 先 RO，EXITRD_PHYSICAL_LAB_ADMITTED；Bootstrap、runtime、support 文件和 RootFS 校验均 OK。早期 loop0/1 及 ext4/squashfs/overlay、CRC32C READY；switch_root 到 32MiB tmpfs Management Root；stage2 重查能力，双 Loop 组装成功。verify-live 22 rows / differences=0 / plan_errors=0；10 个 ELF Bind 和 mount_root Bind、正向 pivot、原生 init exec；preinit mount_root rc=0，原生 procd 正常启动，串口 root Shell。

关键内核单调时间：sd-init 3.149s，USB 磁盘 5.614s，loop 模块21.638s，loop0容量25.101s，EXT4 mount27.365s，native init console28.322s，preinit31.302s，procd early38.562s，procd init39.411s，常规模块43.060s，bridge初始化约58.780s。loop加载至init约6.684s，不是整个夹心层耗时。EXT4 ordered data mode。未见 bootstrap/stage2 error、异常复位或挂载失败；U-Boot EHCI timeout 后恢复、MMC/IDE 探测失败、通用 /boot/uImage 不存在后专用路径成功。RTC 未走时、NAND UBI magic、fw_env.config/NVMEM 缺失、树外模块 taint、无 urandom seed、preinit LVM FD3 继承告警均记录；不因本次启动成功而推定这些问题已修复。

## B02 稳态架构（实测）

OpenWrt 25.12.0 r32713-f919e7899d。PID1 /sbin/procd，root=/、cwd=/（B03 补齐），UID0、单线程 S、VmRSS936KiB，RssAnon160、RssFile0、RssShmem776KiB。十个 ELF Bind 路径及 wrapper 均与 Management Root 文件 dev/inode 一致；不是复制十份 tmpfs。实际 mountinfo：

| 对象 | Mount ID | major:minor | 属性 |
|---|---:|---|---|
| /.exitrd | 17 | 0:17 | tmpfs RW size=32768k |
| /.exitrd/storage/boot | 16 | 8:1 | vfat RW |
| /rom | 18 | 7:0 | squashfs RO |
| /overlay | 19 | 7:1 | ext4 RW |
| / | 22 | 0:18 | overlay RW |

storage.state = 16 8:1 18 7:0 19 7:1 22 0:18；与 B01 和稳态 mountinfo 一致。loop0 backing /.exitrd/storage/boot/openwrt/pogowrt.squashfs ro=1，loop1 backing /.exitrd/storage/boot/openwrt/overlay.img ro=0，B01 容量 9712/524288 sectors（loop1=256MiB）。Management proc/sys/dev mount 13/14/15；Live proc/sys/dev/tmp 34/35/38/39，/sys 同 superblock 0:15，非独立 PID namespace。Mount_root dev17 inode11，ELF Bind mount24–33；十份 dev=17 的 inode 顺序27,28,29,30,31,32,34,35,39,40。

PID1 maps 9 个 ELF 实体、26 个映射区段，904KiB 虚拟映射长度（不是 RSS）：procd inode35 84KiB；libc 28 564KiB；libgcc_s 29 60KiB；libblobmsg_json 27 16KiB；libjson_script 30 16KiB；libubox 31 60KiB；libubus 32 28KiB；libjson-c 39 60KiB；libudebug 40 16KiB。全部 maps 设备号 00:11（十六进制，0:17 十进制）与相应 stat inode 一致；原生 /sbin/init inode34 仍 Bind，但 exec 后不在 PID1 当前映射。另有 FD7 /tmp/shm/udebug.GPkGOa (deleted)，00:19 即0:25，inode23，两个共享映射84+64=148KiB（非 ELF，虚拟映射长度）。PID1 FD0/1/2 console、3 watchdog、4 eventpoll、5/6 pipe、7 udebug、8/9 socket、10 inotify、14/16 pipe。inotify/其他 FD 及实际服务 namespace 退出引用尚待收尾验证。不能以 ELF RAM 驻留推定全部旧根引用已释放。

内存快照：MemTotal118624KiB，MemFree72820，MemAvailable61572，Cached28952，Shmem4220，Slab6876，Dirty/Writeback0，Swap0。Management Root df 32768 total/4020 used/28748 available（3.9258MiB，3.39% MemTotal），/tmp 200KiB；df 各 Bind 行为同一 tmpfs，不累加；4020+200 与 Shmem4220 吻合但非原子采样。无净增量 A/B 或峰值证据，不将 tmpfs 占用当作所有 ExitRD 开销。稳态文件系统实际注册 vfat/ext4/squashfs/overlay 等；loop/ext4/jbd2/mbcache/vfat/fat 模块已加载。CRC32C /proc/crypto: crc32c-generic, module kernel, selftest passed, internal no, type shash, refcnt4；与早期/Stage2 READY 相符。ubus 服务观察到 ubusd/urngd/logd/dropbear/netifd/ntpd running，urandom_seed exit_code0；ntpd jail 配置存在，不等于实际 namespace 已审。

## 网络实例调整（不替换冻结输入）

初始 br-lan 172.16.16.1/24、NO-CARRIER；与生产实例冲突。拔网线时通过串口 uci set network.lan.proto=dhcp、uci -q delete network.lan.ipaddr、uci commit network、network reload；确认原静态地址消失后接网。1000Mb/s full duplex，ifstatus up true、IPv4 172.16.16.223/24，DHCP server/DNS 172.16.16.251，default via 172.16.16.250，172.19.19.0/24 via 172.16.16.251，lease43200s，NTP通告172.16.16.249。此为当前 upper 实例变更，不是新配方实机验收。新 [pogowrt-lab](../../../images/pogowrt-lab/README.md) L01–L07 已独立静态审核，L08 延期。root 无密码告警见首启，远程认证现状未独立核对；仅可信实验网络，避免生产存储业务。

## B03 新旧 Layout Watchdog 对照（实测）

B03.01/02：PID1 FD3 -> /watchdog，fsdev23 inode24 rdev10:130 (a:82)，fdinfo pos0 flags02400001（八进制）mnt_id37 ino24；37 不在可见 mountinfo。当前 /dev/watchdog fsdev24 inode28 rdev10:130；/dev/watchdog0 fsdev24 inode31 rdev252:0 (fc:0)。扫描 /proc/[0-9]*/fd/* 两个 rdev 仅发现 PID1 FD3；限本次观察时刻，非全系统永久唯一保证。启动 LVM FD 继承没有观察到稳态残留。

B03.03：复用 Artifact16550388448，watchdog-observe SHA256 e1104248bf5febc5b0c8752f6c1852da625ea655250589f212cd3b520734f0fc，现场 sha256sum OK。Target PID1 FD3 rdev10:130 fsdev23 inode24；Orion Watchdog options0x00008180 firmware0；实际 GETTIMEOUT25s，ubus running/30/5/magicclose false。16次 GETTIMELEFT：

```text
00 2963.223 21
01 2964.223 20
02 2965.224 24
03 2966.224 23
04 2967.224 22
05 2968.224 21
06 2969.225 20
07 2970.225 24
08 2971.225 23
09 2972.225 22
10 2973.226 21
11 2974.226 20
12 2975.226 24
13 2976.226 23
14 2977.227 22
15 2978.227 21
```

15.004s窗口，三次20→24重载观测，同相位采样间隔5.001/5.001s；observer rc=0、OBSERVER_RC=0。退出后 ubus 和 FD3 fsdev/inode/rdev/mnt_id/flags 均不变。与 P03.08 旧 Layout 的25s/30s/5s、20–24s、5.001s 间隔及唯一观察到的 FD3 持有者一致；不同启动的 inode 不能证明跨启动对象同一性。采样窗口内未见异常；不证明最大实际未喂狗间隔、反向切根/慢I/O/最终原生请求时连续性，或失败维护可无限等待。25−5≈20s 仅理想估算，不是强制退出预算。正常稳态无新增 feeder、timeout 修订、FD 接管或驱动补丁的实测必要性。

## 收尾与证据缺口

B01 正向启动、B02 稳态架构、B03.01–04 Watchdog 身份/持有者/计时/对照归档完成；F06.03 观察研究 CLOSED。D01/D02 工作机下载 ZIP/四件最终文件独立摘要、初始 overlay 摘要、离线 e2fsck/fsck.fat 记录、恢复介质实际确认尚未回传。B01 内部 RootFS/Bootstrap 校验与 U-Boot checksum 不替代完整 D01/D02；不可补造初始 clean 证据，运行中禁止直接 fsck。B04 准入条件保留 OPEN，F06.04 仅进入方案/只读能力预检，不授权实际退出。没有实机反向切根、存储释放、原生 reboot、离线一致性或重复启动证据。保持当前机器运行，不修改代码/产物，不合并 main。

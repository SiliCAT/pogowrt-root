# F06.03 — PogoPlug V4 实验介质部署与首次启动验收底本

日期：2026-12-12。性质：隔离物理实验操作底本；只准备与启动，**不执行关机/重启实验**。前置：[F06.02 收尾归档](f06-02-physical-admission.md)、[F06.01 Watchdog](audit-f06-physical-watchdog.md)、[P03.08 历史基线](evidence-p03-08-physical-watchdog.md)。本文件保留原始操作底本；B01–B03 实测收尾见 [物理运行期证据](evidence-f06-03-physical-runtime.md)，D01/D02 缺证及退出准入另见该归档。

## D01 — 固定输入

下载并分别解包三件 Artifact：

| ID | 取用文件 | FAT 内相对路径 |
|---|---|---|
| [16514721130](https://github.com/SiliCAT/pogowrt-root/actions/runs/48757046846/artifacts/16514721130) | openwrt/lio-uImage | openwrt/lio-uImage |
| [16601085109](https://github.com/SiliCAT/pogowrt-root/actions/runs/48936200282/artifacts/16601085109) | pogowrt/pogowrt-root-aligned.squashfs | openwrt/pogowrt.squashfs |
| [16603610254](https://github.com/SiliCAT/pogowrt-root/actions/runs/48942724866/artifacts/16603610254) | boot/init、boot/exitrd-bootstrap.tar.gz | 原路径 |

第三个 ZIP 的 README.txt 与 SHA256SUMS 保留在工作机；不是 FAT 必需启动文件。先在解包目录校验 Layout 自带 SHA256SUMS，再按下面的冻结摘要校验最终文件。实际介质文件应与构建日志完全一致。

```text
cb27d9ccc3982fc660b361b0de1efded18993cc510b8119fce1c6b89d678077c  openwrt/lio-uImage
322f31850a71fc2a83b45076a08520f5d42f1762957435932b35f4b783c72f9a  openwrt/pogowrt.squashfs
80435fe6c366af3a80700f6df37aa797ab07e5a517d21fc14e71356ef2c68829  boot/init
7fc314bb9549385d92f70e752fda42748de5f286e07f1e309168ad93880c33b0  boot/exitrd-bootstrap.tar.gz
```

将上面四行保存为工作机 manifest，站在 FAT 挂载根执行 sha256sum -c /绝对路径/manifest。ZIP 摘要见 F06.02，下载后另复算。禁止误用普通 PogoWrt RootFS、旧 Layout、QEMU 交付包。

## D02 — 介质准备（工作机，未启动实验机）

独立 V4、独立新 FAT 分区（LABEL=BOOT，vfat）、独立可恢复旧启动介质、可靠串口。生产存储和网络隔离；确认设备身份后才操作，不复用旧 upper、不写 NAND、不改 U-Boot 持久环境。只在工作机上创建新 EXT4 普通文件，大小由操作者按实际空间选择（例如 256 MiB，仅实验建议，不是固定规范）：

```sh
# 在工作机临时目录创建新文件；若已经存在则停止。
test ! -e overlay.img && test ! -L overlay.img &&
    (set -C; : > overlay.img) &&
    truncate -s 256M overlay.img &&
    mkfs.ext4 -F overlay.img &&
    e2fsck -fn overlay.img
```

仅在确认上述新文件为空白实验镜像后使用；任意非零返回停止，不拿旧镜像继续。复制到 FAT 的 openwrt/overlay.img；stage2 自行建立 p1-root/upper 和 work，无需预建。工作机应先用 blkid/lsblk 人工识别新介质，禁止默认 /dev/sda1；格式化分区命令不在此给出。最终相对目录：

```text
BOOT (FAT)
├── boot/
│   ├── init
│   └── exitrd-bootstrap.tar.gz
└── openwrt/
    ├── lio-uImage
    ├── pogowrt.squashfs
    └── overlay.img
```

若既有 U-Boot 启动使用 uEnv.txt，则保持其原有位置、加载地址、console、内核启动方式，只作下一节实例参数调整。检查 FAT 可用容量，校验四件文件和 overlay.img 的复制前后 SHA256；记录新 EXT4 初始摘要、e2fsck -fn 结果。sync、正常卸载，离线 fsck.fat -n <已确认且未挂载的实验分区>，确认无错误/dirty；如不干净，停止并在工作机另行处理，禁止已挂载修复。保留初始镜像或备份。以上通过才准许一次启动。

## D03 — 启动参数（实例配置）

在已有有效 bootargs 中仅增加一个精确 token：

```text
pogowrt.exitrd=physical-lab
```

sd-init 默认 USB；可显式指定 pogowrt.boot=usb 或 pogowrt.boot=mmc，不能重复。若需要消歧，使用 pogowrt.boot_uuid=XXXX-XXXX（实际 FAT UUID）；不能猜值。首次优先沿用历史实测 USB2 BOT 启动路径作为单变量基线，但不将此约束写入通用 Layout。MMC/USB3 另行实测。保持 U-Boot 的其他参数及启动方式原样，禁止 saveenv、刷写 flash。Guard 需要真实 NUL 分隔设备树兼容项 cloudengines,pogoplugv4。未获实际参数/介质确认前不执行启动。

## B01 — 串口启动基线

全程串口记录（包含 U-Boot）。按顺序观察：

```text
[sd-init 01/07] ... [sd-init 07/07]
EXITRD_BOOT_SOURCE
EXITRD_PHYSICAL_LAB_ADMITTED
EXITRD_EARLY_LOOP loop0 ...
EXITRD_EARLY_LOOP loop1 ...
EXITRD_EARLY_FS ext4 registered
EXITRD_EARLY_FS squashfs registered
EXITRD_EARLY_FS overlay registered
EXITRD_EARLY_CRC32C_READY
EXITRD_EARLY_CAPABILITIES_READY
EXITRD_BOOTSTRAP_SWITCH_ROOT
EXITRD_T01_MANAGEMENT_ROOT
EXITRD_STAGE2_CRC32C_READY
EXITRD_STAGE2_CAPABILITIES_READY
EXITRD_STATIC_ANCHORS_READY
EXITRD_LIVE_CONSOLE_READY
EXITRD_WRAPPER_BIND_READY
EXITRD_RESIDENCY_COUNT=...
EXITRD_T02_FORWARD_PIVOT
EXITRD_NATIVE_INIT_EXEC
```

保存原生 OpenWrt preinit/procd 服务启动至串口登录的完整日志。任意 BOOT 识别冲突、BOOTSTRAP_ERROR、STAGE2_ERROR、异常复位、文件系统错误均停止推进并保留串口；不强行重复启动、不禁用 Watchdog、不擅自执行修复。

## B02 — 原生系统及挂载只读观察

串口 root 登录后先不接生产网络（历史 IP 172.16.16.183 并不自动属于新 upper）；只读检查，确认 IP 冲突前不接网。保存原始输出，不以单个 marker 替代实际状态。

```sh
echo '===== Identity ====='
uname -a
cat /etc/openwrt_release /proc/cmdline
tr '\000' '\n' </sys/firmware/devicetree/base/compatible
readlink /proc/1/exe
readlink /proc/1/root
readlink /proc/1/cwd
echo '===== Mounts ====='
cat /proc/1/mountinfo
cat /.exitrd/exitrd/storage.state
echo '===== Loops ====='
for n in loop0 loop1; do
    cat "/sys/class/block/$n/dev"
    cat "/sys/class/block/$n/loop/backing_file"
    cat "/sys/class/block/$n/ro"
done
echo '===== Capabilities ====='
cat /proc/filesystems /proc/modules /proc/crypto
echo '===== Residency ====='
cat /proc/1/maps
ls -l /proc/1/fd
cat /.exitrd/exitrd/residency.list
while IFS= read -r p; do
    stat -L -c '%d:%i %n' "$p" "/.exitrd$p"
done < /.exitrd/exitrd/residency.list
echo '===== Runtime ====='
cat /proc/meminfo
cat /proc/1/status
df -k
ip -4 addr show
ubus call system board
ubus call service list
dmesg
```

人工核查：PID1 为原版 /sbin/procd；Live Root 为 overlay，/.exitrd 独立 tmpfs，FAT 在 /.exitrd/storage/boot 且 RW（早期为 RO），/rom 对应 RO Loop0，/overlay 对应 RW Loop1；Loop backing 分别是冻结 SquashFS 和新 EXT4；storage.state 与 mountinfo 一致。/sbin/mount_root 与 RAM support/mount_root bind；residency.list 每项 dev/inode 对应，PID1 实际 maps 的 ELF 来源需复核（OverlayFS maps 设备号可能与 map_files 不同；非 ELF 如 udebug 单独分类），不要求全部 mmap 均为 ELF。核对真实文件系统/CRC32C 注册与资源、日志、网络及服务状态。若某条命令不存在记录错误，不擅自安装。必要时在下一轮设计专项审计。此步骤不构成完整退出验收。

## B03 — 新 Layout 的 Watchdog 稳态基线

只在 B01/B02 稳定且 PID1 FD3 为实际 watchdog 字符设备（rdev 10:130）时，先记录：

```sh
ubus call system watchdog '{}'
readlink /proc/1/fd/3
stat -L -c '%d:%i %t:%T %F' /proc/1/fd/3
cat /proc/1/fdinfo/3
```

使用已验收 [watchdog-observe Artifact16550388448](https://github.com/SiliCAT/pogowrt-root/actions/runs/48836325431/artifacts/16550388448)，程序摘要 e1104248bf5febc5b0c8752f6c1852da625ea655250589f212cd3b520734f0fc。人工传输到 /tmp，校验后前台运行一次，记录 RC 与全部 16 个采样；程序结束后重复上面的 FD 与 ubus 检查。

```sh
cd /tmp
printf '%s  %s\n' e1104248bf5febc5b0c8752f6c1852da625ea655250589f212cd3b520734f0fc watchdog-observe | sha256sum -c - &&
    chmod 0755 watchdog-observe &&
    ./watchdog-observe
echo "OBSERVER_RC=$?"
```

不直接打开 /dev/watchdog，不使用 SET/KEEPALIVE，不改 timeout，不并发退出，不让 observer 常驻。若 PID1/FD3 身份变化或采样失败，记录并停止。历史 25s/5s、20–24s 仅作比较，不是此次期待值或关机安全保证。实机退出窗口观察方案另行审核。

## B04 — 交接与停止点

回传 D01/D02 摘要与离线检查、实际 bootargs、B01 完整串口、B02/B03 原始输出。此阶段只准准备与一次正常启动并观察，**禁止直接调用 /.exitrd/exitrd/support/exitrd reboot 或原生 reboot/halt/poweroff 来做实验**；保持实验机稳定运行直至下一轮审核。没有自动启动退出。若发生异常或必须紧急断电，记录状态，由现场操作者依实际安全条件处理，不保证已 clean。

2026-12-12 更新：B01–B03 正向启动、稳态架构与 Watchdog 观察已完成并归档；D01/D02 工作机原始摘要、离线 clean 基线仍未回传，B04 交接条件尚未全部满足。F06.03 观察业务收尾，不视作无条件物理退出准入。进入 [F06.04 观察方案设计](f06-04-physical-exit-plan.md)，实际退出须另行审核批准。未改生产机、不合并 main。

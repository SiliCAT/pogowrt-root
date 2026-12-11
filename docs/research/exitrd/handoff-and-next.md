# F05 — procd 交接与后续研究

## 精确源码底本（F05.01）

实机软件包 procd-2026.02.20~2881a59f-r1，base-files-1~f919e7899d。已核查 [OpenWrt 配方](https://github.com/openwrt/openwrt/blob/f919e7899d/package/system/procd/Makefile) PKG_RELEASE=1、PKG_SOURCE_DATE=2026-02-20、PKG_SOURCE_VERSION=2881a59f304326cf0a71c849738d052ba317b4cb。仓库构建工作流另固定 v25.12.0 对应 OPENWRT_COMMIT=4da53efc2fe744601e6189492dbd06b8930d72b8；两处身份需在正式构建审核中核对，不据此断言实机二进制等同于未经补丁的上游代码。尚未审核全部打包补丁及二进制身份。

源代码（固定提交）：
- [state.c](https://github.com/openwrt/procd/blob/2881a59f304326cf0a71c849738d052ba317b4cb/state.c)、[inittab.c](https://github.com/openwrt/procd/blob/2881a59f304326cf0a71c849738d052ba317b4cb/inittab.c)：procd_shutdown 保存事件，STATE_SHUTDOWN 跑 shutdown 脚本，rcdone 推进至 STATE_HALT；SIGTERM、sync、sleep 1、SIGKILL、sync、sleep 1，perform_halt 负责最终事件。候选交接点为最后一次进程清理后、perform_halt 前。kill 与等待不保证所有引用均释放。
- [sysupgrade.c](https://github.com/openwrt/procd/blob/2881a59f304326cf0a71c849738d052ba317b4cb/sysupgrade.c)：chroot(prefix)、清除 watchdog FD_CLOEXEC、设置 WDTFD、exec /sbin/upgraded；证明原生 PID1 交接存在。
- [upgraded/upgraded.c](https://github.com/openwrt/procd/blob/2881a59f304326cf0a71c849738d052ba317b4cb/upgraded/upgraded.c)：自身保持 PID1，启动 stage2 子进程，返回后 reboot(RB_AUTOBOOT)；不适合直接借用为通用关机入口。
- [system.c](https://github.com/openwrt/procd/blob/2881a59f304326cf0a71c849738d052ba317b4cb/system.c)：sysupgrade 入口先验证固件，停止服务，再交接；不得用绕过固件验证的方式实现 ExitRD。
- [watchdog.c](https://github.com/openwrt/procd/blob/2881a59f304326cf0a71c849738d052ba317b4cb/watchdog.c)：默认 timeout 30、frequency 5、magicclose false；WDTFD 交接；watchdog_init 采用 ioctl 设置 timeout、定时 write X；停止时可按 magicclose 配置写 V 后 close。硬件是否支持安全停狗仍需确认。
- [initd/early.c](https://github.com/openwrt/procd/blob/2881a59f304326cf0a71c849738d052ba317b4cb/initd/early.c)、[initd/init.c](https://github.com/openwrt/procd/blob/2881a59f304326cf0a71c849738d052ba317b4cb/initd/init.c)、[initd/preinit.c](https://github.com/openwrt/procd/blob/2881a59f304326cf0a71c849738d052ba317b4cb/initd/preinit.c)：early 建立 tmpfs /dev；init 调用 watchdog_init(1)，spawn_procd 以 WDTFD 跨 exec 传递。与实机隐藏挂载 FD 相符，但尚不能唯一确认其最初 mount 实例。

实机 /lib/upgrade/common.sh 的 libs/install_file/install_bin 用 ldd 收集路径、复制链接及目标；stage2 的 supivot 使用 bind、move、pivot_root，随后 exec RAM shell；原生收尾包含 umount -l /mnt、losetup -D。do_stage2 涉及固件写入、配置复制、强制 reboot。只继承机制思想，不直接执行升级或全局清理。候选方案：最小 procd 关机交接补丁，保持存储算法独立；未实施，未批准最终方案。

## F05.02 — watchdog 实机观察（2026-12-10）

ubus call system watchdog '{}' 返回 status=running, timeout=30, frequency=5, magicclose=false。PID1 FD3 -> /watchdog；fdinfo pos=0 flags=02400001（八进制，含 O_CLOEXEC）mnt_id=22 ino=24；stat DEV=14（十六进制，0:20）RDEV=a:82（十六进制，10:130）MODE=600。/dev/watchdog 10:130，/dev/watchdog0 252:0。驱动 /sys/bus/platform/drivers/orion_wdt；dmesg Initial timeout 25 sec；init/procd 均有 watchdog 启动记录。sysfs 属性循环没有取得 identity/state/status/timeout/timeleft/nowayout 值，因此真实硬件当前 timeout、剩余时间及停狗能力尚未证实。

PID1 mountinfo：boot ID16 8:1；rom ID17 7:0；overlay ID18 7:1；根 ID21 0:17；proc ID13；sys ID14；/tmp ID24 0:22；/dev ID23 0:21。FD mnt_id=22 在可见挂载表中不存在，且设备号不同于当前 OverlayFS 和 /dev，提示启动早期隐藏或脱离可见树的挂载引用。与原生 init 早期 watchdog FD 跨 exec 传递机制相符；不能据此断言具体来源、挂载已销毁或一定不会阻碍收尾。进程清单还含 ubusd、urngd、logd、dropbear、netifd、ujail/ntpd、登录 shell 与内核线程；真实进程及其他 namespace 的释放未验证。

不打开 watchdog 节点、不停止、不改变 timeout 或 magicclose。仅进一步只读检查 sysfs 属性、内核配置、驱动及实际 FD，必要时审核 ubox/procd 运行时。注意 procd 软件报告值不等于硬件 ioctl 已成功。不能靠固定 30 秒窗口假定可安全收尾；阻塞 I/O 期间仍需可靠喂狗，异常路径及 halt 后 watchdog 行为要设计和验收。

## 续研顺序

| 阶段 | 内容 | 当前证据状态 |
|---|---|---|
| L07 A–E | 原问题及独立引用机制 | 已取得实验结果 |
| F01–F02 | ARMv5 能力与 RAM Runtime | 已取得实测结果 |
| F03–F04 | Namespace 根切换与完整模拟收尾 | 已取得实测结果 |
| F05.01 | 精确版本 procd 源码 | 已核对上游及配方，补丁未审 |
| F05.02 | watchdog | 实机状态已采集，硬件能力未确认 |
| F05.03 | PID1 交接契约 | 待设计 |
| F05.04 | 最小补丁及构建验证 | 待开展 |
| F06 | ARMv5 完整内存成本、真实 RO Loop 与资源顺序 | 待开展 |
| F07 | 实验机正常关机/重启及离线 FAT/EXT4 与指纹 | 待开展 |
| G / L08–09 | 正式收敛、故障验收与归档 | 待开展 |

F05.03 先设计：固定受控 RAM 入口、模式与身份检查；正常 shutdown 脚本保留 proc/sys/dev/console、RAM 根及所需存储挂载；不得让当前 K90umount 提前破坏交接环境；明确 FD 保留白名单、CLOEXEC、watchdog 交接及喂狗机制、实际进程/挂载引用检查、失败回退和 PID1 不退出、最终停机事件传递。先用模拟 FD/进程验证，不在生产机尝试。尚未决定具体 API、代码路径和补丁。真实目标机仅在独立实验机验证。现有 init v0.1 继续冻结，USB 自动启动与 XFS/Btrfs 兼容属于独立事项。
